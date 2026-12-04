package com.richreach.report.reallocation;

import static org.assertj.core.api.Assertions.assertThat;

import com.richreach.benefit.dto.BenefitPurchase;
import com.richreach.benefit.dto.BenefitQuery;
import com.richreach.benefit.dto.BenefitResult;
import com.richreach.benefit.config.BenefitProperties;
import com.richreach.benefit.service.BenefitCalculator;
import com.richreach.benefit.service.SimpleBenefitCalculator;
import com.richreach.card.dto.CalculationRule;
import com.richreach.card.service.BenefitRuleQueryService;
import com.richreach.global.category.SpendingCategory;
import com.richreach.report.dto.AssignmentStatus;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import java.time.Duration;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.math.BigDecimal;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.Test;

class ReallocationCalculatorTest {

    private static final YearMonth MONTH = YearMonth.of(2026, 11);
    private static final LocalDateTime START = MONTH.atDay(2).atStartOfDay();

    @Test
    void spreadsTransactionsAcrossCardsWhenMonthlyCapMakesProxyWrong() {
        ReportInput input = new ReportInput(1, MONTH, List.of(
            transaction(1, 11, true, false), transaction(2, 11, true, false)),
            List.of(new ReportCard(11, 101, 0, true), new ReportCard(22, 202, 0, true)), 0);

        var result = new ReallocationCalculator(cappedCalculator()).calculate(input, Duration.ofSeconds(3));

        assertThat(result.status()).isEqualTo(AssignmentStatus.FEASIBLE);
        assertThat(result.totalBenefit()).isEqualTo(1_800);
        assertThat(result.assignments()).extracting(value -> value.cardId()).containsExactlyInAnyOrder(11L, 22L);
        assertThat(result.assignments()).extracting(value -> value.benefit()).containsExactlyInAnyOrder(1_000L, 800L);
    }

    @Test
    void doesNotMoveFixedOrUnidentifiedTransactions() {
        ReportInput input = new ReportInput(1, MONTH, List.of(
            transaction(1, 11, true, true), transaction(2, 11, false, false)),
            List.of(new ReportCard(11, 101, 0, false), new ReportCard(22, 202, 0, true)), 0);

        var result = new ReallocationCalculator(cappedCalculator()).calculate(input, Duration.ofSeconds(2));

        assertThat(result.status()).isEqualTo(AssignmentStatus.OPTIMAL);
        assertThat(result.assignments()).extracting(value -> value.cardId()).containsExactly(11L, 11L);
        assertThat(result.totalBenefit()).isEqualTo(1_000);
    }

    @Test
    void movesEligibleTransactionToTheOnlyCandidateAndKeepsFixedTransaction() {
        ReportInput input = new ReportInput(1, MONTH, List.of(
            transaction(1, 11, true, true), transaction(2, 11, true, false)),
            List.of(new ReportCard(11, 101, 0, false), new ReportCard(22, 202, 0, true)), 0);

        var result = new ReallocationCalculator(cappedCalculator()).calculate(input, Duration.ofSeconds(2));

        assertThat(result.status()).isEqualTo(AssignmentStatus.OPTIMAL);
        assertThat(result.assignments()).extracting(value -> value.cardId()).containsExactly(11L, 22L);
        assertThat(result.totalBenefit()).isEqualTo(1_800);
    }

    @Test
    void replaysActualRulesWithTheExistingPurchaseCalculator() {
        BenefitRuleQueryService rules = new BenefitRuleQueryService(null, null, null) {
            @Override
            public List<CalculationRule> findForCalculation(long productId) {
                int rate = productId == 101 ? 10 : 8;
                return List.of(new CalculationRule(productId, Set.of(SpendingCategory.CAFE), false,
                    false, BigDecimal.valueOf(rate), "KRW", 1_000L, null, null, null, null,
                    null, null, null, "BASE", null, null, true));
            }
        };
        BenefitCalculator existing = new SimpleBenefitCalculator(rules,
            new BenefitProperties("simple", BenefitProperties.RuleSelection.READY_ONLY));
        ReportInput input = new ReportInput(1, MONTH, List.of(
            transaction(1, 11, true, false), transaction(2, 11, true, false)),
            List.of(new ReportCard(11, 101, 0, true), new ReportCard(22, 202, 0, true)), 0);

        var result = new ReallocationCalculator(existing).calculate(input, Duration.ofSeconds(5));

        assertThat(result.status()).isEqualTo(AssignmentStatus.FEASIBLE);
        assertThat(result.totalBenefit()).isEqualTo(1_800);
        assertThat(result.confirmedOnly()).isTrue();
    }

    private static ReportTransaction transaction(long id, long cardId, boolean identified, boolean fixed) {
        return new ReportTransaction(id, START.plusDays(id), SpendingCategory.CAFE, 10_000,
            cardId, identified, fixed);
    }

    private static BenefitCalculator cappedCalculator() {
        return new BenefitCalculator() {
            @Override
            public BenefitResult calculate(BenefitQuery query) {
                throw new UnsupportedOperationException();
            }

            @Override
            public Map<Long, BenefitResult> calculatePurchases(long productId, List<BenefitPurchase> purchases,
                                                               long previousSpend) {
                long remaining = 1_000;
                Map<Long, BenefitResult> result = new LinkedHashMap<>();
                for (BenefitPurchase purchase : purchases) {
                    long raw = !purchase.merchantIdentified() ? 0
                        : productId == 101 ? purchase.amount() / 10 : purchase.amount() * 8 / 100;
                    long benefit = Math.min(remaining, raw);
                    remaining -= benefit;
                    result.put(purchase.id(), new BenefitResult(benefit,
                        Map.of(SpendingCategory.CAFE, benefit), true, List.of()));
                }
                return result;
            }
        };
    }
}
