package com.richreach.report.service;

import com.richreach.global.category.SpendingCategory;
import com.richreach.global.exception.BusinessException;
import com.richreach.global.exception.ErrorCode;
import com.richreach.card.service.BenefitRuleQueryService;
import com.richreach.card.service.BenefitMetaService;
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
import java.util.function.Function;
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
    private final TransactionSummaryService transactions;
    private final Clock clock;

    @Transactional(readOnly = true)
    public ReportMonthsResponse months(long userId) {
        YearMonth current = YearMonth.now(clock);
        List<YearMonth> months = transactions.transactionMonths(userId).stream()
            .filter(month -> !month.isAfter(current)).toList();
        Optional<YearMonth> latestPast = months.stream().filter(month -> month.isBefore(current)).findFirst();
        YearMonth first = latestPast.orElse(months.isEmpty() ? null : months.get(0));
        return new ReportMonthsResponse(months.stream().map(YearMonth::toString).toList(),
            first == null ? null : first.toString());
    }

    /**
     * 그 달의 리포트. 형식이 틀리거나 아직 오지 않은 달이면 400({@code COMMON-400})이다. 유효한 거래가 없으면 비어 있다.
     */
    @Transactional(readOnly = true)
    public Optional<MonthlyReportResponse> report(long userId, String requestedMonth) {
        YearMonth month = SummaryMonth.parse(requestedMonth);
        YearMonth current = YearMonth.now(clock);
        if (month.isAfter(current)) {
            throw new BusinessException(ErrorCode.INVALID_INPUT_VALUE, "아직 오지 않은 달입니다.");
        }
        ReportInput input = loader.load(userId, month);
        if (input.validTransactionCount() == 0) {
            return Optional.empty();
        }
        AssignmentResult result = actual.calculate(input);
        LocalDateTime joinedAt = users.findById(userId)
            .orElseThrow(() -> new BusinessException(ErrorCode.INVALID_INPUT_VALUE, "사용자를 찾지 못했습니다."))
            .getCreatedAt();
        boolean preJoin = month.isBefore(YearMonth.from(joinedAt));
        AssignmentResult baseline = preJoin ? null : habit.calculate(input, historyLoader.load(input, joinedAt));
        AssignmentResult optimized = reallocation.calculate(input, Duration.ofSeconds(3), baseline);
        TransactionSummaryResponse collected = transactions.summarize(userId, month, CardScope.ALL);
        boolean performanceUnknown = (collected.collectedFrom() == null
            || collected.collectedFrom().isAfter(month.minusMonths(1).atDay(1)))
            && input.cards().stream().anyMatch(card -> ruleQuery.findForCalculation(card.cardProductId()).stream()
                .anyMatch(rule -> rule.ruleEngineReady()
                    && (rule.previousMonthMinKrw() != null
                        || rule.previousMonthMaxExclusiveKrw() != null)));

        boolean inProgress = month.equals(current);
        int calculated = input.transactions().size() - input.unidentifiedCount();
        // 이번 달은 수집 기간이 월초부터인지를 요약과 같은 기준으로 본다.
        DataStatus status = new DataStatus(
            inProgress || collected.partial() || calculated < input.validTransactionCount() || performanceUnknown,
            input.validTransactionCount(), calculated, input.unsupportedCardCount(), input.unidentifiedCount(),
            collected.partial(), collected.collectedFrom());
        var budgetProposal = performanceUnknown ? null : budgetAdjustments.proposal(input);
        return Optional.of(new MonthlyReportResponse(month.toString(), inProgress,
            LocalDateTime.now(clock).truncatedTo(ChronoUnit.SECONDS), status,
            result.confirmedOnly() && optimized.confirmedOnly()
                && (baseline == null || baseline.confirmedOnly()),
            performanceUnknown ? new Summary(null, null, null, null, List.of(), List.of(), List.of(), null)
                : summarize(input, result, optimized, calculated,
                    budgetProposal),
            ReportComparisonAssembler.comparison(input, preJoin, result, baseline, optimized, !performanceUnknown),
            ReportComparisonAssembler.missed(input, result, optimized, !performanceUnknown),
            benefitMeta.get().sourceSnapshotDate()));
    }

    private static Summary summarize(ReportInput input, AssignmentResult result,
                                     AssignmentResult optimized, int calculated,
                                     ReportBudgetAdjustmentService.Proposal proposal) {
        Map<Long, Long> benefits = result.assignments().stream()
            .collect(Collectors.toMap(TransactionAssignment::transactionId, TransactionAssignment::benefit));
        Map<Long, long[]> byCard = new LinkedHashMap<>();
        Map<SpendingCategory, long[]> byCategory = new EnumMap<>(SpendingCategory.class);
        for (ReportTransaction transaction : input.transactions()) {
            long benefit = benefits.getOrDefault(transaction.transactionId(), 0L);
            add(byCard, transaction.actualCardId(), transaction.netAmount(), benefit);
            add(byCategory, transaction.category(), transaction.netAmount(), benefit);
        }
        List<CardBenefit> cards = new ArrayList<>();
        byCard.forEach((cardId, v) -> cards.add(new CardBenefit(cardId, v[0], (int) v[1], v[2])));
        cards.sort(Comparator.comparingLong(CardBenefit::benefit).reversed()
            .thenComparing(Comparator.comparingLong(CardBenefit::spendAmount).reversed())
            .thenComparingLong(CardBenefit::cardId));
        List<CategoryBenefit> categories = new ArrayList<>();
        byCategory.forEach((category, v) -> categories.add(new CategoryBenefit(category, v[0], (int) v[1], v[2])));
        categories.sort(Comparator.comparingLong(CategoryBenefit::benefit).reversed()
            .thenComparing(Comparator.comparingLong(CategoryBenefit::spendAmount).reversed())
            .thenComparing(CategoryBenefit::category));

        // 계산한 거래가 하나도 없으면 0원이 아니라 계산 불가다.
        Long received = calculated == 0 ? null : result.totalBenefit();
        Long expected = optimized.status().hasResult() && calculated > 0 ? optimized.totalBenefit() : null;
        return new Summary(received, expected, first(cards, CardBenefit::benefit), first(categories, CategoryBenefit::benefit),
            cards, categories, proposal == null ? List.of() : proposal.adjustments(),
            proposal == null ? null : proposal.budget());
    }

    /** 값은 {사용액, 거래 수, 혜택}이다. */
    private static <K> void add(Map<K, long[]> totals, K key, long amount, long benefit) {
        long[] v = totals.computeIfAbsent(key, ignored -> new long[3]);
        v[0] = Math.addExact(v[0], amount);
        v[1]++;
        v[2] = Math.addExact(v[2], benefit);
    }

    private static <T> T first(List<T> sorted, Function<T, Long> benefit) {
        return sorted.isEmpty() || benefit.apply(sorted.get(0)) <= 0 ? null : sorted.get(0);
    }

}
