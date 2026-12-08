package com.richreach.plan.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import java.util.List;

/**
 * 사용자에게 보여줄 월간 플랜. 금액은 모두 원 단위 정수다.
 *
 * @param planId            플랜 ID
 * @param month             플랜 대상 월({@code yyyy-MM})
 * @param expectedBenefit   이 플랜의 예상 혜택
 * @param baselineBenefit   지금처럼 쓸 때의 예상 혜택(HABIT 플랜의 예상 혜택). HABIT 플랜이 없으면 {@code null}이다.
 *                          (0으로 내리면 "추가 혜택 전부"로 잘못 보이기 때문이다.)
 * @param additionalBenefit {@code expectedBenefit - baselineBenefit}. 비교할 기준이 없으면 {@code null}이다.
 * @param cardTargets       카드별 목표 사용금액. 금액이 큰 카드부터이고, 카드 번호는 담지 않는다.
 * @param recalculationJobId 승인 거래를 반영해 남은 기간의 플랜을 다시 계산하는 중이면 그 작업 ID. 아니면 null이다.
 *                          화면은 {@code GET /api/plans/jobs/{jobId}}로 진행 상태를 보고, 끝나면 플랜을 다시 조회한다.
 * @param recommendationPreference 확정된 추천 방향(MONTHLY_PLAN 또는 IMMEDIATE_DISCOUNT)
 * @param confirmedBudget 예정지출을 얹기 전 사용자가 확정한 업종별 예산. 챗봇 수정안의 출발점이다.
 */
@Schema(description = "사용자에게 보여줄 월간 플랜. 금액은 모두 원 단위 정수다.")
public record PlanResponse(
    @Schema(description = "플랜 ID") long planId,
    @Schema(description = "플랜 대상 월(yyyy-MM)", example = "2026-12") String month,
    @Schema(description = "이 플랜의 예상 혜택(원). 리포트 summary.expectedBenefit과 같은 값") long expectedBenefit,
    @Schema(description = "지금처럼 쓸 때의 예상 혜택(HABIT 플랜의 예상 혜택, 원). HABIT 플랜이 없으면 null. "
        + "0으로 내리면 '추가 혜택 전부'로 잘못 보이기 때문이다.", nullable = true)
    Long baselineBenefit,
    @Schema(description = "expectedBenefit - baselineBenefit(원). 비교할 기준이 없으면 null", nullable = true) Long additionalBenefit,
    @Schema(description = "카드별 목표 사용금액. 금액이 큰 카드부터이고 카드 번호는 담지 않는다.") List<CardTarget> cardTargets,
    @Schema(description = "승인 거래를 반영해 남은 기간의 플랜을 다시 계산하는 중이면 그 작업 ID, 아니면 null. "
        + "화면은 GET /api/plans/jobs/{jobId}로 진행 상태를 보고 끝나면 플랜을 다시 조회한다.", nullable = true)
    String recalculationJobId,
    @Schema(description = "확정된 추천 방향", allowableValues = {"MONTHLY_PLAN", "IMMEDIATE_DISCOUNT"})
    String recommendationPreference,
    @Schema(description = "예정지출을 얹기 전 사용자가 확정한 업종별 예산. 챗봇 수정안의 출발점이다.")
    PlanCreateRequest.Budget confirmedBudget) {

    /**
     * 카드 한 장의 목표 사용금액.
     *
     * @param cardId       보유카드 ID({@code GET /api/cards}의 {@code cardId})
     * @param cardName     카드 이름. 카드가 삭제되어 찾을 수 없으면 {@code null}이다.
     * @param targetAmount 이 카드로 쓸 목표 금액(원). 업종별 배분의 합이다.
     */
    @Schema(description = "카드 한 장의 목표 사용금액")
    public record CardTarget(
        @Schema(description = "보유카드 ID(GET /api/cards의 cardId)") long cardId,
        @Schema(description = "카드 이름. 카드가 삭제되어 찾을 수 없으면 null", nullable = true) String cardName,
        @Schema(description = "이 카드로 쓸 목표 금액(원). 업종별 배분의 합") long targetAmount) {

    }

}
