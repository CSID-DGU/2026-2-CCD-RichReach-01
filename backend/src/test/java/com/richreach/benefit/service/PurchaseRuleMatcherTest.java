package com.richreach.benefit.service;

import static org.assertj.core.api.Assertions.assertThat;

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

class PurchaseRuleMatcherTest {

    private static BenefitPurchase actual(String merchant) {
        // 카드사 거래를 옮길 때 쓰는 7개 인자 생성자. 매장 결제 여부는 가맹점명으로 추정한다.
        return new BenefitPurchase(1L, LocalDateTime.of(2026, 12, 5, 18, 36),
            SpendingCategory.CONVENIENCE_STORE, 53_600L, true, false, merchant);
    }

    private static CalculationRule inStoreMartRule() {
        return new CalculationRule(60L, Set.of(SpendingCategory.CONVENIENCE_STORE), false, true,
            BigDecimal.TEN, "KRW", 5_000L, null, null, null, null, null, null, null,
            "BASE", null, null, true, null, null, null, null,
            "이마트|홈플러스|롯데마트", "EMART|HOMEPLUS|LOTTE_MART", "IN_STORE_DIRECT", "마트");
    }

    @Test
    void branchNameOfALargeMartIsTreatedAsInStore() {
        assertThat(actual("이마트일산점").inStoreDirect()).isTrue();
        assertThat(actual("(주)이마트일산점").inStoreDirect()).isTrue();
        assertThat(actual("㈜이마트 일산점").inStoreDirect()).isTrue();
        assertThat(actual("주식회사 홈플러스 강서점").inStoreDirect()).isTrue();
        assertThat(actual("롯데마트 잠실점").inStoreDirect()).isTrue();
    }

    @Test
    void brandOnlyOnlineOrOtherFormatsAreNotAssumedInStore() {
        assertThat(actual("이마트").inStoreDirect()).isFalse();
        assertThat(actual("이마트몰").inStoreDirect()).isFalse();
        assertThat(actual("이마트 온라인점").inStoreDirect()).isFalse();
        assertThat(actual("이마트 상품권점").inStoreDirect()).isFalse();
        assertThat(actual("이마트 에브리데이 강남점").inStoreDirect()).isFalse();
        assertThat(actual("이마트24강남점").inStoreDirect()).isFalse();
        assertThat(actual("(주)이마트24 강남점").inStoreDirect()).isFalse();
        assertThat(actual("신선계란").inStoreDirect()).isFalse();
        assertThat(actual(null).inStoreDirect()).isFalse();
    }

    @Test
    void corporateMarkIsRemovedBeforeSymbolsSoNamesStartingWithJuAreKept() {
        assertThat(PurchaseRuleMatcher.isLargeMartBranch("주유소")).isFalse();
        assertThat(PurchaseRuleMatcher.isLargeMartBranch("주이마트일산점")).isFalse();
    }

    @Test
    void userEnteredRouteIsNeverOverridden() {
        BenefitPurchase online = new BenefitPurchase(1L, LocalDateTime.of(2026, 12, 5, 18, 36),
            SpendingCategory.CONVENIENCE_STORE, 53_600L, true, false, "이마트일산점", false);
        assertThat(online.inStoreDirect()).isFalse();
    }

    @Test
    void inStoreMartRuleNowAppliesToAnActualBranchTransaction() {
        CalculationRule rule = inStoreMartRule();
        Map<Long, BenefitResult> branch = PurchaseBenefitMath.calculate(List.of(rule),
            List.of(actual("(주)이마트일산점")), 0L, true);
        assertThat(branch.get(1L).totalBenefit()).isEqualTo(5_000L);
        Map<Long, BenefitResult> brandOnly = PurchaseBenefitMath.calculate(List.of(rule),
            List.of(actual("이마트")), 0L, true);
        assertThat(brandOnly.get(1L).totalBenefit()).isZero();
        // 편의점 이마트24는 대형마트 혜택을 받지 않는다.
        assertThat(PurchaseBenefitMath.calculate(List.of(rule), List.of(actual("이마트24강남점")), 0L, true)
            .get(1L).totalBenefit()).isZero();
    }
}
