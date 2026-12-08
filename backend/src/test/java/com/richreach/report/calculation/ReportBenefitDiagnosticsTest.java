package com.richreach.report.calculation;

import static org.assertj.core.api.Assertions.assertThat;

import com.richreach.benefit.dto.BenefitResult;
import com.richreach.card.dto.CalculationRule;
import com.richreach.global.category.SpendingCategory;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportTransaction;
import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.Test;

class ReportBenefitDiagnosticsTest {
    private static final ReportTransaction PURCHASE = new ReportTransaction(1,
        LocalDateTime.of(2026, 11, 5, 12, 0), SpendingCategory.CAFE, 10_000, 11, true, false);
    private static final BenefitResult ZERO = BenefitResult.none(true, List.of());

    @Test
    void identifiesUnmetPerformanceOnlyWhenPreviousMonthIsKnown() {
        CalculationRule rule = rule(100_000L, 1_000L);
        assertThat(ReportBenefitDiagnostics.forPurchase(new ReportCard(11, 101, 50_000, true, true),
            PURCHASE, ZERO, List.of(rule), Map.of()).performanceBlocked()).isTrue();
        assertThat(ReportBenefitDiagnostics.forPurchase(new ReportCard(11, 101, 0, true, false),
            PURCHASE, ZERO, List.of(rule), Map.of()).performanceBlocked()).isFalse();
    }

    @Test
    void identifiesConsumedMonthlyCapWithoutGuessingWhenRulesOverlap() {
        CalculationRule rule = rule(null, 1_000L);
        ReportCard card = new ReportCard(11, 101, 0, true);
        assertThat(ReportBenefitDiagnostics.forPurchase(card, PURCHASE, ZERO,
            List.of(rule), Map.of("101", 1_000L)).limitReached()).isTrue();
        assertThat(ReportBenefitDiagnostics.forPurchase(card, PURCHASE, ZERO,
            List.of(rule, rule(200_000L, 2_000L)), Map.of("101", 1_000L)).limitReached()).isFalse();
    }

    @Test
    void tieredRulesCanProvePerformanceShortfall() {
        var first = new CalculationRule(201L, Set.of(SpendingCategory.CAFE), false, false,
            BigDecimal.TEN, "KRW", 1_000L, null, null, null, null, null, null, null,
            "BASE", 100_000L, 200_000L, true);
        var second = new CalculationRule(202L, Set.of(SpendingCategory.CAFE), false, false,
            BigDecimal.TEN, "KRW", 2_000L, null, null, null, null, null, null, null,
            "BASE", 200_000L, null, true);
        var card = new ReportCard(11, 101, 50_000, true, true);
        assertThat(ReportBenefitDiagnostics.forPurchase(card, PURCHASE, ZERO,
            List.of(first, second), Map.of()).performanceBlocked()).isTrue();
    }

    @Test
    void recognizesPartiallyConsumedMonthlyCap() {
        var capped = rule(null, 1_500L);
        var partial = new BenefitResult(500L, Map.of(SpendingCategory.CAFE, 500L),
            true, List.of(), Map.of("101", 500L));
        assertThat(ReportBenefitDiagnostics.forPurchase(new ReportCard(11, 101, 0, true),
            PURCHASE, partial, List.of(capped), Map.of("101", 1_000L)).limitReached()).isTrue();
    }

    @Test
    void otherMerchantDoesNotCreatePerformanceOrLimitReason() {
        var mart = new CalculationRule(301L, Set.of(SpendingCategory.CONVENIENCE_STORE), false, true,
            BigDecimal.TEN, "KRW", 5_000L, null, null, null, null, null, null, null,
            "BASE", 400_000L, null, true, null, null, null, null,
            "이마트|홈플러스|롯데마트", null, null, "대형마트");
        var other = new ReportTransaction(9, LocalDateTime.of(2026, 11, 5, 12, 0),
            SpendingCategory.CONVENIENCE_STORE, 100_000, 11, true, false, "일반마트");
        var flags = ReportBenefitDiagnostics.forPurchase(new ReportCard(11, 101, 0, true, true),
            other, ZERO, List.of(mart), Map.of());
        assertThat(flags.performanceBlocked()).isFalse();
        assertThat(flags.limitReached()).isFalse();
    }
    private static CalculationRule rule(Long threshold, Long cap) {
        return new CalculationRule(threshold == null ? 101L : 102L,
            Set.of(SpendingCategory.CAFE), false, false, BigDecimal.TEN,
            "KRW", cap, null, null, null, null, null, null, null,
            "BASE", threshold, null, true);
    }
}
