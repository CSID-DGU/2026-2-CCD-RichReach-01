package com.richreach.report.dto;

/**
 * 리포트 계산에 쓰는 보유카드. 카드 상품과 매칭된 카드만 담는다.
 *
 * @param cardId             보유카드 ID
 * @param cardProductId      카드 상품 ID. 혜택 규칙을 읽는다.
 * @param previousMonthSpend 리포트 달의 직전 달에 이 카드로 쓴 금액(원). 전월실적 추정값이다.
 * @param candidate          다시 배분할 때 쓸 수 있는 카드인지(분석 대상). false면 고정 거래의 실제 카드로만 쓴다.
 * @param previousMonthSpendKnown 전월의 카드사 거래 수집 범위가 월 전체를 포함하는지
 */
public record ReportCard(long cardId, long cardProductId, long previousMonthSpend, boolean candidate,
                         boolean previousMonthSpendKnown) {

    public ReportCard(long cardId, long cardProductId, long previousMonthSpend, boolean candidate) {
        this(cardId, cardProductId, previousMonthSpend, candidate, true);
    }

}
