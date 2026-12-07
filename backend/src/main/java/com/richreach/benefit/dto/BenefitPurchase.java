package com.richreach.benefit.dto;

import com.richreach.benefit.service.PurchaseRuleMatcher;
import com.richreach.global.category.SpendingCategory;
import java.time.LocalDateTime;

/** One approved or prospective direct-card purchase. An unidentified merchant is never reward eligible. */
public record BenefitPurchase(long id, LocalDateTime approvedAt, SpendingCategory category, long amount,
                              boolean merchantIdentified, boolean forecast, String merchantName,
                              boolean inStoreDirect) {

    /**
     * 카드 승인 내역에는 매장·온라인 구분이 없다. 그래서 대형마트 지점명(예: 이마트일산점)으로 확인될 때만
     * 매장 직접 결제로 추정하고, 그 외에는 확인되지 않은 것(false)으로 둔다. 사용자가 직접 입력하는 경로는
     * 8개 인자 생성자로 값을 그대로 넘긴다.
     */
    public BenefitPurchase(long id, LocalDateTime approvedAt, SpendingCategory category, long amount,
                           boolean merchantIdentified, boolean forecast, String merchantName) {
        this(id, approvedAt, category, amount, merchantIdentified, forecast, merchantName,
            PurchaseRuleMatcher.isLargeMartBranch(merchantName));
    }

    public BenefitPurchase(long id, LocalDateTime approvedAt, SpendingCategory category, long amount,
                           boolean merchantIdentified, boolean forecast) {
        this(id, approvedAt, category, amount, merchantIdentified, forecast, null);
    }

    public BenefitPurchase(long id, LocalDateTime approvedAt, SpendingCategory category, long amount,
                           boolean merchantIdentified) {
        this(id, approvedAt, category, amount, merchantIdentified, false, null);
    }

    public BenefitPurchase {
        if (approvedAt == null || category == null || amount < 0) {
            throw new IllegalArgumentException("거래 일시, 업종, 0원 이상의 금액이 필요합니다.");
        }
    }
}
