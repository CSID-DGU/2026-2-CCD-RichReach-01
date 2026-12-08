package com.richreach.report.calculation;

import com.richreach.benefit.dto.BenefitResult;
import com.richreach.benefit.service.BenefitRuleSupport;
import com.richreach.benefit.service.PurchaseRuleMatcher;
import com.richreach.card.dto.CalculationRule;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportTransaction;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.List;
import java.util.Map;

/** Explains only a performance or cap restriction supported by the matching rules and observed usage. */
public final class ReportBenefitDiagnostics {
    private ReportBenefitDiagnostics() {}

    public record Flags(boolean performanceBlocked, boolean limitReached) {}

    public static Flags forPurchase(ReportCard card, ReportTransaction purchase, BenefitResult result,
                                    List<CalculationRule> rules, Map<String, Long> priorByRule) {
        if (result == null || !purchase.merchantIdentified()) return new Flags(false, false);
        List<CalculationRule> matches = rules.stream()
            .filter(CalculationRule::ruleEngineReady)
            .filter(BenefitRuleSupport::usableForPurchases)
            .filter(rule -> rule.allMerchants() || rule.categories().contains(purchase.category()))
            .filter(rule -> PurchaseRuleMatcher.matches(rule, purchase.toPurchase()))
            .filter(rule -> rule.perTransactionMinKrw() == null
                || purchase.netAmount() >= rule.perTransactionMinKrw()).toList();
        if (matches.isEmpty() || !card.previousMonthSpendKnown()) return new Flags(false, false);
        List<CalculationRule> eligible = matches.stream().filter(rule -> performanceMet(card, rule)).toList();
        if (eligible.isEmpty()) return new Flags(true, false);
        if (result.totalBenefit() == 0 && eligible.size() != matches.size())
            return new Flags(false, false);

        // A zero-benefit purchase has a known cap cause only when every eligible rule is exhausted.
        boolean allCapped = true;
        boolean partlyCapped = false;
        for (CalculationRule rule : eligible) {
            long raw = rawBenefit(rule, purchase.netAmount());
            if (raw <= 0) {
                allCapped = false;
                continue;
            }
            long used = priorByRule.getOrDefault(String.valueOf(rule.id()), 0L);
            long remaining = rule.monthlyLimit() == null ? Long.MAX_VALUE
                : Math.max(0, rule.monthlyLimit() - used);
            if (rule.capGroupId() != null && rule.sharedMonthlyLimit() != null) {
                long groupUsed = rules.stream()
                    .filter(candidate -> rule.capGroupId().equals(candidate.capGroupId()))
                    .mapToLong(candidate -> priorByRule.getOrDefault(String.valueOf(candidate.id()), 0L)).sum();
                remaining = Math.min(remaining, Math.max(0, rule.sharedMonthlyLimit() - groupUsed));
            }
            if (remaining > 0) allCapped = false;
            long applied = result.benefitByRule().getOrDefault(String.valueOf(rule.id()), 0L);
            boolean noOtherCap = rule.eligibleSpendMonthlyLimit() == null
                && rule.dailyLimit() == null && rule.dailyCountLimit() == null
                && rule.monthlyCountLimit() == null;
            if (noOtherCap && remaining < raw && applied < raw) partlyCapped = true;
        }
        return new Flags(false, result.totalBenefit() == 0 ? allCapped : partlyCapped);
    }

    private static boolean performanceMet(ReportCard card, CalculationRule rule) {
        return (rule.previousMonthMinKrw() == null
            || card.previousMonthSpend() >= rule.previousMonthMinKrw())
            && (rule.previousMonthMaxExclusiveKrw() == null
                || card.previousMonthSpend() < rule.previousMonthMaxExclusiveKrw());
    }

    private static long rawBenefit(CalculationRule rule, long amount) {
        long raw = rule.fixedAmount() != null ? rule.fixedAmount()
            : BigDecimal.valueOf(amount).multiply(rule.ratePercent())
                .divide(BigDecimal.valueOf(100), 0, RoundingMode.FLOOR).longValueExact();
        return rule.perTransactionMaxKrw() == null ? raw : Math.min(raw, rule.perTransactionMaxKrw());
    }
}
