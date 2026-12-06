package com.richreach.benefit.service;

import com.richreach.benefit.dto.BenefitPurchase;
import com.richreach.card.dto.CalculationRule;
import java.util.Locale;
import java.util.Map;

/** Matches only purchase facts supplied by the user or the approval record. Unknown facts never qualify. */
final class PurchaseRuleMatcher {
    private static final Map<String, String> BRAND_CODES = Map.of(
        "EMART", "이마트", "LOTTE_MART", "롯데마트", "HOMEPLUS", "홈플러스",
        "HANARO", "하나로마트");

    private PurchaseRuleMatcher() {
    }

    static boolean matches(CalculationRule rule, BenefitPurchase purchase) {
        // The current purchase input does not establish an overseas transaction or payment route.
        if (overseasOnly(rule) || hasText(rule.paymentMethods())) return false;
        if (!rule.merchantSpecific()) return true;
        if (!hasText(purchase.merchantName())) return false;
        String actual = normalize(purchase.merchantName());
        for (String raw : (nullToEmpty(rule.merchants()) + "|" + nullToEmpty(rule.targetsNormalized()))
            .split("[|·,/]")) {
            String token = raw.strip();
            if (token.isEmpty()) continue;
            String expected = normalize(BRAND_CODES.getOrDefault(token.toUpperCase(Locale.ROOT), token));
            if (actual.equals(expected)) return true;
        }
        return false;
    }

    private static boolean overseasOnly(CalculationRule rule) {
        String target = nullToEmpty(rule.targetRaw()).strip();
        return target.startsWith("해외") && !target.startsWith("해외·국내") && !target.startsWith("해외/국내");
    }

    private static String normalize(String value) {
        return value.toLowerCase(Locale.ROOT).replaceAll("[^\\p{L}\\p{N}]", "");
    }

    private static boolean hasText(String value) {
        return value != null && !value.isBlank();
    }

    private static String nullToEmpty(String value) {
        return value == null ? "" : value;
    }
}
