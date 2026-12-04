package com.richreach.report.habit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.richreach.benefit.dto.BenefitPurchase;
import com.richreach.benefit.dto.BenefitQuery;
import com.richreach.benefit.dto.BenefitResult;
import com.richreach.benefit.service.BenefitCalculator;
import com.richreach.card.dto.CalculationRule;
import com.richreach.card.service.BenefitRuleQueryService;
import com.richreach.global.category.SpendingCategory;
import com.richreach.report.dto.AssignmentStatus;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.Test;

class HabitBenefitCalculatorTest {
    private static final LocalDateTime JOINED = LocalDateTime.of(2026, 11, 1, 0, 0);

    @Test
    void categoryHabitCanDifferFromActualUseAndReadsRulesOncePerProduct() {
        var rules = rules();
        var input = input(List.of(current(1, SpendingCategory.CAFE, 11, true, false)));
        var history = history(List.of(past(101, SpendingCategory.CAFE, 22, 10_000),
            past(102, SpendingCategory.CAFE, 22, 10_000), past(103, SpendingCategory.CAFE, 22, 10_000)),
            Map.of(1L, Set.of(11L, 22L)));

        var result = new HabitBenefitCalculator(new CappedCalculator(), rules).calculate(input, history);

        assertThat(result.status()).isEqualTo(AssignmentStatus.OPTIMAL);
        assertThat(result.assignments()).singleElement().satisfies(value -> {
            assertThat(value.cardId()).isEqualTo(22L);
            assertThat(value.benefit()).isEqualTo(1_000L);
        });
        verify(rules, times(1)).findForCalculation(101L);
        verify(rules, times(1)).findForCalculation(202L);
    }

    @Test
    void tiesUseSpendThenSmallerCardId() {
        var input = input(List.of(current(1, SpendingCategory.CAFE, 33, true, false)));
        var spendTie = history(List.of(past(101, SpendingCategory.CAFE, 11, 1_000),
            past(102, SpendingCategory.CAFE, 11, 1_000), past(103, SpendingCategory.CAFE, 22, 2_000),
            past(104, SpendingCategory.CAFE, 22, 2_000)), Map.of(1L, Set.of(11L, 22L, 33L)));
        var fullTie = history(List.of(past(101, SpendingCategory.CAFE, 11, 2_000),
            past(102, SpendingCategory.CAFE, 11, 2_000), past(103, SpendingCategory.CAFE, 22, 2_000),
            past(104, SpendingCategory.CAFE, 22, 2_000)), Map.of(1L, Set.of(11L, 22L, 33L)));

        assertThat(calculate(input, spendTie).assignments().get(0).cardId()).isEqualTo(22L);
        assertThat(calculate(input, fullTie).assignments().get(0).cardId()).isEqualTo(11L);
    }

    @Test
    void smallCategorySampleFallsBackToOverallFrequency() {
        var input = input(List.of(current(1, SpendingCategory.CAFE, 11, true, false)));
        var past = new ArrayList<HabitTransaction>();
        past.add(past(101, SpendingCategory.CAFE, 11, 10_000));
        past.add(past(102, SpendingCategory.CAFE, 11, 10_000));
        for (int n = 0; n < 4; n++) past.add(past(103 + n, SpendingCategory.SHOPPING, 22, 10_000));

        assertThat(calculate(input, history(past, Map.of(1L, Set.of(11L, 22L))))
            .assignments().get(0).cardId()).isEqualTo(22L);
    }

    @Test
    void unavailableFirstCardFallsBackToNextRankedAvailableCard() {
        var input = input(List.of(current(1, SpendingCategory.CAFE, 11, true, false)));
        var history = history(List.of(past(101, SpendingCategory.CAFE, 33, 10_000),
            past(102, SpendingCategory.CAFE, 33, 10_000), past(103, SpendingCategory.CAFE, 33, 10_000),
            past(104, SpendingCategory.CAFE, 22, 10_000), past(105, SpendingCategory.CAFE, 22, 10_000)),
            Map.of(1L, Set.of(11L, 22L)));

        assertThat(calculate(input, history).assignments().get(0).cardId()).isEqualTo(22L);
    }

    @Test
    void missingHistoryOrAvailabilityIsNoBaselineNotZero() {
        var input = input(List.of(current(1, SpendingCategory.CAFE, 11, true, false)));
        var noHistory = calculate(input, history(List.of(), Map.of(1L, Set.of(11L))));
        var noAvailability = calculate(input, history(List.of(past(101, SpendingCategory.CAFE, 22, 10_000)), Map.of()));

        assertThat(noHistory.status()).isEqualTo(AssignmentStatus.NO_BASELINE);
        assertThat(noHistory.totalBenefit()).isNull();
        assertThat(noAvailability.status()).isEqualTo(AssignmentStatus.NO_BASELINE);
        assertThat(noAvailability.totalBenefit()).isNull();
    }

    @Test
    void rejectsPostJoinHistoryRatherThanLearningFromReportMonth() {
        var input = input(List.of(current(1, SpendingCategory.CAFE, 11, true, false)));
        var invalid = history(List.of(new HabitTransaction(101, JOINED.plusDays(1), SpendingCategory.CAFE,
            10_000, 22)), Map.of(1L, Set.of(11L, 22L)));

        assertThat(calculate(input, invalid).status()).isEqualTo(AssignmentStatus.NO_BASELINE);
    }

    @Test
    void fixedAndUnidentifiedPurchasesStayOnActualCard() {
        var input = input(List.of(current(1, SpendingCategory.CAFE, 11, true, true),
            current(2, SpendingCategory.CAFE, 11, false, false),
            current(3, SpendingCategory.CAFE, 11, true, false)));
        var history = history(List.of(past(101, SpendingCategory.CAFE, 22, 10_000),
            past(102, SpendingCategory.CAFE, 22, 10_000), past(103, SpendingCategory.CAFE, 22, 10_000)),
            Map.of(3L, Set.of(11L, 22L)));

        var result = calculate(input, history);

        assertThat(result.assignments()).extracting(value -> value.cardId()).containsExactly(11L, 11L, 22L);
        assertThat(result.assignments().get(1).benefit()).isZero();
    }

    @Test
    void bUsesItsOwnMonthlyCapAcrossPurchases() {
        var input = input(List.of(current(1, SpendingCategory.CAFE, 11, true, false),
            current(2, SpendingCategory.CAFE, 11, true, false)));
        var history = history(List.of(past(101, SpendingCategory.CAFE, 22, 10_000),
            past(102, SpendingCategory.CAFE, 22, 10_000), past(103, SpendingCategory.CAFE, 22, 10_000)),
            Map.of(1L, Set.of(11L, 22L), 2L, Set.of(11L, 22L)));

        var result = calculate(input, history);

        assertThat(result.assignments()).extracting(value -> value.cardId()).containsExactly(22L, 22L);
        assertThat(result.assignments()).extracting(value -> value.benefit()).containsExactly(1_000L, 0L);
        assertThat(result.totalBenefit()).isEqualTo(1_000L);
    }

    private static com.richreach.report.dto.AssignmentResult calculate(ReportInput input, HabitHistory history) {
        return new HabitBenefitCalculator(new CappedCalculator(), rules()).calculate(input, history);
    }

    private static BenefitRuleQueryService rules() {
        BenefitRuleQueryService query = mock(BenefitRuleQueryService.class);
        when(query.findForCalculation(org.mockito.ArgumentMatchers.anyLong())).thenReturn(List.of());
        return query;
    }

    private static ReportInput input(List<ReportTransaction> purchases) {
        return new ReportInput(1, YearMonth.of(2026, 11), purchases,
            List.of(new ReportCard(11, 101, 200_000, true), new ReportCard(22, 202, 200_000, true),
                new ReportCard(33, 303, 200_000, true)), 0);
    }

    private static ReportTransaction current(long id, SpendingCategory category, long cardId,
                                             boolean identified, boolean fixed) {
        return new ReportTransaction(id, JOINED.plusDays(id), category, 10_000, cardId, identified, fixed);
    }

    private static HabitTransaction past(long id, SpendingCategory category, long cardId, long amount) {
        return new HabitTransaction(id, JOINED.minusDays((int) id % 20 + 1), category, amount, cardId);
    }

    private static HabitHistory history(List<HabitTransaction> purchases, Map<Long, Set<Long>> available) {
        return new HabitHistory(JOINED, purchases, available);
    }

    private static final class CappedCalculator implements BenefitCalculator {
        @Override
        public BenefitResult calculate(BenefitQuery query) {
            throw new UnsupportedOperationException();
        }

        @Override
        public Map<Long, BenefitResult> calculatePurchases(long productId, List<BenefitPurchase> purchases,
                                                            long previousSpend, List<CalculationRule> rules) {
            Map<Long, BenefitResult> result = new LinkedHashMap<>();
            long remaining = 1_000;
            for (BenefitPurchase purchase : purchases) {
                long raw = purchase.merchantIdentified() ? purchase.amount() / 5 : 0;
                long benefit = Math.min(raw, remaining);
                remaining -= benefit;
                result.put(purchase.id(), new BenefitResult(benefit,
                    Map.of(purchase.category(), benefit), true, List.of()));
            }
            return result;
        }
    }
}
