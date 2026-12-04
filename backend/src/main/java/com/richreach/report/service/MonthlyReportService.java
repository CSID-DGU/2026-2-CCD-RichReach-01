package com.richreach.report.service;

import com.richreach.global.category.SpendingCategory;
import com.richreach.global.exception.BusinessException;
import com.richreach.global.exception.ErrorCode;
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
import com.richreach.transaction.dto.CardScope;
import com.richreach.transaction.dto.SummaryMonth;
import com.richreach.transaction.dto.TransactionSummaryResponse;
import com.richreach.transaction.service.TransactionSummaryService;
import java.time.Clock;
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

/** 월간 리포트를 만든다. 지금은 실제 사용 기준 월간 요약까지 제공한다. 소비 금액은 로그에 남기지 않는다. */
@Service
@RequiredArgsConstructor
public class MonthlyReportService {

    private final ReportInputLoader loader;
    private final ActualBenefitCalculator actual;
    private final ReportCoverage coverage;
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
        TransactionSummaryResponse collected = transactions.summarize(userId, month, CardScope.ALL);

        boolean inProgress = month.equals(current);
        Set<Long> calculableCards = coverage.calculableCardIds(input);
        Predicate<ReportTransaction> calculable = transaction -> transaction.merchantIdentified()
            && calculableCards.contains(transaction.actualCardId());
        int calculated = (int) input.transactions().stream().filter(calculable).count();
        int noRule = input.transactions().size() - input.unidentifiedCount() - calculated;
        // 이번 달은 수집 기간이 월초부터인지를 요약과 같은 기준으로 본다.
        DataStatus status = new DataStatus(
            inProgress || collected.partial() || calculated < input.validTransactionCount(),
            input.validTransactionCount(), calculated, input.unsupportedCardCount(), input.unidentifiedCount(),
            noRule, collected.partial(), collected.collectedFrom());
        return Optional.of(new MonthlyReportResponse(month.toString(), inProgress,
            LocalDateTime.now(clock).truncatedTo(ChronoUnit.SECONDS), status, result.confirmedOnly(),
            summarize(input, result, calculable, calculated)));
    }

    private static Summary summarize(ReportInput input, AssignmentResult result,
                                     Predicate<ReportTransaction> calculable, int calculated) {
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
        byCard.forEach((cardId, t) -> cards.add(new CardBenefit(cardId, t.spend, t.count, t.benefit)));
        cards.sort(byBenefit(CardBenefit::benefit)
            .thenComparing(Comparator.comparingLong(CardBenefit::spendAmount).reversed())
            .thenComparingLong(CardBenefit::cardId));
        List<CategoryBenefit> categories = new ArrayList<>();
        byCategory.forEach((category, t) -> categories.add(new CategoryBenefit(category, t.spend, t.count, t.benefit)));
        categories.sort(byBenefit(CategoryBenefit::benefit)
            .thenComparing(Comparator.comparingLong(CategoryBenefit::spendAmount).reversed())
            .thenComparing(CategoryBenefit::category));

        // 계산한 거래가 하나도 없으면 0원이 아니라 계산 불가다.
        Long received = calculated == 0 ? null : result.totalBenefit();
        return new Summary(received, null, first(cards, CardBenefit::benefit), first(categories, CategoryBenefit::benefit),
            cards, categories, List.of());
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
