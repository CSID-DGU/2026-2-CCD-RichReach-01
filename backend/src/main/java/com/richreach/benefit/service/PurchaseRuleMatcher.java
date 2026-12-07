package com.richreach.benefit.service;

import com.richreach.benefit.dto.BenefitPurchase;
import com.richreach.card.dto.CalculationRule;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Pattern;

/** Matches only purchase facts supplied by the user or the approval record. Unknown facts never qualify. */
public final class PurchaseRuleMatcher {
    private static final Map<String, String> BRAND_CODES = Map.of(
        "EMART", "이마트", "LOTTE_MART", "롯데마트", "HOMEPLUS", "홈플러스",
        "HANARO", "하나로마트");

    // (주), ㈜, 주식회사, (유), 유한회사 같은 법인 표기
    private static final Pattern CORPORATE_MARK = Pattern.compile("[(（]\\s*[주유]\\s*[)）]|㈜|주식회사|유한회사");

    private PurchaseRuleMatcher() {
    }

    /**
     * 대형마트 브랜드의 지점(예: 이마트일산점)으로 확인되면 true. 카드 승인 내역에는 매장·온라인 구분이 없어서
     * 지점명이 붙은 경우만 매장 결제로 추정한다. 브랜드명만 있는 경우(온라인일 수 있음)와 온라인·상품권 등은 false.
     */
    public static boolean isLargeMartBranch(String merchantName) {
        if (!hasText(merchantName)) return false;
        String actual = normalize(merchantName);
        for (String brand : BRAND_CODES.values()) {
            if (branchOf(actual, normalize(brand))) return true;
        }
        return false;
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
        // 이마트24 같은 편의점 상호는 브랜드 뒤에 숫자가 바로 붙는다. 대형마트 지점이 아니다.
        return suffix.length() >= 2 && suffix.endsWith("점") && !Character.isDigit(suffix.charAt(0))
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
        // 법인 표기는 기호를 지우기 전에 뗀다. 지운 뒤에 "주"만 떼면 "주유소" 같은 이름이 깨진다.
        return CORPORATE_MARK.matcher(value).replaceAll("").toLowerCase(Locale.ROOT)
            .replaceAll("[^\\p{L}\\p{N}]", "");
    }

    private static boolean hasText(String value) {
        return value != null && !value.isBlank();
    }

    private static String nullToEmpty(String value) {
        return value == null ? "" : value;
    }
}
