package com.richreach.report.calculation;

import com.richreach.benefit.dto.BenefitResult;
import com.richreach.benefit.service.BenefitRuleSupport;
import com.richreach.card.dto.CalculationRule;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportTransaction;
import java.util.List;
import java.util.Map;

/** Uses only an unambiguous, approved rule and observed prior benefit usage. */
public final class ReportBenefitDiagnostics {
    private ReportBenefitDiagnostics() {}

    public record Flags(boolean performanceBlocked, boolean limitReached) {}

    public static Flags forPurchase(ReportCard card, ReportTransaction purchase, BenefitResult result,
                                    List<CalculationRule> rules, Map<String, Long> priorByRule) {
        if (result == null || result.totalBenefit() != 0 || !purchase.merchantIdentified()) {
            return new Flags(false, false);
        }
        List<CalculationRule> matches = rules.stream()
            .filter(CalculationRule::ruleEngineReady)
            .filter(BenefitRuleSupport::usableForPurchases)
            .filter(rule -> rule.allMerchants() || rule.categories().contains(purchase.category()))
            .filter(rule -> rule.perTransactionMinKrw() == null
                || purchase.netAmount() >= rule.perTransactionMinKrw()).toList();
        if (matches.size() != 1) return new Flags(false, false);
        CalculationRule rule = matches.get(0);
        if (!card.previousMonthSpendKnown()) return new Flags(false, false);
        boolean performanceBlocked = (rule.previousMonthMinKrw() != null
            && card.previousMonthSpend() < rule.previousMonthMinKrw())
            || (rule.previousMonthMaxExclusiveKrw() != null
                && card.previousMonthSpend() >= rule.previousMonthMaxExclusiveKrw());
        if (performanceBlocked) return new Flags(true, false);
        long used = priorByRule.getOrDefault(String.valueOf(rule.id()), 0L);
        boolean monthlyCap = rule.monthlyLimit() != null && used >= rule.monthlyLimit();
        long groupUsed = rules.stream()
            .filter(candidate -> rule.capGroupId() != null
                && rule.capGroupId().equals(candidate.capGroupId()))
            .mapToLong(candidate -> priorByRule.getOrDefault(String.valueOf(candidate.id()), 0L)).sum();
        boolean sharedCap = rule.sharedMonthlyLimit() != null
            && groupUsed >= rule.sharedMonthlyLimit();
        return new Flags(false, monthlyCap || sharedCap);
    }
}
