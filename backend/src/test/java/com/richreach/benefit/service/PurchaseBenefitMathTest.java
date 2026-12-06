package com.richreach.benefit.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.richreach.benefit.dto.BenefitPurchase;
import com.richreach.benefit.dto.BenefitResult;
import com.richreach.card.dto.CalculationRule;
import com.richreach.global.category.SpendingCategory;
import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.Test;

class PurchaseBenefitMathTest {

    private static CalculationRule rule(long id, int percent, Long min, Long cap, String group, Long shared,
                                        boolean merchantSpecific) {
        return new CalculationRule(id, Set.of(SpendingCategory.CAFE), false, merchantSpecific,
            BigDecimal.valueOf(percent), "KRW", cap, group, shared, null, null, null, null, null,
            "BASE", null, null, true, min);
    }

    private static BenefitPurchase purchase(long id, long amount, int day, boolean identified) {
        return new BenefitPurchase(id, LocalDateTime.of(2026, 11, day, 12, 0), SpendingCategory.CAFE,
            amount, identified);
    }

    @Test
    void transactionMinimumUsesTheCurrentPurchaseNotTheMonthlySum() {
        CalculationRule rule = rule(1, 20, 10_000L, 4_000L, null, null, false);
        Map<Long, BenefitResult> result = PurchaseBenefitMath.calculate(List.of(rule), List.of(
            purchase(1, 9_999, 1, true), purchase(2, 10_000, 2, true), purchase(3, 20_000, 3, true)), 0, true);
        assertThat(result.get(1L).totalBenefit()).isZero();
        assertThat(result.get(2L).totalBenefit()).isEqualTo(2_000);
        assertThat(result.get(3L).totalBenefit()).isEqualTo(2_000); // 월 한도 4천 원의 잔액
        assertThat(PurchaseBenefitMath.calculate(List.of(rule), List.of(purchase(3, 20_000, 3, true)), 0, true)
            .get(3L).totalBenefit()).isEqualTo(4_000);
    }

    @Test
    void perPurchaseCeilingIsSeparateFromTheMonthlyWallet() {
        CalculationRule rule = new CalculationRule(1L, Set.of(SpendingCategory.CAFE), false, false,
            BigDecimal.valueOf(20), "KRW", null, null, null, null, null, null, null, null,
            "BASE", null, null, true, 10_000L, 4_000L);
        Map<Long, BenefitResult> result = PurchaseBenefitMath.calculate(List.of(rule), List.of(
            purchase(1, 10_000, 1, true), purchase(2, 50_000, 2, true)), 0, true);
        assertThat(result.get(1L).totalBenefit()).isEqualTo(2_000);
        assertThat(result.get(2L).totalBenefit()).isEqualTo(4_000);
    }

    @Test
    void sharedCapIsOneWalletAndRefundReplaysIt() {
        List<CalculationRule> rules = List.of(
            rule(1, 20, null, null, "CAFE", 5_000L, false),
            rule(2, 10, null, null, "CAFE", 5_000L, false));
        List<BenefitPurchase> purchases = List.of(purchase(1, 10_000, 1, true),
            purchase(2, 10_000, 2, true), purchase(3, 10_000, 3, true));
        Map<Long, BenefitResult> result = PurchaseBenefitMath.calculate(rules, purchases, 0, true);
        assertThat(result.values().stream().mapToLong(BenefitResult::totalBenefit).sum()).isEqualTo(5_000);
        assertThat(result.get(3L).totalBenefit()).isZero();
        Map<Long, BenefitResult> refunded = PurchaseBenefitMath.calculate(rules, List.of(
            purchase(1, 0, 1, true), purchase(2, 10_000, 2, true), purchase(3, 10_000, 3, true)), 0, true);
        assertThat(refunded.get(3L).totalBenefit()).isPositive();
    }

    @Test
    void unidentifiedAndPaymentRouteRulesDoNotCreateBenefit() {
        List<CalculationRule> rules = List.of(rule(1, 20, null, null, null, null, false),
            rule(2, 50, null, null, null, null, true));
        Map<Long, BenefitResult> result = PurchaseBenefitMath.calculate(rules, List.of(
            purchase(1, 10_000, 1, false), purchase(2, 10_000, 2, true)), 0, true);
        assertThat(result.get(1L).totalBenefit()).isZero();
        assertThat(result.get(2L).totalBenefit()).isEqualTo(2_000);
    }

    @Test
    void identifiedEtcPurchaseDoesNotReceiveAllMerchantBenefit() {
        CalculationRule all = new CalculationRule(1L, Set.of(), true, false,
            BigDecimal.ONE, "KRW", null, null, null, null, null, null, null, null,
            "BASE", null, null, true, null);
        BenefitPurchase etc = new BenefitPurchase(1L, LocalDateTime.of(2026, 11, 1, 12, 0),
            SpendingCategory.ETC, 10_000L, true);
        BenefitPurchase cafe = purchase(2L, 10_000L, 2, true);
        Map<Long, BenefitResult> result = PurchaseBenefitMath.calculate(List.of(all), List.of(etc, cafe), 0, true);
        assertThat(result.get(1L).totalBenefit()).isZero();
        assertThat(result.get(2L).totalBenefit()).isEqualTo(100);
    }

    @Test
    void fixedPerTransactionBenefitRespectsMinimumAndMonthlyCap() {
        CalculationRule fixed = new CalculationRule(11L, Set.of(SpendingCategory.CAFE), false, false,
            null, "KRW", 3_000L, null, null, null, null, null, null, null,
            "BASE", 300_000L, null, true, 5_000L, null, 2_000L, "PER_TRANSACTION");
        List<BenefitPurchase> purchases = List.of(purchase(1, 4_999, 1, true),
            purchase(2, 5_000, 2, true), purchase(3, 5_000, 3, true));
        Map<Long, BenefitResult> met = PurchaseBenefitMath.calculate(List.of(fixed), purchases, 300_000L, true);
        assertThat(met.get(1L).totalBenefit()).isZero();
        assertThat(met.get(2L).totalBenefit()).isEqualTo(2_000L);
        assertThat(met.get(3L).totalBenefit()).isEqualTo(1_000L);
        assertThat(PurchaseBenefitMath.calculate(List.of(fixed), purchases, 299_999L, true)
            .values().stream().mapToLong(BenefitResult::totalBenefit).sum()).isZero();
    }

    @Test
    void percentageRuleWithTransactionBasisStillUsesItsRate() {
        CalculationRule percentage = new CalculationRule(12L, Set.of(SpendingCategory.CAFE), false, false,
            BigDecimal.TEN, "KRW", null, null, null, null, null, null, null, null,
            "BASE", null, null, true, null, null, null, "PER_TRANSACTION");
        BenefitResult result = PurchaseBenefitMath.calculate(List.of(percentage),
            List.of(purchase(1, 10_000, 1, true)), 0L, true).get(1L);
        assertThat(result.totalBenefit()).isEqualTo(1_000L);
    }

    @Test
    void duplicateRuleIdCannotBeCountedTwice() {
        CalculationRule same = rule(11, 10, null, null, null, null, false);
        assertThatThrownBy(() -> PurchaseBenefitMath.calculate(List.of(same, same),
            List.of(purchase(1, 10_000, 1, true)), 0L, true))
            .isInstanceOf(IllegalArgumentException.class)
            .hasMessageContaining("중복");
    }

    @Test
    void confirmedCalculationCannotUseUnverifiedRuleEvenWhenCalledDirectly() {
        CalculationRule unverified = new CalculationRule(13L, Set.of(SpendingCategory.CAFE), false, false,
            BigDecimal.valueOf(20), "KRW", null, null, null, null, null, null, null, null,
            "BASE", null, null, false);
        List<BenefitPurchase> purchases = List.of(purchase(1, 10_000, 1, true));
        assertThat(PurchaseBenefitMath.calculate(List.of(unverified), purchases, 0L, true)
            .get(1L).totalBenefit()).isZero();
        assertThat(PurchaseBenefitMath.calculate(List.of(unverified), purchases, 0L, false)
            .get(1L).totalBenefit()).isEqualTo(2_000L);
    }

    @Test
    void tierBoundarySelectsExactlyOneRate() {
        CalculationRule low = new CalculationRule(11L, Set.of(SpendingCategory.CAFE), false, false,
            BigDecimal.valueOf(5), "KRW", null, null, null, null, null, null, null, null,
            "BASE", 300_000L, 600_000L, true);
        CalculationRule high = new CalculationRule(12L, Set.of(SpendingCategory.CAFE), false, false,
            BigDecimal.valueOf(10), "KRW", null, null, null, null, null, null, null, null,
            "BASE", 600_000L, null, true);
        List<BenefitPurchase> purchases = List.of(purchase(1, 10_000, 1, true));
        assertThat(PurchaseBenefitMath.calculate(List.of(low, high), purchases, 599_999L, true)
            .get(1L).totalBenefit()).isEqualTo(500L);
        assertThat(PurchaseBenefitMath.calculate(List.of(low, high), purchases, 600_000L, true)
            .get(1L).totalBenefit()).isEqualTo(1_000L);
    }

    @Test
    void countLimitsAndIndependentAdditionsApplyToEligiblePurchases() {
        CalculationRule counted = new CalculationRule(11L, Set.of(SpendingCategory.CAFE), false, false,
            BigDecimal.valueOf(10), "KRW", null, null, null, null, 1, 2, null, null,
            "BASE", null, null, true);
        CalculationRule additional = new CalculationRule(12L, Set.of(SpendingCategory.CAFE), false, false,
            BigDecimal.valueOf(5), "KRW", null, null, null, null, null, null, null, null,
            "ADDITIONAL", null, null, true);
        Map<Long, BenefitResult> got = PurchaseBenefitMath.calculate(List.of(counted, additional),
            List.of(purchase(1, 10_000, 1, true), purchase(2, 10_000, 1, true),
                purchase(3, 10_000, 2, true)), 0L, true);
        assertThat(got.get(1L).totalBenefit()).isEqualTo(1_500L);
        assertThat(got.get(2L).totalBenefit()).isEqualTo(500L);
        assertThat(got.get(3L).totalBenefit()).isEqualTo(1_500L);
    }

    @Test
    void overseasBonusCannotBeAppliedToDomesticShopping() {
        CalculationRule base = new CalculationRule(21L, Set.of(), true, false, BigDecimal.valueOf(1.5),
            "POINT", null, null, null, null, null, null, null, null,
            "BASE", 500_000L, null, true, null, null, null, null,
            null, null, null, "전체 가맹점");
        CalculationRule overseas = new CalculationRule(22L, Set.of(), true, false, BigDecimal.valueOf(5),
            "POINT", 15_000L, null, null, null, null, null, null, null,
            "ADDITIONAL", 500_000L, null, true, null, null, null, null,
            null, null, null, "해외 가맹점");
        BenefitPurchase mart = new BenefitPurchase(1L, LocalDateTime.of(2026, 12, 6, 12, 0),
            SpendingCategory.CONVENIENCE_STORE, 100_000L, true, false, "이마트");
        assertThat(PurchaseBenefitMath.calculate(List.of(base, overseas), List.of(mart), 500_000L, true)
            .get(1L).totalBenefit()).isEqualTo(1_500L);
    }

    @Test
    void namedMartGetsHigherSpecialRateWithoutStackingBaseAndKeepsItsWallet() {
        CalculationRule base = new CalculationRule(31L, Set.of(), true, false, BigDecimal.ONE,
            "KRW", null, null, null, null, null, null, null, null,
            "BASE", 400_000L, null, true);
        CalculationRule mart = new CalculationRule(32L, Set.of(SpendingCategory.CONVENIENCE_STORE), false, true,
            BigDecimal.TEN, "KRW", 5_000L, "life", 20_000L, null, null, null, null, null,
            "PREFER_HIGHER", 400_000L, null, true, null, null, null, null,
            "이마트|홈플러스|롯데마트", "EMART|HOMEPLUS|LOTTE_MART", null, "마트");
        List<BenefitPurchase> purchases = List.of(
            new BenefitPurchase(1L, LocalDateTime.of(2026, 12, 6, 12, 0),
                SpendingCategory.CONVENIENCE_STORE, 100_000L, true, false, "이마트"),
            new BenefitPurchase(2L, LocalDateTime.of(2026, 12, 7, 12, 0),
                SpendingCategory.CONVENIENCE_STORE, 100_000L, true, false, "홈플러스"),
            new BenefitPurchase(3L, LocalDateTime.of(2026, 12, 8, 12, 0),
                SpendingCategory.CONVENIENCE_STORE, 100_000L, true, false, "일반마트"));
        Map<Long, BenefitResult> result = PurchaseBenefitMath.calculate(List.of(base, mart), purchases, 400_000L, true);
        assertThat(result.get(1L).totalBenefit()).isEqualTo(5_000L);
        assertThat(result.get(2L).totalBenefit()).isEqualTo(1_000L); // mart's own monthly cap is spent; base remains
        assertThat(result.get(3L).totalBenefit()).isEqualTo(1_000L);
    }

    @Test
    void namedMartBrandsAllMatchButGenericMartDoesNot() {
        CalculationRule mart = new CalculationRule(41L, Set.of(SpendingCategory.CONVENIENCE_STORE), false, true,
            BigDecimal.TEN, "KRW", 5_000L, null, null, null, null, null, null, null,
            "PREFER_HIGHER", 400_000L, null, true, null, null, null, null,
            "이마트|홈플러스|롯데마트", "EMART|HOMEPLUS|LOTTE_MART", null, "마트");
        for (String brand : List.of("이마트", "롯데마트", "홈플러스")) {
            BenefitPurchase purchase = new BenefitPurchase(1L, LocalDateTime.of(2026, 12, 6, 12, 0),
                SpendingCategory.CONVENIENCE_STORE, 100_000L, true, false, brand);
            assertThat(PurchaseBenefitMath.calculate(List.of(mart), List.of(purchase), 400_000L, true)
                .get(1L).totalBenefit()).as(brand).isEqualTo(5_000L);
        }
        BenefitPurchase generic = new BenefitPurchase(2L, LocalDateTime.of(2026, 12, 6, 12, 0),
            SpendingCategory.CONVENIENCE_STORE, 100_000L, true, false, "마트");
        assertThat(PurchaseBenefitMath.calculate(List.of(mart), List.of(generic), 400_000L, true)
            .get(2L).totalBenefit()).isZero();
        BenefitPurchase branch = new BenefitPurchase(3L, LocalDateTime.of(2026, 12, 6, 12, 0),
            SpendingCategory.CONVENIENCE_STORE, 100_000L, true, false, "이마트 용산점");
        BenefitPurchase ssm = new BenefitPurchase(4L, LocalDateTime.of(2026, 12, 6, 12, 0),
            SpendingCategory.CONVENIENCE_STORE, 100_000L, true, false, "이마트 에브리데이 강남점");
        assertThat(PurchaseBenefitMath.calculate(List.of(mart), List.of(branch), 400_000L, true)
            .get(3L).totalBenefit()).isEqualTo(5_000L);
        assertThat(PurchaseBenefitMath.calculate(List.of(mart), List.of(ssm), 400_000L, true)
            .get(4L).totalBenefit()).isZero();
    }

    @Test
    void directCardPaymentRuleIsAllowedButOtherPaymentRouteIsNotAssumed() {
        CalculationRule direct = new CalculationRule(50L, Set.of(SpendingCategory.CONVENIENCE_STORE),
            false, true, BigDecimal.TEN, "KRW", 5_000L, null, null, null, null, null, null, null,
            "BASE", null, null, true, null, null, null, null, "이마트", null, "DIRECT_CARD", "이마트");
        BenefitPurchase purchase = new BenefitPurchase(1L, LocalDateTime.of(2026, 12, 6, 12, 0),
            SpendingCategory.CONVENIENCE_STORE, 100_000L, true, false, "이마트");
        assertThat(PurchaseBenefitMath.calculate(List.of(direct), List.of(purchase), 0L, true)
            .get(1L).totalBenefit()).isEqualTo(5_000L);
        CalculationRule payOnly = new CalculationRule(51L, Set.of(SpendingCategory.CONVENIENCE_STORE),
            false, true, BigDecimal.TEN, "KRW", 5_000L, null, null, null, null, null, null, null,
            "BASE", null, null, true, null, null, null, null, "이마트", null, "KB_PAY", "이마트");
        assertThat(PurchaseBenefitMath.calculate(List.of(payOnly), List.of(purchase), 0L, true)
            .get(1L).totalBenefit()).isZero();
    }

    @Test
    void outbackDiscountNeedsPerformanceAndStopsAtMonthlyCap() {
        CalculationRule dining = new CalculationRule(42L, Set.of(SpendingCategory.DINING), false, false,
            BigDecimal.TEN, "KRW", 5_000L, null, null, null, null, null, null, null,
            "ADDITIONAL", 600_000L, null, true);
        BenefitPurchase outback = new BenefitPurchase(1L, LocalDateTime.of(2026, 12, 6, 12, 0),
            SpendingCategory.DINING, 100_000L, true, false, "아웃백");
        assertThat(PurchaseBenefitMath.calculate(List.of(dining), List.of(outback), 599_999L, true)
            .get(1L).totalBenefit()).isZero();
        assertThat(PurchaseBenefitMath.calculate(List.of(dining), List.of(outback), 600_000L, true)
            .get(1L).totalBenefit()).isEqualTo(5_000L);
    }
}
