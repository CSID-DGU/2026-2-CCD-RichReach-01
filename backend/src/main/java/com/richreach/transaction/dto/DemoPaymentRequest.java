package com.richreach.transaction.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.Size;
import java.time.LocalDateTime;

/**
 * 시연용 결제 요청.
 *
 * @param cardId       보유카드 ID({@code GET /api/cards}의 {@code cardId})
 * @param merchantName 가맹점명
 * @param amount       결제 금액(원)
 * @param category     화면용 업종 코드. 없으면 가맹점명으로 분류한다.
 * @param approvedAt   승인일시. 없으면 지금이다.
 */
public record DemoPaymentRequest(
    @NotNull Long cardId,
    @NotBlank @Size(max = 200) String merchantName,
    @NotNull @Positive @Max(100_000_000) Long amount,
    String category,
    LocalDateTime approvedAt) {

}
