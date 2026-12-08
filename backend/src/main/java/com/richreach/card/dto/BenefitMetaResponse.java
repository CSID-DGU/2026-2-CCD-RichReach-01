package com.richreach.card.dto;

import java.time.LocalDate;

/**
 * 혜택 데이터의 기준 정보.
 *
 * @param sourceSnapshotDate 카드 상품 혜택 원문을 수집한 날짜 중 가장 오래된 날짜. 실제보다 최신으로 보이지 않게 하려는 것이다.
 *                           검토 수정값을 반영한 날과는 다르다. 카드 상품이 없으면 {@code null}이다.
 */
public record BenefitMetaResponse(LocalDate sourceSnapshotDate) {

}
