package com.richreach.report.service;

import com.richreach.benefit.config.BenefitProperties;
import com.richreach.benefit.dto.BenefitPurchase;
import com.richreach.global.category.SpendingCategory;
import java.time.LocalDateTime;
import com.richreach.benefit.service.BenefitRuleSupport;
import com.richreach.benefit.service.PurchaseRuleMatcher;
import com.richreach.card.dto.CalculationRule;
import com.richreach.card.service.BenefitRuleQueryService;
import com.richreach.report.dto.AssignmentResult;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import com.richreach.report.dto.TransactionAssignment;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Predicate;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * 가맹점을 확인하지 못한 거래가 받았을 기본 적립을 추정한다. 업종·가맹점과 상관없이 받는 "전 가맹점" 혜택만 쓰고, 확인된 거래의 혜택
 * 계산에는 영향을 주지 않는다. 받은 혜택(A)에 더하지 않고 별도 값으로만 쓴다.
 *
 * <p>적립에서 제외되는 거래(세금, 공과금, 상품권 등)가 미확인 거래에 섞여 있을 수 있어서 실제보다 클 수 있다. 그래서 추정값이다.
 *
 * <p>쓰는 규칙은 아래를 모두 만족하는 것뿐이다.
 * <ul>
 *   <li>승인된 규칙(설정이 확인된 규칙만일 때)</li>
 *   <li>전 가맹점 규칙이고 가맹점이 지정되지 않음</li>
 *   <li>BASE이거나 모드가 없음 (우대·대체·연간 보너스는 다른 혜택과의 관계를 따져야 해서 뺀다)</li>
 *   <li>비율 혜택이고 마일리지가 아님</li>
 *   <li>일 한도, 횟수 한도처럼 계산하지 않는 한도가 없음</li>
 *   <li>결제 경로·해외 조건이 걸리지 않음 (최종 계산과 같은 {@link PurchaseRuleMatcher} 기준)</li>
 *   <li>전월실적 조건을 채움. 전월실적을 모르는데 조건이 있으면 쓰지 않는다.</li>
 * </ul>
 * 월 한도와 공유 한도는 확인된 거래가 이미 쓴 혜택을 뺀 남은 한도까지만 쓴다.
 */
@Component
@RequiredArgsConstructor
public class UnidentifiedBenefitEstimator {

    /** 가맹점도 결제 경로도 알 수 없는 거래. 전 가맹점 규칙이 이런 거래에 적용될 수 있는지 미리 가려 볼 때 쓴다. */
    private static final BenefitPurchase PROBE = new BenefitPurchase(0, LocalDateTime.of(2000, 1, 1, 0, 0),
        SpendingCategory.ETC, 1, false);

    private final BenefitRuleQueryService ruleQuery;
    private final BenefitProperties properties;

    /**
     * @param byCard 카드별 추정 혜택(원). 미확인 거래가 없거나 쓸 수 있는 규칙이 없는 카드는 없다.
     */
    public record Estimate(Map<Long, Long> byCard) {

        public Estimate {
            byCard = Map.copyOf(byCard);
        }

        /** 모든 카드의 합계. 추정한 카드가 하나도 없으면 {@code null}이다. */
        public Long total() {
            return byCard.isEmpty() ? null : byCard.values().stream().mapToLong(Long::longValue).sum();
        }

        public Long of(long cardId) {
            return byCard.get(cardId);
        }

        public static Estimate none() {
            return new Estimate(Map.of());
        }
    }

    @Transactional(readOnly = true)
    public Estimate estimate(ReportInput input, AssignmentResult actual) {
        boolean readyOnly = properties.ruleSelection() == BenefitProperties.RuleSelection.READY_ONLY;
        Map<Long, Long> byCard = new LinkedHashMap<>();
        for (ReportCard card : input.cards()) {
            List<ReportTransaction> unidentified = input.transactions().stream()
                .filter(t -> t.actualCardId() == card.cardId() && !t.merchantIdentified()).toList();
            if (unidentified.isEmpty()) {
                continue;
            }
            List<CalculationRule> allRules = ruleQuery.findForCalculation(card.cardProductId());
            List<CalculationRule> usable = allRules.stream()
                .filter(rule -> usable(rule, card, readyOnly))
                .sorted(Comparator.comparing(CalculationRule::ratePercent).reversed()
                    .thenComparing(CalculationRule::id))
                .toList();
            if (usable.isEmpty()) {
                continue;
            }
            byCard.put(card.cardId(), estimateCard(unidentified, allRules, usable, usedByRule(actual, card),
                rule -> appliesNow(rule, card, readyOnly)));
        }
        return new Estimate(byCard);
    }

    private static long estimateCard(List<ReportTransaction> unidentified, List<CalculationRule> allRules,
                                     List<CalculationRule> usable, Map<String, Long> usedByRule,
                                     Predicate<CalculationRule> appliesNow) {
        // 한도는 확인된 거래가 먼저 쓴 만큼 줄어든다. 사용량은 한도를 공유하는 모든 규칙(업종 전용 규칙 포함)을 함께 센다.
        // 공유 한도의 크기는 거래별 계산과 같이 "지금 적용되는 규칙"에서만 정한다. 다른 실적 구간의 규칙 한도는 쓰지 않는다.
        Map<String, Long> groupUsed = new HashMap<>();
        Map<String, Long> groupCap = new HashMap<>();
        for (CalculationRule rule : allRules) {
            String group = rule.capGroupId();
            if (group == null || group.isBlank()) {
                continue;
            }
            groupUsed.merge(group, usedByRule.getOrDefault(String.valueOf(rule.id()), 0L), Math::addExact);
            if (rule.sharedMonthlyLimit() != null && appliesNow.test(rule)) {
                groupCap.merge(group, rule.sharedMonthlyLimit(), Math::min);
            }
        }
        Map<Long, Long> ruleUsed = new HashMap<>();
        for (CalculationRule rule : usable) {
            ruleUsed.put(rule.id(), usedByRule.getOrDefault(String.valueOf(rule.id()), 0L));
        }
        long total = 0;
        for (ReportTransaction transaction : unidentified) {
            for (CalculationRule rule : usable) {
                if (!PurchaseRuleMatcher.matches(rule, transaction.toPurchase())) {
                    continue;
                }
                long benefit = BigDecimal.valueOf(transaction.netAmount()).multiply(rule.ratePercent())
                    .divide(BigDecimal.valueOf(100), 0, RoundingMode.FLOOR).longValueExact();
                if (rule.monthlyLimit() != null) {
                    benefit = Math.min(benefit, Math.max(0, rule.monthlyLimit() - ruleUsed.get(rule.id())));
                }
                String group = rule.capGroupId();
                boolean grouped = group != null && !group.isBlank() && groupCap.containsKey(group);
                if (grouped) {
                    benefit = Math.min(benefit, Math.max(0, groupCap.get(group) - groupUsed.get(group)));
                }
                if (benefit <= 0) {
                    continue;
                }
                ruleUsed.merge(rule.id(), benefit, Math::addExact);
                if (group != null && !group.isBlank()) {
                    groupUsed.merge(group, benefit, Math::addExact);
                }
                total = Math.addExact(total, benefit);
            }
        }
        return total;
    }

    private static boolean usable(CalculationRule rule, ReportCard card, boolean readyOnly) {
        String mode = rule.ruleMode();
        boolean percentage = rule.fixedAmount() == null && rule.ratePercent() != null
            && rule.ratePercent().signum() >= 0;
        if (rule.id() == null || (readyOnly && !rule.ruleEngineReady()) || !rule.allMerchants()
            || rule.merchantSpecific() || !(mode == null || "BASE".equals(mode)) || !percentage
            || "MILE".equals(rule.rewardUnit()) || BenefitRuleSupport.hasUnmodelledLimits(rule)) {
            return false;
        }
        // 결제 경로(오프라인 직접결제 등)나 해외 전용 조건이 있는 규칙은 미확인 거래에 쓸 수 없다. (최종 계산과 같은 기준)
        if (!PurchaseRuleMatcher.matches(rule, PROBE)) {
            return false;
        }
        boolean hasPerformanceCondition = rule.previousMonthMinKrw() != null
            || rule.previousMonthMaxExclusiveKrw() != null;
        if (hasPerformanceCondition && !card.previousMonthSpendKnown()) {
            return false;
        }
        return (rule.previousMonthMinKrw() == null || card.previousMonthSpend() >= rule.previousMonthMinKrw())
            && (rule.previousMonthMaxExclusiveKrw() == null
                || card.previousMonthSpend() < rule.previousMonthMaxExclusiveKrw());
    }

    /** 거래별 계산이 이 규칙을 지금 적용하는지(승인, 계산 가능한 형태, 전월 실적 구간). 공유 한도를 정할 때 쓴다. */
    private static boolean appliesNow(CalculationRule rule, ReportCard card, boolean readyOnly) {
        return (!readyOnly || rule.ruleEngineReady()) && BenefitRuleSupport.usableForPurchases(rule)
            && (rule.previousMonthMinKrw() == null || card.previousMonthSpend() >= rule.previousMonthMinKrw())
            && (rule.previousMonthMaxExclusiveKrw() == null
                || card.previousMonthSpend() < rule.previousMonthMaxExclusiveKrw());
    }

    /** 확인된 거래가 이 카드에서 규칙별로 쓴 혜택 합계. */
    private static Map<String, Long> usedByRule(AssignmentResult actual, ReportCard card) {
        Map<String, Long> used = new HashMap<>();
        for (TransactionAssignment assignment : actual.assignments()) {
            if (assignment.cardId() == card.cardId()) {
                assignment.benefitByRule().forEach((id, amount) -> used.merge(id, amount, Math::addExact));
            }
        }
        return used;
    }
}
