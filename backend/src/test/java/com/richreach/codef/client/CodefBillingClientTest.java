package com.richreach.codef.client;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.richreach.codef.client.CodefBillingClient.BillingResult;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import tools.jackson.databind.json.JsonMapper;

class CodefBillingClientTest {

    private static final JsonMapper JSON = JsonMapper.builder().build();

    private static BillingResult parse(String json) throws Exception {
        return CodefBillingClient.parse(JSON.readTree(json));
    }

    @Test
    @DisplayName("청구내역 조회는 connectedId와 기관 코드만 담고 카드번호·비밀번호·시작일자는 보내지 않는다")
    @SuppressWarnings("unchecked")
    void sendsOnlyWhatIsNeeded() throws Exception {
        CodefApiClient apiClient = mock(CodefApiClient.class);
        when(apiClient.post(any(), any())).thenReturn(JSON.readTree("{\"result\":{\"code\":\"CF-00000\"},\"data\":{}}"));

        new CodefBillingClient(apiClient).fetchPaymentDays("test-connected-id", "0301");

        ArgumentCaptor<Object> body = ArgumentCaptor.forClass(Object.class);
        verify(apiClient).post(eq("/v1/kr/card/p/account/billing-list"), body.capture());
        assertThat((Map<String, Object>) body.getValue()).containsOnlyKeys("connectedId", "organization",
            "memberStoreInfoYN").containsEntry("memberStoreInfoYN", "0");
    }

    @Test
    @DisplayName("명세서가 한 건(객체)이면 결제예정일의 일을 읽는다")
    void readsSingleBill() throws Exception {
        BillingResult result = parse("{\"result\":{\"code\":\"CF-00000\"},\"data\":{\"resPaymentDueDate\":\"20190626\"}}");

        assertThat(result.success()).isTrue();
        assertThat(result.days()).containsExactly(26);
    }

    @Test
    @DisplayName("명세서가 여러 건(배열)이면 서로 다른 결제일만 모은다")
    void readsMultipleBills() throws Exception {
        assertThat(parse("{\"result\":{\"code\":\"CF-00000\"},\"data\":["
            + "{\"resPaymentDueDate\":\"20261114\"},{\"resPaymentDueDate\":\"20261114\"}]}").days()).containsExactly(14);
        assertThat(parse("{\"result\":{\"code\":\"CF-00000\"},\"data\":["
            + "{\"resPaymentDueDate\":\"20261114\"},{\"resPaymentDueDate\":\"20261125\"}]}").days())
            .containsExactly(14, 25);
    }

    @Test
    @DisplayName("값이 없거나 날짜가 아니면 결제일을 만들지 않는다")
    void ignoresInvalidDates() throws Exception {
        for (String value : new String[] {"", "2026114", "20261340", "20260231", "abcdefgh"}) {
            assertThat(parse("{\"result\":{\"code\":\"CF-00000\"},\"data\":{\"resPaymentDueDate\":\"" + value + "\"}}")
                .days()).as(value).isEmpty();
        }
        assertThat(parse("{\"result\":{\"code\":\"CF-00000\"},\"data\":[]}").days()).isEmpty();
    }

    @Test
    @DisplayName("실패 응답은 결과 코드만 담고 결제일이 없다")
    void failure() throws Exception {
        BillingResult result = parse("{\"result\":{\"code\":\"CF-12108\"},\"data\":{\"resPaymentDueDate\":\"20261114\"}}");

        assertThat(result.success()).isFalse();
        assertThat(result.code()).isEqualTo("CF-12108");
        assertThat(result.days()).isEmpty();
    }

}
