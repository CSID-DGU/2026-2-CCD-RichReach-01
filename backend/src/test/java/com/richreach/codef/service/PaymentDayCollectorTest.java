package com.richreach.codef.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import com.richreach.codef.client.CodefBillingClient;
import com.richreach.codef.client.CodefBillingClient.BillingResult;
import com.richreach.codef.entity.CardCompany;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.util.Set;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

class PaymentDayCollectorTest {

    private static final Clock CLOCK = Clock.fixed(Instant.parse("2026-12-05T03:00:00Z"), ZoneId.of("Asia/Seoul"));
    private static final LocalDateTime NOW = LocalDateTime.now(CLOCK);
    private static final LocalDateTime DEADLINE = NOW.plusMinutes(1);

    private final CodefBillingClient billing = mock(CodefBillingClient.class);
    private final PaymentDayCollector collector = new PaymentDayCollector(billing, CLOCK);

    private Set<Integer> collect(Integer knownDay, LocalDateTime checkedAt) {
        return collector.collect(CardCompany.KB, "test-connected-id", "0301", knownDay, checkedAt, DEADLINE);
    }

    private void stubDay(int day) {
        when(billing.fetchPaymentDays(anyString(), anyString()))
            .thenReturn(new BillingResult(true, "CF-00000", Set.of(day)));
    }

    @Test
    @DisplayName("확인한 적이 없으면 조회한다")
    void firstCheck() {
        stubDay(14);

        assertThat(collect(null, null)).containsExactly(14);
    }

    @Test
    @DisplayName("결제일을 알면 30일, 모르면 1일이 지나야 다시 조회한다")
    void throttles() {
        stubDay(14);

        assertThat(collect(14, NOW.minusDays(29))).isNull();
        assertThat(collect(null, NOW.minusHours(23))).isNull();
        verifyNoInteractions(billing);
        assertThat(collect(14, NOW.minusDays(30))).containsExactly(14);
        assertThat(collect(null, NOW.minusDays(1))).containsExactly(14);
    }

    @Test
    @DisplayName("현대카드이거나 제한 시각이 지났으면 부르지 않는다")
    void skips() {
        assertThat(collector.collect(CardCompany.HYUNDAI, "id", "0302", null, null, DEADLINE)).isNull();
        assertThat(collector.collect(CardCompany.KB, "id", "0301", null, null, NOW)).isNull();
        verifyNoInteractions(billing);
    }

    @Test
    @DisplayName("실패 응답이나 예외는 밖으로 던지지 않고 빈 결과로 돌려준다")
    void failuresAreContained() {
        when(billing.fetchPaymentDays(anyString(), anyString()))
            .thenReturn(new BillingResult(false, "CF-12108", Set.of()))
            .thenThrow(new IllegalStateException("boom"));

        assertThat(collect(null, null)).isEmpty();
        assertThat(collect(null, null)).isEmpty();
    }

}
