package com.richreach.report.dto;

import com.richreach.benefit.dto.BenefitPurchase;
import com.richreach.global.category.SpendingCategory;
import java.time.LocalDateTime;

/**
 * 리포트 계산에 쓰는 거래 한 건. 실제 사용(A), 재배분(O), 기존 방식(B) 계산이 모두 같은 거래를 쓴다.
 *
 * @param transactionId      거래 ID
 * @param approvedAt         승인일시(KST)
 * @param category           업종. 사용자가 고친 값이 먼저다.
 * @param netAmount          취소·환불을 뺀 결제 금액(원). 항상 양수다.
 * @param actualCardId       실제로 결제한 보유카드 ID
 * @param merchantIdentified 업종을 확인한 거래인지. false면 혜택을 계산하지 않는다.
 * @param fixed              true면 실제 카드에 고정한다(분석에서 뺀 카드의 거래). 다른 카드로 옮기지 않는다.
 */
public record ReportTransaction(long transactionId, LocalDateTime approvedAt, SpendingCategory category,
                                long netAmount, long actualCardId, boolean merchantIdentified, boolean fixed,
                                String merchantName) {

    public ReportTransaction(long transactionId, LocalDateTime approvedAt, SpendingCategory category,
                             long netAmount, long actualCardId, boolean merchantIdentified, boolean fixed) {
        this(transactionId, approvedAt, category, netAmount, actualCardId,
            merchantIdentified, fixed, null);
    }

    public ReportTransaction {
        if (approvedAt == null || category == null || netAmount <= 0) {
            throw new IllegalArgumentException("거래 일시, 업종, 양수 금액이 필요합니다.");
        }
    }

    /** 혜택 계산기에 넘기는 결제. */
    public BenefitPurchase toPurchase() {
        return new BenefitPurchase(transactionId, approvedAt, category, netAmount,
            merchantIdentified, false, merchantName);
    }

}
