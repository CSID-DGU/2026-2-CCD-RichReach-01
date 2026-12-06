package com.richreach.recommendation;

import static org.assertj.core.api.Assertions.assertThat;

import com.richreach.TestcontainersConfiguration;
import com.richreach.benefit.dto.BenefitPurchase;
import com.richreach.benefit.service.BenefitCalculator;
import com.richreach.card.dto.CalculationRule;
import com.richreach.card.service.BenefitCategoryMapper;
import com.richreach.card.service.BenefitRuleQueryService;
import com.richreach.global.category.SpendingCategory;
import java.security.SecureRandom;
import java.time.LocalDateTime;
import java.util.Base64;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.annotation.Import;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

/** Final three-card data is read from MySQL through the production rule query service. */
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
@SpringBootTest
class ThreeCardRuleDbTest {
    @DynamicPropertySource
    static void encryptionKey(DynamicPropertyRegistry registry) {
        byte[] key = new byte[32];
        new SecureRandom().nextBytes(key);
        registry.add("app.encryption.key", () -> Base64.getEncoder().encodeToString(key));
    }

    @Autowired JdbcTemplate jdbc;
    @Autowired BenefitRuleQueryService query;
    @Autowired BenefitCalculator calculator;
    @Autowired BenefitCategoryMapper categories;

    @Test
    void threeCardsUseDatabaseRulesWithPerformanceCapsAndMerchantRoutes() {
        long ibk = product("bc", "103991", "IBK포인트(3.8)");
        long kb = product("kb", "09063", "굿데이올림카드");
        long nh = product("nh", "90010515", "zgm 할인카드");
        rule(ibk, "bc_103991_base", "ALL_MERCHANTS", null, 1.5, "POINT", null, "BASE", 500000, null, null, true);
        rule(ibk, "bc_103991_overseas", "ALL_MERCHANTS", null, 5, "POINT", 15000L, "ADDITIONAL", 500000, null, null, false);
        rule(kb, "kb_09063_food_cafe", "DINING|CAFE|CONVENIENCE|PHARMACY", null, 10, "KRW", 5000L, "ADDITIONAL", 600000, null, null, true);
        rule(kb, "kb_09063_mart", "LARGE_MART", "이마트|롯데마트|홈플러스", 10, "KRW", 3000L, "BASE", 300000, 600000L, "IN_STORE_DIRECT", true);
        rule(kb, "kb_09063_mart_60", "LARGE_MART", "이마트|롯데마트|홈플러스", 10, "KRW", 5000L, "BASE", 600000, 1200000L, "IN_STORE_DIRECT", true);
        rule(kb, "kb_09063_mart_120", "LARGE_MART", "이마트|롯데마트|홈플러스", 10, "KRW", 10000L, "BASE", 1200000, null, "IN_STORE_DIRECT", true);
        rule(nh, "nh_90010515_domestic", "ALL_MERCHANTS", null, 1, "KRW", null, "BASE", 400000, null, null, true);
        rule(nh, "nh_90010515_mart", "LARGE_MART", "이마트|롯데마트|홈플러스", 10, "KRW", 5000L, "PREFER_HIGHER", 400000, null, "IN_STORE_DIRECT", true);
        categories.refresh();
        assertThat(value(kb, 600000, SpendingCategory.DINING, "아웃백", false)).isEqualTo(5000);
        assertThat(value(ibk, 500000, SpendingCategory.DINING, "아웃백", false)).isEqualTo(1500);
        assertThat(value(nh, 400000, SpendingCategory.DINING, "아웃백", false)).isEqualTo(1000);
        for (String merchant : List.of("이마트", "롯데마트", "홈플러스")) {
            assertThat(value(kb, 600000, SpendingCategory.CONVENIENCE_STORE, merchant, true)).isEqualTo(5000);
            assertThat(value(nh, 400000, SpendingCategory.CONVENIENCE_STORE, merchant, true)).isEqualTo(5000);
            assertThat(value(kb, 600000, SpendingCategory.CONVENIENCE_STORE, merchant, false)).isZero();
        }
        assertThat(value(kb, 300000, SpendingCategory.CONVENIENCE_STORE, "이마트 용산점", true)).isEqualTo(3000);
        assertThat(value(kb, 1200000, SpendingCategory.CONVENIENCE_STORE, "이마트", true)).isEqualTo(10000);
        assertThat(value(kb, 600000, SpendingCategory.CONVENIENCE_STORE, "이마트 에브리데이", true)).isZero();
        assertThat(value(kb, 299999, SpendingCategory.CONVENIENCE_STORE, "이마트", true)).isZero();
        assertThat(value(nh, 399999, SpendingCategory.CONVENIENCE_STORE, "이마트", true)).isZero();
        assertThat(query.findForCalculation(kb)).hasSize(4);
        var first = new BenefitPurchase(1, LocalDateTime.of(2026, 12, 6, 12, 0),
            SpendingCategory.CONVENIENCE_STORE, 100000, true, false, "이마트", true);
        var second = new BenefitPurchase(2, LocalDateTime.of(2026, 12, 7, 12, 0),
            SpendingCategory.CONVENIENCE_STORE, 100000, true, false, "이마트", true);
        var kbMonth = calculator.calculatePurchases(kb, List.of(first, second), 600000,
            query.findForCalculation(kb));
        assertThat(kbMonth.get(1L).totalBenefit()).isEqualTo(5000);
        assertThat(kbMonth.get(2L).totalBenefit()).isZero();
        var nhMonth = calculator.calculatePurchases(nh, List.of(first, second), 400000,
            query.findForCalculation(nh));
        assertThat(nhMonth.get(1L).totalBenefit()).isEqualTo(5000);
        assertThat(nhMonth.get(2L).totalBenefit()).isEqualTo(1000);
    }

    private long product(String issuer, String cardId, String name) {
        jdbc.update("INSERT INTO card_products(issuer_code,issuer,card_id,card_name,card_type,card_status,product_class,recommendable,source_snapshot_date,source_text_sha256,review_status) VALUES (?,?,?,?, 'credit','listed','PAYMENT_CARD',true,'2026-12-06',?,'REVIEWED_SUBSET')",
            issuer, issuer, cardId, name, "a".repeat(64));
        return jdbc.queryForObject("SELECT id FROM card_products WHERE issuer_code=? AND card_id=?", Long.class, issuer, cardId);
    }

    private void rule(long product, String sourceId, String category, String merchants, double rate,
                      String unit, Long cap, String mode, long min, Long max, String route, boolean ready) {
        jdbc.update("INSERT INTO benefit_rules(card_product_id,source_benefit_id,benefit_type,category,category_name,merchants,target_raw,payment_methods,rate_percent,reward_unit,monthly_limit,monthly_limit_status,rule_mode,review_status,rule_engine_ready,source_scope_id,extraction_method) VALUES (?,?,?,?,?,?,?,?,?,?,?,'LIMITED',?,'SNAPSHOT_FIELDS_REVIEWED',?,?,'TEXT_LINE')",
            product, sourceId, "POINT".equals(unit) ? "POINT" : "DISCOUNT", category, category,
            merchants, sourceId.equals("kb_09063_food_cafe") ? "음식점·커피전문점·편의점·약국"
                : merchants == null ? category : merchants, route, rate, unit, cap, mode, ready, sourceId);
        long id = jdbc.queryForObject("SELECT id FROM benefit_rules WHERE source_benefit_id=?", Long.class, sourceId);
        jdbc.update("INSERT INTO performance_tiers(benefit_rule_id,previous_month_min_krw,previous_month_max_exclusive_krw,previous_month_requirement_status) VALUES (?,?,?,'MINIMUM')", id, min, max);
    }

    private long value(long product, long previous, SpendingCategory category, String merchant, boolean inStore) {
        List<CalculationRule> rules = query.findForCalculation(product);
        var purchase = new BenefitPurchase(1, LocalDateTime.of(2026, 12, 6, 12, 0), category,
            100000, true, false, merchant, inStore);
        return calculator.calculatePurchases(product, List.of(purchase), previous, rules).get(1L).totalBenefit();
    }
}
