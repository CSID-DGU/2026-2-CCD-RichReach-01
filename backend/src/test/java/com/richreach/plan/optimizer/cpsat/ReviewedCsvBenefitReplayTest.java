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
import java.io.InputStreamReader;
import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.apache.commons.csv.CSVFormat;
import org.junit.jupiter.api.Test;

/** Existing schema rows from the locally refined CSV, replayed by the real planner. */
class ReviewedCsvBenefitReplayTest {

    private record SourceRule(String benefitId, long productId, CalculationRule rule) {}

    private static List<SourceRule> loadReviewedRows() throws Exception {
        var stream = ReviewedCsvBenefitReplayTest.class.getResourceAsStream("/reviewed_six_benefits.csv");
        assertThat(stream).isNotNull();
        try (var reader = new InputStreamReader(stream, StandardCharsets.UTF_8)) {
            var rows = CSVFormat.DEFAULT.builder().setHeader().setSkipHeaderRecord(true).build().parse(reader);
            List<SourceRule> result = new ArrayList<>();
            long index = 1;
            for (var row : rows) {
                assertThat(row.get("category")).isEqualTo("ALL_MERCHANTS");
                assertThat(row.get("reward_unit")).isEqualTo("KRW");
                assertThat(row.get("merchants")).isEmpty();
                assertThat(row.get("payment_methods")).isEmpty();
                assertThat(row.get("rule_engine_ready")).isEqualTo("true");
                Long cap = row.get("monthly_limit").isEmpty() ? null : Long.valueOf(row.get("monthly_limit"));
                Long previous = row.get("previous_month_min_krw").isEmpty() ? null
                    : Long.valueOf(row.get("previous_month_min_krw"));
                var rule = new CalculationRule(index, Set.of(), true, false,
                    new BigDecimal(row.get("rate_percent")), "KRW", cap, null, null,
                    null, null, null, null, null, "BASE", previous, null,
                    Boolean.parseBoolean(row.get("rule_engine_ready")));
                result.add(new SourceRule(row.get("benefit_id"), index + 100, rule));
                index++;
            }
            return result;
        }
    }

    @Test
    void reviewedValuesReplayWithoutTurningOnProductionApproval() throws Exception {
        var source = loadReviewedRows();
        assertThat(source).hasSize(6);
        var purchase = new BenefitPurchase(1L, LocalDateTime.of(2026, 11, 1, 12, 0),
            SpendingCategory.CAFE, 10_000L, true);
        var properties = new BenefitProperties("simple", BenefitProperties.RuleSelection.ALL);
        var query = new LocalRules(source);
        var calculator = new SimpleBenefitCalculator(query, properties);
        Map<String, Long> bySource = new HashMap<>();
        for (var entry : source) {
            var result = calculator.calculatePurchases(entry.productId(), List.of(purchase), 0L).get(1L);
            bySource.put(entry.benefitId(), result.totalBenefit());
            assertThat(result.confirmedOnly()).isFalse(); // ALL mode labels every result as reference-only.
        }
        assertThat(bySource).containsEntry("hyundai_ZROE3_base", 80L)
            .containsEntry("hyundai_ZROSCE3_A002", 80L)
            .containsEntry("hyundai_ZRUP_A003", 80L)
            .containsEntry("nh_90000232_A001", 30L)
            .containsEntry("nh_90010178_A001", 100L)
            .containsEntry("woori_cardDetail_standard2Super_base", 200L);
    }

    @Test
    void reviewedRowsParticipateInConfirmedOnlyCalculation() throws Exception {
        var source = loadReviewedRows();
        var calculator = new SimpleBenefitCalculator(new LocalRules(source),
            new BenefitProperties("simple", BenefitProperties.RuleSelection.READY_ONLY));
        var purchase = new BenefitPurchase(1L, LocalDateTime.of(2026, 11, 1, 12, 0),
            SpendingCategory.CAFE, 10_000L, true);
        assertThat(source.stream().mapToLong(entry -> calculator.calculatePurchases(entry.productId(),
            List.of(purchase), 0L).get(1L).totalBenefit()).sum()).isEqualTo(570L);
    }

    @Test
    void threeAndFiveCardOptimizationUseTheLoadedRates() throws Exception {
        var source = loadReviewedRows();
        var properties = new BenefitProperties("simple", BenefitProperties.RuleSelection.ALL);
        var query = new LocalRules(source);
        var runner = new CpSatPlanStrategyRunner(query,
            new SimpleBenefitCalculator(query, properties), properties);
        var three = run(runner, source.subList(0, 3));
        assertThat(three.success()).isTrue();
        assertThat(three.expectedBenefit()).isEqualTo(80L);
        var five = run(runner, source.subList(1, 6));
        assertThat(five.success()).isTrue();
        assertThat(five.expectedBenefit()).isEqualTo(200L);
    }

    private static com.richreach.plan.optimizer.PlanStrategyResult run(
        CpSatPlanStrategyRunner runner, List<SourceRule> source) {
        var cards = source.stream().map(x -> new CardInput(x.productId(), x.productId(), 0L)).toList();
        var purchase = new BenefitPurchase(-1L, LocalDateTime.of(2026, 11, 1, 12, 0),
            SpendingCategory.CAFE, 10_000L, true, true);
        var input = new PlanStrategyInput(1L, YearMonth.of(2026, 11),
            Map.of(SpendingCategory.CAFE, 10_000L), cards, Duration.ofSeconds(5),
            List.of(purchase), Map.of());
        return runner.run(input);
    }

    private static final class LocalRules extends BenefitRuleQueryService {
        private final Map<Long, CalculationRule> data = new HashMap<>();

        LocalRules(List<SourceRule> source) {
            super(null, null, null);
            source.forEach(x -> data.put(x.productId(), x.rule()));
        }

        @Override
        public List<CalculationRule> findForCalculation(long cardProductId) {
            var rule = data.get(cardProductId);
            return rule == null ? List.of() : List.of(rule);
        }
    }
}
