package com.richreach.report.reallocation;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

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
import com.richreach.report.dto.AssignmentResult;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import com.richreach.report.dto.TransactionAssignment;
import java.time.Duration;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.math.BigDecimal;
import java.util.LinkedHashMap;
import java.util.ArrayList;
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

        var result = new ReallocationCalculator(cappedCalculator(), emptyRules())
            .calculate(input, Duration.ofSeconds(3));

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

        var result = new ReallocationCalculator(cappedCalculator(), emptyRules())
            .calculate(input, Duration.ofSeconds(2));

        assertThat(result.status()).isEqualTo(AssignmentStatus.OPTIMAL);
        assertThat(result.assignments()).extracting(value -> value.cardId()).containsExactly(11L, 11L);
        assertThat(result.totalBenefit()).isEqualTo(1_000);
    }

    @Test
    void movesEligibleTransactionToTheOnlyCandidateAndKeepsFixedTransaction() {
        ReportInput input = new ReportInput(1, MONTH, List.of(
            transaction(1, 11, true, true), transaction(2, 11, true, false)),
            List.of(new ReportCard(11, 101, 0, false), new ReportCard(22, 202, 0, true)), 0);

        var result = new ReallocationCalculator(cappedCalculator(), emptyRules())
            .calculate(input, Duration.ofSeconds(2));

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

        var result = new ReallocationCalculator(existing, rules).calculate(input, Duration.ofSeconds(5));

        assertThat(result.status()).isEqualTo(AssignmentStatus.FEASIBLE);
        assertThat(result.totalBenefit()).isEqualTo(1_800);
        assertThat(result.confirmedOnly()).isTrue();
    }

    @Test
    void startsFromValidatedHabitWhenSingleMovesCannotReachIt() {
        ReportInput input = new ReportInput(1, MONTH, List.of(
            transaction(1, 11, true, false), transaction(2, 11, true, false)),
            List.of(new ReportCard(11, 101, 0, true), new ReportCard(22, 202, 0, true)), 0);
        AssignmentResult habit = AssignmentResult.of(AssignmentStatus.OPTIMAL, List.of(
            assignment(1, 22, 1_000), assignment(2, 22, 1_000)), true, List.of());

        var result = new ReallocationCalculator(complementaryCalculator(), emptyRules())
            .calculate(input, Duration.ofSeconds(3), habit);

        assertThat(result.totalBenefit()).isEqualTo(2_000);
        assertThat(result.totalBenefit()).isGreaterThanOrEqualTo(habit.totalBenefit());
        assertThat(result.assignments()).extracting(value -> value.cardId()).containsExactly(22L, 22L);
    }

    @Test
    void readsEachProductRulesOnlyOnceForRepeatedReplays() {
        ReportInput input = new ReportInput(1, MONTH, List.of(
            transaction(1, 11, true, false), transaction(2, 11, true, false),
            transaction(3, 11, true, false)),
            List.of(new ReportCard(11, 101, 0, true), new ReportCard(22, 202, 0, true)), 0);
        BenefitRuleQueryService rules = emptyRules();

        new ReallocationCalculator(cappedCalculator(), rules).calculate(input, Duration.ofSeconds(3));

        verify(rules, times(1)).findForCalculation(101L);
        verify(rules, times(1)).findForCalculation(202L);
    }

    @Test
    void timeLimitNoteReflectsWhetherHabitChangedTheActualAssignment() {
        ReportInput input = new ReportInput(1, MONTH, List.of(transaction(1, 22, true, false)),
            List.of(new ReportCard(11, 101, 0, true), new ReportCard(22, 202, 0, true)), 0);
        AssignmentResult habit = AssignmentResult.of(AssignmentStatus.OPTIMAL,
            List.of(assignment(1, 11, 1_000)), true, List.of());
        var calculator = cappedCalculator();

        var changed = new ReallocationCalculator(calculator, emptyRules())
            .calculate(input, Duration.ofNanos(1), habit);
        var unchanged = new ReallocationCalculator(calculator, emptyRules())
            .calculate(input, Duration.ofNanos(1));

        assertThat(changed.assignments()).extracting(value -> value.cardId()).containsExactly(11L);
        assertThat(changed.notes()).anyMatch(note -> note.contains("찾은 배분"));
        assertThat(unchanged.notes()).anyMatch(note -> note.contains("실제 카드 배분을 유지"));
    }

    @Test
    void boundedSearchReturnsACompleteResultForSixtyPurchasesAndFiveCards() {
        List<ReportTransaction> purchases = new ArrayList<>();
        List<ReportCard> cards = new ArrayList<>();
        for (int card = 0; card < 5; card++) {
            cards.add(new ReportCard(11 + card, 101 + card, 0, true));
        }
        for (int purchase = 0; purchase < 60; purchase++) {
            purchases.add(new ReportTransaction(1_000 + purchase, START.plusMinutes(purchase),
                purchase % 2 == 0 ? SpendingCategory.CAFE : SpendingCategory.SHOPPING,
                5_000 + 100L * (purchase % 7), 11, true, false));
        }
        ReportInput input = new ReportInput(1, MONTH, purchases, cards, 0);
        BenefitRuleQueryService rules = emptyRules();
        long started = System.nanoTime();

        var result = new ReallocationCalculator(cappedCalculator(), rules)
            .calculate(input, Duration.ofSeconds(3));
        long elapsedMs = (System.nanoTime() - started) / 1_000_000;

        assertThat(result.status().hasResult()).isTrue();
        assertThat(result.assignments()).hasSize(60);
        assertThat(result.status()).isEqualTo(AssignmentStatus.FEASIBLE);
        assertThat(result.notes()).anyMatch(note -> note.contains("전체 최적성은 증명하지 않았습니다"));
        for (ReportCard card : cards) verify(rules, times(1)).findForCalculation(card.cardProductId());
        System.out.println("report O 60 purchases / 5 cards elapsedMs=" + elapsedMs);
    }

    private static TransactionAssignment assignment(long transactionId, long cardId, long benefit) {
        return new TransactionAssignment(transactionId, cardId, benefit, Map.of(), false, false);
    }

    private static BenefitRuleQueryService emptyRules() {
        BenefitRuleQueryService rules = mock(BenefitRuleQueryService.class);
        when(rules.findForCalculation(anyLong())).thenReturn(List.of());
        return rules;
    }

    private static BenefitCalculator complementaryCalculator() {
        return new BenefitCalculator() {
            @Override
            public BenefitResult calculate(BenefitQuery query) {
                throw new UnsupportedOperationException();
            }

            @Override
            public Map<Long, BenefitResult> calculatePurchases(long productId, List<BenefitPurchase> purchases,
                                                                long previousSpend) {
                Map<Long, BenefitResult> result = new LinkedHashMap<>();
                for (BenefitPurchase purchase : purchases) {
                    long benefit = productId == 101 ? 500 : purchases.size() >= 2 ? 1_000 : 0;
                    result.put(purchase.id(), new BenefitResult(benefit,
                        Map.of(purchase.category(), benefit), true, List.of()));
                }
                return result;
            }
        };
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
