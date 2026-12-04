package com.richreach.codef.service;

import com.richreach.codef.client.CodefBillingClient;
import com.richreach.codef.client.CodefBillingClient.BillingResult;
import com.richreach.codef.entity.CardCompany;
import java.time.Clock;
import java.time.Duration;
import java.time.LocalDateTime;
import java.util.Set;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Component;

/**
 * 카드사 계정의 결제일을 청구내역에서 확인한다. 카드 동기화 작업({@link CardSyncWorker})이 승인내역 수집을 마친 뒤에 부른다.
 *
 * <p>호출할 때마다 카드사에 로그인하므로 자주 부르지 않는다. 결제일을 알면 {@link #REFRESH_KNOWN}, 모르면
 * {@link #RETRY_UNKNOWN}이 지난 뒤에만 다시 확인한다. 카드번호와 카드 비밀번호가 있어야 조회되는 카드사(현대)는 부르지 않는다.
 *
 * <p>이 클래스는 예외를 밖으로 던지지 않는다. 결제일을 확인하지 못해도 카드·거래 동기화 결과는 바뀌지 않는다.
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class PaymentDayCollector {

    static final Duration REFRESH_KNOWN = Duration.ofDays(30);
    static final Duration RETRY_UNKNOWN = Duration.ofDays(1);

    private final CodefBillingClient billing;
    private final Clock clock;

    /**
     * @param knownDay  저장되어 있는 결제일. 없으면 null
     * @param checkedAt 마지막으로 확인한 시각. 확인한 적이 없으면 null
     * @param deadline  이 시각이 지났으면 부르지 않는다
     * @return 조회를 시도했으면 알아낸 결제일들(실패하면 빈 집합), 시도하지 않았으면 null
     */
    public Set<Integer> collect(CardCompany company, String connectedId, String organization, Integer knownDay,
                                LocalDateTime checkedAt, LocalDateTime deadline) {
        LocalDateTime now = LocalDateTime.now(clock);
        if (company == CardCompany.HYUNDAI || !now.isBefore(deadline) || !isDue(knownDay, checkedAt, now)) {
            return null;
        }
        try {
            BillingResult result = billing.fetchPaymentDays(connectedId, organization);
            if (!result.success()) {
                log.warn("결제일 조회 실패: company={}, codefCode={}", company, result.code());
            }
            return result.days();
        } catch (RuntimeException e) {
            // 메시지에 외부 응답이 섞일 수 있어서 종류만 남긴다.
            log.warn("결제일 조회 중 오류: company={}, type={}", company, e.getClass().getSimpleName());
            return Set.of();
        }
    }

    private static boolean isDue(Integer knownDay, LocalDateTime checkedAt, LocalDateTime now) {
        return checkedAt == null || !checkedAt.plus(knownDay == null ? RETRY_UNKNOWN : REFRESH_KNOWN).isAfter(now);
    }

}
