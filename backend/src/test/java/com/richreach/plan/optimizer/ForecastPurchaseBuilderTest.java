package com.richreach.plan.optimizer;

import static org.assertj.core.api.Assertions.assertThat;

import com.richreach.benefit.dto.BenefitPurchase;
import com.richreach.global.category.SpendingCategory;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;

class ForecastPurchaseBuilderTest {
    @Test
    void scalesPreviousPurchasesWithoutChangingTheConfirmedBudget() {
        List<BenefitPurchase> history = List.of(
            new BenefitPurchase(1, LocalDateTime.of(2026, 10, 1, 12, 0), SpendingCategory.CAFE, 10_000, true),
            new BenefitPurchase(2, LocalDateTime.of(2026, 10, 2, 12, 0), SpendingCategory.CAFE, 20_000, true));
        List<BenefitPurchase> forecast = ForecastPurchaseBuilder.build(YearMonth.of(2026, 11),
            Map.of(SpendingCategory.CAFE, 12_001L, SpendingCategory.DINING, 5_000L), history,
            LocalDateTime.of(2026, 11, 1, 0, 0));

        assertThat(forecast.stream().filter(p -> p.category() == SpendingCategory.CAFE)
            .mapToLong(BenefitPurchase::amount).sum()).isEqualTo(12_001);
        assertThat(forecast.stream().filter(p -> p.category() == SpendingCategory.DINING)
            .mapToLong(BenefitPurchase::amount).sum()).isEqualTo(5_000);
        assertThat(forecast.stream().filter(p -> p.category() == SpendingCategory.DINING)
            .allMatch(p -> !p.merchantIdentified())).isTrue();
        assertThat(forecast).allMatch(BenefitPurchase::forecast);
    }

    @Test
    void remembersWhichCardEachForecastPurchaseCameFrom() {
        List<BenefitPurchase> history = List.of(
            new BenefitPurchase(1, LocalDateTime.of(2026, 10, 1, 12, 0), SpendingCategory.CAFE, 10_000, true),
            new BenefitPurchase(2, LocalDateTime.of(2026, 10, 2, 12, 0), SpendingCategory.CAFE, 20_000, true));
        ForecastPurchaseBuilder.Forecast forecast = ForecastPurchaseBuilder.build(YearMonth.of(2026, 11),
            Map.of(SpendingCategory.CAFE, 30_000L, SpendingCategory.DINING, 5_000L), history,
            LocalDateTime.of(2026, 11, 1, 0, 0), Map.of(1L, 11L, 2L, 22L), 11L);

        List<BenefitPurchase> cafe = forecast.purchases().stream()
            .filter(p -> p.category() == SpendingCategory.CAFE).toList();
        // 직전 달에 그 카드로 쓴 거래는 그 카드가 원래 카드다.
        assertThat(cafe).hasSize(2);
        assertThat(cafe.stream().filter(p -> p.amount() == 10_000).findFirst().orElseThrow().id())
            .matches(id -> forecast.preferredCardByPurchase().get(id) == 11L);
        assertThat(cafe.stream().filter(p -> p.amount() == 20_000).findFirst().orElseThrow().id())
            .matches(id -> forecast.preferredCardByPurchase().get(id) == 22L);
        // 직전 달 거래가 없는 업종의 덩어리 거래는 대체 카드가 원래 카드다.
        BenefitPurchase dining = forecast.purchases().stream()
            .filter(p -> p.category() == SpendingCategory.DINING).findFirst().orElseThrow();
        assertThat(forecast.preferredCardByPurchase().get(dining.id())).isEqualTo(11L);
    }

    @Test
    void forecastPurchasesKeepTheMerchantNameOfTheirSource() {
        List<BenefitPurchase> history = List.of(
            new BenefitPurchase(1, LocalDateTime.of(2026, 10, 1, 12, 0), SpendingCategory.CAFE, 10_000, true,
                false, "스타벅스"),
            new BenefitPurchase(2, LocalDateTime.of(2026, 10, 2, 12, 0), SpendingCategory.CAFE, 20_000, true,
                false, "이디야"));
        List<BenefitPurchase> forecast = ForecastPurchaseBuilder.build(YearMonth.of(2026, 11),
            Map.of(SpendingCategory.CAFE, 30_000L, SpendingCategory.DINING, 5_000L), history,
            LocalDateTime.of(2026, 11, 1, 0, 0));

        List<BenefitPurchase> cafe = forecast.stream().filter(p -> p.category() == SpendingCategory.CAFE).toList();
        assertThat(cafe).extracting(BenefitPurchase::merchantName).containsExactlyInAnyOrder("스타벅스", "이디야");
        // 결제 경로는 알 수 없어서 오프라인 직접결제로 두지 않는다.
        assertThat(cafe).noneMatch(BenefitPurchase::inStoreDirect);
        // 직전 달 거래가 없는 업종의 덩어리 거래에는 이름이 없다.
        assertThat(forecast.stream().filter(p -> p.category() == SpendingCategory.DINING).findFirst().orElseThrow()
            .merchantName()).isNull();
    }

    @Test
    void leavesTheCardUndecidedWhenNothingIsKnown() {
        ForecastPurchaseBuilder.Forecast forecast = ForecastPurchaseBuilder.build(YearMonth.of(2026, 11),
            Map.of(SpendingCategory.DINING, 5_000L), List.of(), LocalDateTime.of(2026, 11, 1, 0, 0),
            Map.of(), null);

        assertThat(forecast.purchases()).hasSize(1);
        assertThat(forecast.preferredCardByPurchase()).isEmpty();
    }
}
