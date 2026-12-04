package com.richreach.benefit.service;

import com.richreach.card.dto.CalculationRule;

/** Conditions that a monthly category aggregate cannot evaluate exactly. */
public final class BenefitRuleSupport {

    private BenefitRuleSupport() {
    }

    /**
     * 거래별 혜택 계산({@link PurchaseBenefitMath})이 쓸 수 있는 형태의 규칙인지. 원문 확인 여부와 전월실적은 따로 본다.
     */
    public static boolean usableForPurchases(CalculationRule rule) {
        String mode = rule.ruleMode();
        boolean percentage = rule.fixedAmount() == null && rule.ratePercent() != null
            && rule.ratePercent().signum() >= 0;
        boolean fixedPerTransaction = rule.ratePercent() == null && rule.fixedAmount() != null
            && rule.fixedAmount() >= 0 && rule.eligibleSpendMonthlyLimit() == null
            && "PER_TRANSACTION".equals(rule.amountBasis());
        return rule.id() != null && !rule.merchantSpecific()
            && (percentage || fixedPerTransaction)
            && !"MILE".equals(rule.rewardUnit())
            && rule.annualCountLimit() == null
            && !("REPLACES_BASE".equals(mode) || "PREFER_HIGHER".equals(mode) || "ANNUAL_BONUS".equals(mode));
    }

    public static boolean hasUnmodelledLimits(CalculationRule rule) {
        return rule.fixedAmount() != null || rule.dailyLimit() != null || rule.dailyCountLimit() != null
            || rule.monthlyCountLimit() != null || rule.annualCountLimit() != null
            || rule.eligibleSpendMonthlyLimit() != null || rule.perTransactionMinKrw() != null
            || rule.perTransactionMaxKrw() != null;
    }
}
