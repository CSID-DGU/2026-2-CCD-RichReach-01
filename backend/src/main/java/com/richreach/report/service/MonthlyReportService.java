package com.richreach.report.service;

import com.richreach.global.category.SpendingCategory;
import com.richreach.global.exception.BusinessException;
import com.richreach.global.exception.ErrorCode;
import com.richreach.card.service.BenefitRuleQueryService;
import com.richreach.card.service.BenefitMetaService;
import com.richreach.codef.service.CollectionRangeQueryService;
import com.richreach.plan.service.PlanQueryService;
import com.richreach.report.dto.AssignmentResult;
import com.richreach.report.dto.MonthlyReportResponse;
import com.richreach.report.dto.MonthlyReportResponse.CardBenefit;
import com.richreach.report.dto.MonthlyReportResponse.CategoryBenefit;
import com.richreach.report.dto.MonthlyReportResponse.DataStatus;
import com.richreach.report.dto.MonthlyReportResponse.Summary;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportMonthsResponse;
import com.richreach.report.dto.ReportTransaction;
import com.richreach.report.dto.TransactionAssignment;
import com.richreach.report.habit.HabitBenefitCalculator;
import com.richreach.report.reallocation.ReallocationCalculator;
import com.richreach.transaction.dto.CardScope;
import com.richreach.transaction.dto.SummaryMonth;
import com.richreach.transaction.dto.TransactionSummaryResponse;
import com.richreach.transaction.service.TransactionSummaryService;
import com.richreach.user.repository.UserRepository;
import java.time.Clock;
import java.time.Duration;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.function.Function;
import java.util.function.Predicate;
import java.util.stream.Collectors;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** One report request calculates A/B/O once from the same transactions. No plan is created. */
@Service
@RequiredArgsConstructor
public class MonthlyReportService {

    private final ReportInputLoader loader;
    private final ActualBenefitCalculator actual;
    private final HabitBenefitCalculator habit;
    private final ReallocationCalculator reallocation;
    private final ReportHistoryLoader historyLoader;
    private final UserRepository users;
    private final BenefitRuleQueryService ruleQuery;
    private final BenefitMetaService benefitMeta;
    private final ReportBudgetAdjustmentService budgetAdjustments;
    private final ReportCoverage coverage;
    private final UnidentifiedBenefitEstimator estimator;
    private final TransactionSummaryService transactions;
    private final PlanQueryService plans;
    private final CollectionRangeQueryService collectionRanges;
    private final Clock clock;

    @Transactional(readOnly = true)
    public ReportMonthsResponse months(long userId) {
        YearMonth current = YearMonth.now(clock);
        YearMonth earliest = earliestMonth(joinedAt(userId));
        List<YearMonth> months = transactions.transactionMonths(userId).stream()
            .filter(month -> !month.isAfter(current) && !month.isBefore(earliest)).toList();
        Optional<YearMonth> latestPast = months.stream().filter(month -> month.isBefore(current)).findFirst();
        YearMonth first = latestPast.orElse(months.isEmpty() ? null : months.get(0));
        return new ReportMonthsResponse(months.stream().map(YearMonth::toString).toList(),
            first == null ? null : first.toString());
    }

    /**
     * 리포트를 볼 수 있는 가장 이른 달. 가입 월 직전 달이다. 가입 직전 달은 첫 동기화로 가져온 지난달 거래를 위해 남긴다.
     * 달 목록과 리포트 조회가 같은 기준을 쓴다.
     */
    private static YearMonth earliestMonth(LocalDateTime joinedAt) {
        return YearMonth.from(joinedAt).minusMonths(1);
    }

    private LocalDateTime joinedAt(long userId) {
        return users.findById(userId)
            .orElseThrow(() -> new BusinessException(ErrorCode.INVALID_INPUT_VALUE, "사용자를 찾지 못했습니다."))
            .getCreatedAt();
    }

    /**
     * 그 달의 리포트. 형식이 틀리거나 아직 오지 않은 달이면 400({@code COMMON-400})이다. 유효한 거래가 없거나 달 목록에 없는
     * 달(가입 월 직전 달보다 이전)이면 비어 있다.
     */
    @Transactional(readOnly = true)
    public Optional<MonthlyReportResponse> report(long userId, String requestedMonth) {
        YearMonth month = SummaryMonth.parse(requestedMonth);
        YearMonth current = YearMonth.now(clock);
        if (month.isAfter(current)) {
            throw new BusinessException(ErrorCode.INVALID_INPUT_VALUE, "아직 오지 않은 달입니다.");
        }
        LocalDateTime joinedAt = joinedAt(userId);
        if (month.isBefore(earliestMonth(joinedAt))) {
            return Optional.empty();
        }
        ReportInput input = loader.load(userId, month);
        if (input.validTransactionCount() == 0) {
            return Optional.empty();
        }
        AssignmentResult result = actual.calculate(input);
        // 가맹점을 확인하지 못한 거래의 기본 적립 추정. 받은 혜택(A)과 비교에는 쓰지 않고 별도 값으로만 내려 준다.
        UnidentifiedBenefitEstimator.Estimate estimate = estimator.estimate(input, result);
        boolean preJoin = month.isBefore(YearMonth.from(joinedAt));
        AssignmentResult baseline = preJoin ? null : habit.calculate(input, historyLoader.load(input, joinedAt));
        AssignmentResult optimized = reallocation.calculate(input, Duration.ofSeconds(3), baseline);
        TransactionSummaryResponse collected = transactions.summarize(userId, month, CardScope.ALL);
        var collectionState = collectionRanges.coverageForMonth(userId, month);
        Set<Long> uncertainCards = input.cards().stream()
            .filter(card -> !card.previousMonthSpendKnown())
            .filter(card -> input.transactions().stream().anyMatch(t -> t.actualCardId() == card.cardId()))
            .filter(card -> ruleQuery.findForCalculation(card.cardProductId()).stream()
                .anyMatch(rule -> rule.ruleEngineReady()
                    && (rule.previousMonthMinKrw() != null
                        || rule.previousMonthMaxExclusiveKrw() != null)))
            .map(card -> card.cardId()).collect(Collectors.toSet());
        boolean performanceUnknown = !uncertainCards.isEmpty();

        boolean inProgress = month.equals(current);
        Set<Long> calculableCards = coverage.calculableCardIds(input);
        Predicate<ReportTransaction> calculable = transaction -> transaction.merchantIdentified()
            && calculableCards.contains(transaction.actualCardId())
            && !uncertainCards.contains(transaction.actualCardId());
        int calculated = (int) input.transactions().stream().filter(calculable).count();
        int noRule = (int) input.transactions().stream().filter(t -> t.merchantIdentified()
            && !calculableCards.contains(t.actualCardId())).count();
        // 업종을 확인하지 못한 거래는 실제 카드에 고정되고 혜택 0으로 계산되므로, 그 거래만 빼고 나머지로 비교한다.
        // 비교할 확인된 거래가 하나도 없으면 계산 불가다.
        boolean comparisonReady = !performanceUnknown
            && collectionState == CollectionRangeQueryService.MonthCoverage.COMPLETE && noRule == 0
            && calculated > 0 && input.unsupportedCardCount() == 0;
        // 이번 달은 수집 기간이 월초부터인지를 요약과 같은 기준으로 본다.
        DataStatus status = new DataStatus(
            inProgress || collectionState != CollectionRangeQueryService.MonthCoverage.COMPLETE
                || calculated < input.validTransactionCount() || performanceUnknown,
            input.validTransactionCount(), calculated, input.unsupportedCardCount(), input.unidentifiedCount(),
            input.unidentifiedAmount(), estimate.total(), noRule, collectionState != CollectionRangeQueryService.MonthCoverage.COMPLETE,
            collected.collectedFrom(), collectionState.name(),
            collectionRanges.collectedThrough(userId).orElse(null));
        var budgetProposal = performanceUnknown ? null : budgetAdjustments.proposal(input);
        // 예상 혜택은 그 달 플랜의 값이다. 플랜이 없으면 null이고, 재배분 혜택(O)은 comparison에 따로 있다.
        Long plannedBenefit = plans.findExpectedBenefit(userId, month).stream().boxed().findFirst().orElse(null);
        Summary summary = summarize(input, result, plannedBenefit, calculable, calculated, budgetProposal, estimate);
        return Optional.of(new MonthlyReportResponse(month.toString(), inProgress,
            LocalDateTime.now(clock).truncatedTo(ChronoUnit.SECONDS), status,
            result.confirmedOnly() && optimized.confirmedOnly()
                && (baseline == null || baseline.confirmedOnly()),
            summary,
            ReportComparisonAssembler.comparison(input, preJoin, result, baseline, optimized,
                comparisonReady, summary.receivedBenefit()),
            ReportComparisonAssembler.missed(input, result, optimized, comparisonReady),
            benefitMeta.get().sourceSnapshotDate()));
    }

    private static Summary summarize(ReportInput input, AssignmentResult result, Long plannedBenefit,
                                     Predicate<ReportTransaction> calculable, int calculated,
                                     ReportBudgetAdjustmentService.Proposal proposal,
                                     UnidentifiedBenefitEstimator.Estimate estimate) {
        Map<Long, Long> benefits = result.assignments().stream()
            .collect(Collectors.toMap(TransactionAssignment::transactionId, TransactionAssignment::benefit));
        Map<Long, Totals> byCard = new LinkedHashMap<>();
        Map<SpendingCategory, Totals> byCategory = new EnumMap<>(SpendingCategory.class);
        for (ReportTransaction transaction : input.transactions()) {
            Long benefit = calculable.test(transaction) ? benefits.getOrDefault(transaction.transactionId(), 0L) : null;
            byCard.computeIfAbsent(transaction.actualCardId(), ignored -> new Totals())
                .add(transaction.netAmount(), benefit);
            byCategory.computeIfAbsent(transaction.category(), ignored -> new Totals())
                .add(transaction.netAmount(), benefit);
        }
        List<CardBenefit> cards = new ArrayList<>();
        byCard.forEach((cardId, t) -> cards.add(new CardBenefit(cardId, t.spend, t.count, t.benefit,
            estimate.of(cardId))));
        cards.sort(byBenefit(CardBenefit::benefit)
            .thenComparing(Comparator.comparingLong(CardBenefit::spendAmount).reversed())
            .thenComparingLong(CardBenefit::cardId));
        List<CategoryBenefit> categories = new ArrayList<>();
        byCategory.forEach((category, t) -> categories.add(new CategoryBenefit(category, t.spend, t.count, t.benefit)));
        categories.sort(byBenefit(CategoryBenefit::benefit)
            .thenComparing(Comparator.comparingLong(CategoryBenefit::spendAmount).reversed())
            .thenComparing(CategoryBenefit::category));

        // 계산한 거래가 하나도 없으면 0원이 아니라 계산 불가다.
        Long received = calculated == 0 ? null : input.transactions().stream()
            .filter(calculable).mapToLong(t -> benefits.getOrDefault(t.transactionId(), 0L)).sum();
        return new Summary(received, plannedBenefit,first(cards, CardBenefit::benefit), first(categories, CategoryBenefit::benefit),
            cards, categories, proposal == null ? List.of() : proposal.adjustments(),
            proposal == null ? null : proposal.budget());
    }

    /** 카드나 업종 하나의 합계. 계산한 거래가 하나도 없으면 혜택은 {@code null}이다. */
    private static final class Totals {

        private long spend;
        private int count;
        private Long benefit;

        void add(long amount, Long value) {
            spend = Math.addExact(spend, amount);
            count++;
            if (value != null) {
                benefit = benefit == null ? value : Long.valueOf(Math.addExact(benefit, value));
            }
        }

    }

    /** 혜택이 큰 순서. 계산하지 못한 것은 0원보다 뒤다. */
    private static <T> Comparator<T> byBenefit(Function<T, Long> benefit) {
        Comparator<T> ascending = Comparator.comparing(benefit, Comparator.nullsFirst(Comparator.naturalOrder()));
        return ascending.reversed();
    }

    private static <T> T first(List<T> sorted, Function<T, Long> benefit) {
        if (sorted.isEmpty()) {
            return null;
        }
        Long value = benefit.apply(sorted.get(0));
        return value == null || value <= 0 ? null : sorted.get(0);
    }

}
