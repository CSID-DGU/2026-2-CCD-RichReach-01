package com.richreach.codef.client;

import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.time.format.DateTimeParseException;
import java.time.format.ResolverStyle;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.TreeSet;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;
import tools.jackson.databind.JsonNode;

/**
 * CODEF 청구내역 API 호출. 결제일을 알아내려고 <b>결제예정일({@code resPaymentDueDate}, yyyyMMdd)의 '일'만</b> 읽는다.
 * 청구 금액, 결제계좌, 이용 가맹점 같은 나머지 항목은 읽지도 저장하지도 로그에 남기지도 않는다.
 *
 * <p>시작일자({@code startDate})를 보내지 않으면 최근 명세서를 조회한다. 카드번호나 카드 비밀번호는 보내지 않는다.
 * 필드 이름은 CODEF 청구내역 API 명세를 따른 것이고, 카드사별 실제 응답은 아직 확인하지 않았다.
 */
@Component
@RequiredArgsConstructor
public class CodefBillingClient {

    static final String BILLING_LIST_PATH = "/v1/kr/card/p/account/billing-list";
    static final String FIELD_PAYMENT_DUE_DATE = "resPaymentDueDate";

    private static final String SUCCESS_CODE = "CF-00000";
    private static final DateTimeFormatter DATE =
        DateTimeFormatter.ofPattern("uuuuMMdd").withResolverStyle(ResolverStyle.STRICT);

    private final CodefApiClient apiClient;

    /**
     * @param connectedId  CODEF 연동 ID (로그에 남기지 않는다)
     * @param organization CODEF 기관 코드
     */
    public BillingResult fetchPaymentDays(String connectedId, String organization) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("connectedId", connectedId);
        body.put("organization", organization);
        body.put("memberStoreInfoYN", "0");
        return parse(apiClient.post(BILLING_LIST_PATH, body));
    }

    /** 명세서가 한 건이면 data가 객체로, 여러 건이면 배열로 온다. */
    static BillingResult parse(JsonNode response) {
        String resultCode = response.path("result").path("code").asString("");
        if (!SUCCESS_CODE.equals(resultCode)) {
            return new BillingResult(false, resultCode, Set.of());
        }
        Set<Integer> days = new TreeSet<>();
        JsonNode data = response.path("data");
        if (data.isArray()) {
            data.forEach(bill -> dayOf(bill).ifPresent(days::add));
        } else {
            dayOf(data).ifPresent(days::add);
        }
        return new BillingResult(true, resultCode, days);
    }

    /** 날짜 형식이 아니거나 비어 있으면 값이 없는 것으로 본다. 임의의 날짜를 만들지 않는다. */
    private static Optional<Integer> dayOf(JsonNode bill) {
        String value = bill.path(FIELD_PAYMENT_DUE_DATE).asString("").strip();
        if (value.length() != 8) {
            return Optional.empty();
        }
        try {
            return Optional.of(LocalDate.parse(value, DATE).getDayOfMonth());
        } catch (DateTimeParseException e) {
            return Optional.empty();
        }
    }

    /**
     * @param code CODEF 결과 코드(CF-xxxxx). 성공이면 CF-00000
     * @param days 명세서들의 서로 다른 결제일(일). 실패했거나 값이 없으면 비어 있다.
     */
    public record BillingResult(boolean success, String code, Set<Integer> days) {

    }

}
