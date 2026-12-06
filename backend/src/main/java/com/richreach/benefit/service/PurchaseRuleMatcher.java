package com.richreach.benefit.service;

import com.richreach.benefit.dto.BenefitPurchase;
import com.richreach.card.dto.CalculationRule;
import java.util.Locale;
import java.util.Map;

/** Matches only purchase facts supplied by the user or the approval record. Unknown facts never qualify. */
public final class PurchaseRuleMatcher {
    private static final Map<String, String> BRAND_CODES = Map.of(
        "EMART", "이마트", "LOTTE_MART", "롯데마트", "HOMEPLUS", "홈플러스",
        "HANARO", "하나로마트");

    private PurchaseRuleMatcher() {
    }

    public static boolean matches(CalculationRule rule, BenefitPurchase purchase) {
        // The current purchase input does not establish an overseas transaction or payment route.
        if (overseasOnly(rule) || unsupportedRoute(rule.paymentMethods(), purchase)) return false;
        // 앱의 편의점·마트 공통 업종 코드만으로 편의점 전용 할인을 대형마트에 더하지 않는다.
        if (hasText(purchase.merchantName()) && nullToEmpty(rule.targetRaw()).contains("편의점")
            && !nullToEmpty(rule.targetRaw()).contains("마트")) {
            String merchant = normalize(purchase.merchantName());
            if (isLargeMart(purchase.merchantName()) || merchant.contains("에브리데이")
                || merchant.contains("익스프레스")) return false;
        }
        if (!rule.merchantSpecific()) return true;
        if (!hasText(purchase.merchantName())) return false;
        String actual = normalize(purchase.merchantName());
        for (String raw : (nullToEmpty(rule.merchants()) + "|" + nullToEmpty(rule.targetsNormalized()))
            .split("[|·,/]")) {
            String token = raw.strip();
            if (token.isEmpty()) continue;
            String expected = normalize(BRAND_CODES.getOrDefault(token.toUpperCase(Locale.ROOT), token));
            if (actual.equals(expected) || branchOf(actual, expected)) return true;
        }
        return false;
    }

    private static boolean branchOf(String actual, String expected) {
        if (!BRAND_CODES.containsValue(expected) || !actual.startsWith(expected)) return false;
        String suffix = actual.substring(expected.length());
        // A branch label is evidence of the brand; a format such as 이마트에브리데이 is not.
        return suffix.length() >= 2 && suffix.endsWith("점")
            && !suffix.contains("에브리데이") && !suffix.contains("익스프레스")
            && !suffix.contains("온라인") && !suffix.contains("상품권")
            && !suffix.contains("임대매장");
    }

    private static boolean isLargeMart(String merchant) {
        String actual = normalize(merchant);
        for (String brand : BRAND_CODES.values()) {
            String expected = normalize(brand);
            if (actual.equals(expected) || branchOf(actual, expected)) return true;
        }
        return false;
    }

    private static boolean unsupportedRoute(String paymentMethods, BenefitPurchase purchase) {
        if (!hasText(paymentMethods)) return false;
        String normalized = paymentMethods.strip().toUpperCase(Locale.ROOT);
        if (normalized.equals("IN_STORE_DIRECT")) return !purchase.inStoreDirect();
        return !normalized.equals("DIRECT_CARD") && !normalized.equals("CARD");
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
