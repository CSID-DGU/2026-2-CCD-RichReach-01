package com.richreach.report.dto;

import java.util.Map;

/**
 * 거래 한 건의 배정과 혜택.
 *
 * @param transactionId      거래 ID
 * @param cardId             이 방식에서 결제한 것으로 본 보유카드 ID
 * @param benefit            이 거래의 예상 혜택(원). 0은 확인된 0원이다.
 * @param benefitByRule      적용한 혜택 규칙 ID별 금액
 * @param performanceBlocked 전월실적이 모자라 받지 못한 혜택 규칙이 있는지. 놓친 원인을 정할 때 쓴다.
 * @param limitReached       월 한도나 공유 한도 때문에 혜택이 줄었는지. 놓친 원인을 정할 때 쓴다.
 */
public record TransactionAssignment(long transactionId, long cardId, long benefit, Map<String, Long> benefitByRule,
                                    boolean performanceBlocked, boolean limitReached) {

    public TransactionAssignment {
        if (benefit < 0) {
            throw new IllegalArgumentException("혜택은 0 이상이어야 합니다.");
        }
        benefitByRule = Map.copyOf(benefitByRule);
    }

}
