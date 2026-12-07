package com.richreach.report.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.richreach.benefit.config.BenefitProperties;
import com.richreach.card.dto.CalculationRule;
import com.richreach.card.service.BenefitRuleQueryService;
import com.richreach.global.category.SpendingCategory;
import com.richreach.report.dto.AssignmentResult;
import com.richreach.report.dto.AssignmentStatus;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import com.richreach.report.dto.TransactionAssignment;
import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.Test;

/** 가맹점을 확인하지 못한 거래의 기본 적립 추정. 확인된 거래의 혜택에는 영향이 없다. */
class UnidentifiedBenefitEstimatorTest {

    private static final YearMonth MONTH = YearMonth.of(2026, 11);
    private static final long CARD = 11;
    private static final long PRODUCT = 101;

    private final BenefitRuleQueryService ruleQuery = mock(BenefitRuleQueryService.class);
    private final BenefitProperties properties = new BenefitProperties("simple",
        BenefitProperties.RuleSelection.READY_ONLY);
    private final UnidentifiedBenefitEstimator estimator = new UnidentifiedBenefitEstimator(ruleQuery, properties);

    private static ReportTransaction transaction(long id, long amount, boolean identified, int day) {
        return new ReportTransaction(id, LocalDateTime.of(2026, 11, day, 12, 0), SpendingCategory.ETC, amount,
            CARD, identified, false);
    }

    private static ReportInput input(ReportCard card, ReportTransaction... transactions) {
        return new ReportInput(1, MONTH, List.of(transactions), List.of(card), 0);
    }

    private static ReportCard card(long previousSpend, boolean known) {
        return new ReportCard(CARD, PRODUCT, previousSpend, true, known);
    }

    /** 전 가맹점 비율 규칙. 나머지 조건은 기본값(BASE, 한도 없음, 승인됨)이다. */
    private static CalculationRule allMerchants(long id, String rate, Long monthlyLimit) {
        return new CalculationRule(id, Set.of(), true, false, new BigDecimal(rate), "KRW", monthlyLimit,
            null, null, null, null, null, null, null, "BASE", null, null, true);
    }

    private static CalculationRule with(CalculationRule base, boolean allMerchants, boolean merchantSpecific,
                                        String mode, boolean ready, Long prevMin, Long dailyLimit,
                                        String paymentMethods) {
        return new CalculationRule(base.id(), Set.of(), allMerchants, merchantSpecific, base.ratePercent(), "KRW",
            base.monthlyLimit(), base.capGroupId(), base.sharedMonthlyLimit(), dailyLimit, null, null, null, null,
            mode, prevMin, null, ready, null, null, null, null, null, null, paymentMethods, null);
    }

    private static AssignmentResult actual(TransactionAssignment... assignments) {
        return AssignmentResult.of(AssignmentStatus.OPTIMAL, List.of(assignments), true, List.of());
    }

    @Test
    void estimatesTheBaseRateForACardWhoseTransactionsAreAllUnidentified() {
        when(ruleQuery.findForCalculation(PRODUCT)).thenReturn(List.of(allMerchants(1, "0.20", null)));

        var estimate = estimator.estimate(input(card(0, true), transaction(1, 8_100, false, 3)), actual());

        assertThat(estimate.of(CARD)).isEqualTo(16L); // 8,100원 x 0.2% = 16.2원 → 16원
        assertThat(estimate.total()).isEqualTo(16L);
    }

    @Test
    void usesOnlyTheRemainingMonthlyLimitAfterTheConfirmedTransactions() {
        when(ruleQuery.findForCalculation(PRODUCT)).thenReturn(List.of(allMerchants(1, "10", 1_000L)));
        // 확인된 거래가 이 규칙으로 이미 700원을 썼다. 남은 한도는 300원이다.
        var confirmed = new TransactionAssignment(9, CARD, 700, Map.of("1", 700L), false, false);

        var estimate = estimator.estimate(input(card(0, true), transaction(1, 50_000, false, 3)), actual(confirmed));

        assertThat(estimate.of(CARD)).isEqualTo(300L);
    }

    @Test
    void respectsALimitSharedWithOtherRulesOfTheSameGroup() {
        var base = allMerchants(1, "10", null);
        var other = allMerchants(2, "1", null);
        var shared = new CalculationRule(1L, Set.of(), true, false, base.ratePercent(), "KRW", null, "G", 1_000L,
            null, null, null, null, null, "BASE", null, null, true);
        var sibling = new CalculationRule(2L, Set.of(SpendingCategory.CAFE), false, false, other.ratePercent(),
            "KRW", null, "G", 1_000L, null, null, null, null, null, "BASE", null, null, true);
        when(ruleQuery.findForCalculation(PRODUCT)).thenReturn(List.of(shared, sibling));
        // 같은 그룹의 다른 규칙이 확인된 거래에서 800원을 썼다. 그룹의 남은 한도는 200원이다.
        var confirmed = new TransactionAssignment(9, CARD, 800, Map.of("2", 800L), false, false);

        var estimate = estimator.estimate(input(card(0, true), transaction(1, 50_000, false, 3)), actual(confirmed));

        assertThat(estimate.of(CARD)).isEqualTo(200L);
    }

    @Test
    void ignoresTheSharedLimitOfARuleForAnotherPerformanceTier() {
        // 같은 그룹이지만 전월 실적 40만 원 이상 구간의 규칙(한도 100원)은 실적이 0원인 이 카드에는 적용되지 않는다.
        // 지금 적용되는 규칙의 공유 한도(1,000원)로 계산해야 한다.
        var current = new CalculationRule(1L, Set.of(), true, false, new BigDecimal("10"), "KRW", null, "G", 1_000L,
            null, null, null, null, null, "BASE", null, null, true);
        var otherTier = new CalculationRule(2L, Set.of(SpendingCategory.CAFE), false, false, new BigDecimal("5"),
            "KRW", null, "G", 100L, null, null, null, null, null, "BASE", 400_000L, null, true);
        when(ruleQuery.findForCalculation(PRODUCT)).thenReturn(List.of(current, otherTier));

        var estimate = estimator.estimate(input(card(0, true), transaction(1, 50_000, false, 3)), actual());

        assertThat(estimate.of(CARD)).isEqualTo(1_000L);
    }

    @Test
    void doesNotUseRulesThatCannotBeAppliedToAnUnknownMerchant() {
        var base = allMerchants(1, "5", null);
        List<CalculationRule> unusable = List.of(
            with(base, false, false, "BASE", true, null, null, null),          // 전 가맹점이 아님
            with(base, true, true, "BASE", true, null, null, null),            // 가맹점 지정
            with(base, true, false, "BASE", false, null, null, null),          // 승인 전
            with(base, true, false, "PREFER_HIGHER", true, null, null, null),  // 우대 규칙
            with(base, true, false, "ADDITIONAL", true, null, null, null),     // 추가 혜택
            with(base, true, false, "BASE", true, null, 10_000L, null),        // 일 한도(계산하지 않는 한도)
            with(base, true, false, "BASE", true, null, null, "IN_STORE_DIRECT")); // 결제 경로 조건
        when(ruleQuery.findForCalculation(PRODUCT)).thenReturn(unusable);

        var estimate = estimator.estimate(input(card(0, true), transaction(1, 50_000, false, 3)), actual());

        assertThat(estimate.of(CARD)).isNull();
        assertThat(estimate.total()).isNull();
    }

    @Test
    void respectsThePreviousMonthPerformanceCondition() {
        var needsPerformance = with(allMerchants(1, "1", null), true, false, "BASE", true, 400_000L, null, null);
        when(ruleQuery.findForCalculation(PRODUCT)).thenReturn(List.of(needsPerformance));
        var tx = transaction(1, 10_000, false, 3);

        assertThat(estimator.estimate(input(card(400_000, true), tx), actual()).of(CARD)).isEqualTo(100L);
        // 실적이 모자라면 쓰지 않는다
        assertThat(estimator.estimate(input(card(399_999, true), tx), actual()).of(CARD)).isNull();
        // 전월 실적을 모르면 조건이 있는 규칙은 쓰지 않는다
        assertThat(estimator.estimate(input(card(400_000, false), tx), actual()).of(CARD)).isNull();
    }

    @Test
    void hasNoEstimateForACardWithoutUnidentifiedTransactions() {
        when(ruleQuery.findForCalculation(PRODUCT)).thenReturn(List.of(allMerchants(1, "5", null)));

        var estimate = estimator.estimate(input(card(0, true), transaction(1, 10_000, true, 3)), actual());

        assertThat(estimate.of(CARD)).isNull();
        assertThat(estimate.total()).isNull();
    }

    @Test
    void ignoresConfirmedTransactionsWhenEstimating() {
        when(ruleQuery.findForCalculation(PRODUCT)).thenReturn(List.of(allMerchants(1, "10", null)));

        var estimate = estimator.estimate(input(card(0, true),
            transaction(1, 20_000, true, 3), transaction(2, 5_000, false, 4)), actual());

        assertThat(estimate.of(CARD)).isEqualTo(500L); // 미확인 5,000원만 10%
    }
}
