package com.richreach.plan.optimizer.cpsat;

import static org.assertj.core.api.Assertions.assertThat;

import com.richreach.benefit.config.BenefitProperties;
import com.richreach.benefit.dto.BenefitPurchase;
import com.richreach.benefit.service.SimpleBenefitCalculator;
import com.richreach.card.dto.CalculationRule;
import com.richreach.card.service.BenefitRuleQueryService;
import com.richreach.global.category.SpendingCategory;
import com.richreach.plan.optimizer.PlanStrategyInput;
import com.richreach.plan.optimizer.PlanStrategyInput.CardInput;
import com.richreach.plan.optimizer.PlanStrategyResult;
import java.math.BigDecimal;
import java.time.Duration;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.Test;

class ForecastCpSatPlannerTest {
    private static final YearMonth MONTH = YearMonth.of(2026, 11);
    private final BenefitProperties properties = new BenefitProperties("simple",
        BenefitProperties.RuleSelection.READY_ONLY);
    private final Rules rules = new Rules();
    private final CpSatPlanStrategyRunner runner = new CpSatPlanStrategyRunner(rules,
        new SimpleBenefitCalculator(rules, properties), properties);

    private static CalculationRule rule(long id, int rate, Long minimum, Long cap) {
        return new CalculationRule(id, Set.of(SpendingCategory.CAFE), false, false,
            BigDecimal.valueOf(rate), "KRW", cap, null, null, null, null, null, null, null,
            "BASE", null, null, true, minimum);
    }

    private static BenefitPurchase forecast(long id, long amount, int day) {
        return new BenefitPurchase(id, LocalDateTime.of(2026, 11, day, 12, 0),
            SpendingCategory.CAFE, amount, true, true);
    }

    private PlanStrategyInput input(BenefitPurchase... purchases) {
        long budget = java.util.Arrays.stream(purchases).mapToLong(BenefitPurchase::amount).sum();
        return new PlanStrategyInput(1, MONTH, Map.of(SpendingCategory.CAFE, budget),
            List.of(new CardInput(11, 101, 300_000), new CardInput(22, 202, 300_000)),
            Duration.ofSeconds(5), List.of(purchases), Map.of());
    }

    @Test
    void minimumIsCheckedAgainstEachForecastPurchase() {
        rules.first = List.of(rule(1, 20, 10_000L, 4_000L));
        rules.second = List.of(rule(2, 5, null, null));

        PlanStrategyResult small = runner.run(input(forecast(-1, 5_000, 1), forecast(-2, 5_000, 2)));
        assertThat(small.success()).isTrue();
        assertThat(small.expectedBenefit()).isEqualTo(500);
        assertThat(small.allocations()).singleElement()
            .satisfies(allocation -> assertThat(allocation.userCardId()).isEqualTo(22));

        PlanStrategyResult large = runner.run(input(forecast(-1, 10_000, 1)));
        assertThat(large.success()).isTrue();
        assertThat(large.expectedBenefit()).isEqualTo(2_000);
        assertThat(large.allocations()).singleElement()
            .satisfies(allocation -> assertThat(allocation.userCardId()).isEqualTo(11));
    }

    @Test
    void approvedPurchaseConsumesTheSharedWalletBeforeFutureAllocation() {
        rules.first = List.of(new CalculationRule(1L, Set.of(SpendingCategory.CAFE), false, false,
            BigDecimal.valueOf(20), "KRW", null, "CAFE_WALLET", 3_000L,
            null, null, null, null, null, "BASE", null, null, true));
        rules.second = List.of(rule(2, 5, null, null));
        BenefitPurchase approved = new BenefitPurchase(1L,
            LocalDateTime.of(2026, 11, 1, 12, 0), SpendingCategory.CAFE, 10_000, true);
        PlanStrategyInput input = new PlanStrategyInput(1, MONTH,
            Map.of(SpendingCategory.CAFE, 20_000L),
            List.of(new CardInput(11, 101, 300_000), new CardInput(22, 202, 300_000)),
            Duration.ofSeconds(5), List.of(forecast(-1, 10_000, 2)), Map.of(11L, List.of(approved)));

        PlanStrategyResult result = runner.runWithCommitted(input,
            Map.of(11L, Map.of(SpendingCategory.CAFE, 10_000L)));

        assertThat(result.success()).isTrue();
        assertThat(result.expectedBenefit()).isEqualTo(3_000);
        assertThat(result.allocations()).singleElement().satisfies(allocation -> {
            assertThat(allocation.userCardId()).isEqualTo(11L);
            assertThat(allocation.targetAmount()).isEqualTo(20_000L);
        });
    }

    @Test
    void etcForecastMustNotConsumeAnImaginaryRewardInTheOptimizationModel() {
        rules.first = List.of(new CalculationRule(1L, Set.of(), true, false,
            BigDecimal.TEN, "KRW", 1_000L, null, null, null, null, null, null, null,
            "BASE", null, null, true));
        rules.second = List.of(rule(2, 5, null, null));
        var etc = new BenefitPurchase(-2L, LocalDateTime.of(2026, 11, 1, 12, 0),
            SpendingCategory.ETC, 10_000L, true, true);
        var input = new PlanStrategyInput(1, MONTH,
            Map.of(SpendingCategory.CAFE, 10_000L, SpendingCategory.ETC, 10_000L),
            List.of(new CardInput(11, 101, 300_000), new CardInput(22, 202, 300_000)),
            Duration.ofSeconds(5), List.of(etc, forecast(-1, 10_000, 2)), Map.of());

        var result = runner.run(input);

        assertThat(result.success()).isTrue();
        assertThat(result.violations(input)).isEmpty();
        assertThat(result.expectedBenefit()).isEqualTo(1_000);
        assertThat(result.allocations().stream()
            .filter(a -> a.category() == SpendingCategory.ETC)
            .mapToLong(PlanStrategyResult.Allocation::expectedBenefit).sum()).isZero();
    }

    @Test
    void fixedAmountRuleIsIncludedInMonthlyOptimization() {
        rules.first = List.of(new CalculationRule(1L, Set.of(SpendingCategory.CAFE), false, false,
            null, "KRW", 3_000L, null, null, null, null, null, null, null,
            "BASE", null, null, true, 5_000L, null, 2_000L, "PER_TRANSACTION"));
        rules.second = List.of(rule(2, 5, null, null));

        PlanStrategyResult result = runner.run(input(forecast(-1, 10_000, 1)));

        assertThat(result.success()).isTrue();
        assertThat(result.expectedBenefit()).isEqualTo(2_000L);
        assertThat(result.allocations()).singleElement()
            .satisfies(allocation -> assertThat(allocation.userCardId()).isEqualTo(11L));
    }

    private static CalculationRule moded(long id, int rate, String mode, Long monthlyLimit) {
        return new CalculationRule(id, Set.of(SpendingCategory.CAFE), false, false,
            BigDecimal.valueOf(rate), "KRW", monthlyLimit, null, null, null, null, null, null, null,
            mode, null, null, true);
    }

    @Test
    void preferHigherRuleReplacesTheBaseRuleUntilItsMonthlyLimitIsUsed() {
        // 우대 10%(월 500원 한도)와 기본 1%. 첫 거래는 우대 500원, 한도를 다 쓴 둘째 거래는 기본 100원이다.
        rules.first = List.of(moded(1, 1, "BASE", null), moded(2, 10, "PREFER_HIGHER", 500L));
        rules.second = List.of();

        PlanStrategyResult result = runner.run(input(forecast(-1, 10_000, 1), forecast(-2, 10_000, 2)));

        assertThat(result.success()).isTrue();
        assertThat(result.expectedBenefit()).isEqualTo(600);
        assertThat(result.allocations()).singleElement()
            .satisfies(allocation -> assertThat(allocation.userCardId()).isEqualTo(11L));
    }

    @Test
    void baseRuleIsKeptWhenThePreferHigherRuleIsSmaller() {
        rules.first = List.of(moded(1, 5, "BASE", null), moded(2, 1, "PREFER_HIGHER", null));
        rules.second = List.of();

        PlanStrategyResult result = runner.run(input(forecast(-1, 10_000, 1)));

        assertThat(result.success()).isTrue();
        assertThat(result.expectedBenefit()).isEqualTo(500);
    }

    @Test
    void cardWithAPreferHigherRuleWinsTheAllocationWhenItIsBetter() {
        // 우대 규칙을 모르던 때는 기본 1%뿐인 카드가 5% 카드에 졌다.
        rules.first = List.of(moded(1, 1, "BASE", null), moded(2, 10, "PREFER_HIGHER", null));
        rules.second = List.of(moded(3, 5, "BASE", null));

        PlanStrategyResult result = runner.run(input(forecast(-1, 10_000, 1)));

        assertThat(result.success()).isTrue();
        assertThat(result.expectedBenefit()).isEqualTo(1_000);
        assertThat(result.allocations()).singleElement()
            .satisfies(allocation -> assertThat(allocation.userCardId()).isEqualTo(11L));
    }

    @Test
    void preferHigherRuleRequiringInStorePaymentIsNotCountedForAForecastWithoutIt() {
        // 우대 10%는 오프라인 직접결제 조건이 있다. 예상 거래에는 그 사실이 없어서 최종 계산이 제외하므로 모델도 제외해야 한다.
        rules.first = List.of(moded(1, 1, "BASE", null), new CalculationRule(2L, Set.of(SpendingCategory.CAFE),
            false, false, BigDecimal.TEN, "KRW", null, null, null, null, null, null, null, null,
            "PREFER_HIGHER", null, null, true, null, null, null, null, null, null, "IN_STORE_DIRECT", null));
        rules.second = List.of(moded(3, 5, "BASE", null));

        PlanStrategyResult result = runner.run(input(forecast(-1, 10_000, 1)));

        assertThat(result.success()).isTrue();
        assertThat(result.expectedBenefit()).isEqualTo(500);
        assertThat(result.allocations()).singleElement()
            .satisfies(allocation -> assertThat(allocation.userCardId()).isEqualTo(22L));
    }

    private PlanStrategyInput inputWithPreferred(Map<Long, Long> preferred, BenefitPurchase... purchases) {
        long budget = java.util.Arrays.stream(purchases).mapToLong(BenefitPurchase::amount).sum();
        return new PlanStrategyInput(1, MONTH, Map.of(SpendingCategory.CAFE, budget),
            List.of(new CardInput(11, 101, 300_000), new CardInput(22, 202, 300_000)),
            Duration.ofSeconds(5), List.of(purchases), Map.of(), preferred);
    }

    @Test
    void spendWithoutBenefitStaysOnTheCardItCameFrom() {
        // 어느 카드에도 혜택 규칙이 없다. 예상 거래는 원래 쓰던 카드 22에 있어야 한다. (임의로 번호가 낮은 카드로 몰리지 않는다)
        rules.first = List.of();
        rules.second = List.of();

        PlanStrategyResult result = runner.run(inputWithPreferred(Map.of(-1L, 22L, -2L, 22L),
            forecast(-1, 10_000, 1), forecast(-2, 5_000, 2)));

        assertThat(result.success()).isTrue();
        assertThat(result.expectedBenefit()).isZero();
        assertThat(result.allocations()).singleElement().satisfies(allocation -> {
            assertThat(allocation.userCardId()).isEqualTo(22L);
            assertThat(allocation.targetAmount()).isEqualTo(15_000L);
        });
    }

    @Test
    void aBetterBenefitStillWinsOverTheCardItCameFrom() {
        // 원래 카드(11)에는 혜택이 없고 카드 22는 5%다. 혜택이 우선이라 22로 간다.
        rules.first = List.of();
        rules.second = List.of(rule(2, 5, null, null));

        PlanStrategyResult result = runner.run(inputWithPreferred(Map.of(-1L, 11L), forecast(-1, 10_000, 1)));

        assertThat(result.success()).isTrue();
        assertThat(result.expectedBenefit()).isEqualTo(500);
        assertThat(result.allocations()).singleElement()
            .satisfies(allocation -> assertThat(allocation.userCardId()).isEqualTo(22L));
    }

    @Test
    void theCardItCameFromBreaksTiesBetweenEqualBenefits() {
        // 두 카드가 같은 5%라 혜택이 같다. 각 거래는 원래 카드에 남는다.
        rules.first = List.of(rule(1, 5, null, null));
        rules.second = List.of(rule(2, 5, null, null));

        PlanStrategyResult result = runner.run(inputWithPreferred(Map.of(-1L, 22L, -2L, 11L),
            forecast(-1, 10_000, 1), forecast(-2, 20_000, 2)));

        assertThat(result.success()).isTrue();
        assertThat(result.expectedBenefit()).isEqualTo(1_500);
        assertThat(result.allocations()).hasSize(2);
        assertThat(result.allocations()).anySatisfy(a -> {
            assertThat(a.userCardId()).isEqualTo(22L);
            assertThat(a.targetAmount()).isEqualTo(10_000L);
        });
        assertThat(result.allocations()).anySatisfy(a -> {
            assertThat(a.userCardId()).isEqualTo(11L);
            assertThat(a.targetAmount()).isEqualTo(20_000L);
        });
    }

    @Test
    void preferenceIsOnlyUsedWhileTheObjectiveStaysInsideLongRange() {
        // 보상 상한 합 10억, 예상 거래 10억: 약 1e18로 여유 안
        assertThat(ForecastCpSatPlanner.preferenceFits(1_000_000_000L, 1_000_000_000L)).isTrue();
        // 예상 거래 20억에 보상 상한 합 60억(100% 규칙 3장): 약 1.2e19로 long을 넘는다
        assertThat(ForecastCpSatPlanner.preferenceFits(6_000_000_000L, 2_000_000_000L)).isFalse();
        // 여유(1/4)를 넘는 경계: 곱이 long 안이어도 솔버 여유가 없으면 쓰지 않는다
        assertThat(ForecastCpSatPlanner.preferenceFits(3_000_000_000L, 1_000_000_000L)).isFalse();
        // 곱셈 자체가 넘치는 값도 예외 없이 false
        assertThat(ForecastCpSatPlanner.preferenceFits(Long.MAX_VALUE, 5L)).isFalse();
    }

    @Test
    void hugeBudgetStillProducesAPlanWithoutThePreference() {
        // 금액이 커서 보조 기준을 끄더라도 혜택 최대화 결과는 그대로 나와야 한다.
        rules.first = List.of(rule(1, 100, null, null));
        rules.second = List.of(rule(2, 100, null, null));

        PlanStrategyResult result = runner.run(inputWithPreferred(Map.of(-1L, 22L),
            forecast(-1, 1_900_000_000L, 1)));

        assertThat(result.success()).isTrue();
        assertThat(result.expectedBenefit()).isEqualTo(1_900_000_000L);
    }

    /** 가맹점이 지정된 규칙. 실제 DB 규칙처럼 merchantSpecific=true이고 가맹점 이름이 merchants에 들어 있다. */
    private static CalculationRule merchantRule(long id, int rate, String merchants, String paymentMethods) {
        return new CalculationRule(id, Set.of(SpendingCategory.CAFE), false, true,
            BigDecimal.valueOf(rate), "KRW", null, null, null, null, null, null, null, null,
            "BASE", null, null, true, null, null, null, null, merchants, null, paymentMethods, null);
    }

    private static BenefitPurchase namedForecast(long id, long amount, int day, String merchantName) {
        return new BenefitPurchase(id, LocalDateTime.of(2026, 11, day, 12, 0),
            SpendingCategory.CAFE, amount, true, true, merchantName);
    }

    @Test
    void merchantSpecificRuleIsUsedForForecastPurchasesFromThatMerchant() {
        // 카드 11: 스타벅스 10%, 카드 22: 전 가맹점 5%. 스타벅스 예상 거래는 10% 카드로 간다.
        rules.first = List.of(merchantRule(1, 10, "스타벅스", null));
        rules.second = List.of(rule(2, 5, null, null));

        PlanStrategyResult result = runner.run(input(namedForecast(-1, 10_000, 1, "스타벅스")));

        assertThat(result.success()).isTrue();
        assertThat(result.expectedBenefit()).isEqualTo(1_000);
        assertThat(result.allocations()).singleElement()
            .satisfies(allocation -> assertThat(allocation.userCardId()).isEqualTo(11L));
    }

    @Test
    void merchantSpecificRuleIsIgnoredForAnotherMerchant() {
        rules.first = List.of(merchantRule(1, 10, "스타벅스", null));
        rules.second = List.of(rule(2, 5, null, null));

        PlanStrategyResult result = runner.run(input(namedForecast(-1, 10_000, 1, "투썸플레이스")));

        assertThat(result.success()).isTrue();
        assertThat(result.expectedBenefit()).isEqualTo(500);
        assertThat(result.allocations()).singleElement()
            .satisfies(allocation -> assertThat(allocation.userCardId()).isEqualTo(22L));
    }

    @Test
    void merchantSpecificRuleDoesNotApplyToAForecastWithoutAMerchantName() {
        // 직전 달 거래가 없어 이름을 알 수 없는 예상 거래에는 가맹점 지정 규칙을 쓰지 않는다.
        rules.first = List.of(merchantRule(1, 10, "스타벅스", null));
        rules.second = List.of(rule(2, 5, null, null));

        PlanStrategyResult result = runner.run(input(forecast(-1, 10_000, 1)));

        assertThat(result.success()).isTrue();
        assertThat(result.expectedBenefit()).isEqualTo(500);
        assertThat(result.allocations()).singleElement()
            .satisfies(allocation -> assertThat(allocation.userCardId()).isEqualTo(22L));
    }

    @Test
    void merchantRuleThatNeedsInStorePaymentIsNotUsedBecauseTheForecastCannotConfirmIt() {
        // 오프라인 직접결제 조건이 있는 규칙은 예상 거래가 결제 경로를 알 수 없어 제외된다. (최종 계산과 같은 기준)
        rules.first = List.of(merchantRule(1, 10, "이마트", "IN_STORE_DIRECT"));
        rules.second = List.of(rule(2, 5, null, null));

        PlanStrategyResult result = runner.run(input(namedForecast(-1, 10_000, 1, "이마트")));

        assertThat(result.success()).isTrue();
        assertThat(result.expectedBenefit()).isEqualTo(500);
        assertThat(result.allocations()).singleElement()
            .satisfies(allocation -> assertThat(allocation.userCardId()).isEqualTo(22L));
    }

    private static final class Rules extends BenefitRuleQueryService {
        private List<CalculationRule> first = List.of();
        private List<CalculationRule> second = List.of();

        Rules() {
            super(null, null, null);
        }

        @Override
        public List<CalculationRule> findForCalculation(long cardProductId) {
            return cardProductId == 101 ? first : second;
        }
    }
}
