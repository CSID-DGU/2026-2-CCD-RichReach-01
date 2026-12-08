package com.richreach.report.dto;

import com.richreach.global.category.SpendingCategory;
import com.richreach.plan.dto.PlanCreateRequest;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;

/**
 * 월간 리포트. 금액은 원 단위 정수이고, 혜택은 카드 혜택 규칙으로 계산한 <b>추정값</b>이다. 카드사가 지급한 금액이 아니다.
 * {@code null}인 혜택은 "계산할 수 없음"이고 0원과 다르다.
 *
 * @param month         리포트 달({@code yyyy-MM})
 * @param inProgress    아직 끝나지 않은 달인지
 * @param aggregatedAt  집계한 시각
 * @param dataStatus    계산에 쓴 데이터의 범위
 * @param confirmedOnly 사람이 원문과 대조해 확인한 규칙만 썼는지
 * @param summary       월간 요약
 */
@Schema(description = "월간 리포트. 금액은 원 단위 정수이고, 혜택은 카드 혜택 규칙으로 계산한 추정값이다(카드사가 지급한 금액이 아님). "
    + "혜택이 null이면 '계산할 수 없음'이고 0원과 다르다.")
public record MonthlyReportResponse(
    @Schema(description = "리포트 달(yyyy-MM)", example = "2026-11") String month,
    @Schema(description = "아직 끝나지 않은 달인지") boolean inProgress,
    @Schema(description = "집계한 시각") LocalDateTime aggregatedAt,
    @Schema(description = "계산에 쓴 데이터의 범위와 계산하지 못한 거래 정보") DataStatus dataStatus,
    @Schema(description = "사람이 원문과 대조해 확인한 규칙만 썼는지") boolean confirmedOnly,
    @Schema(description = "월간 요약(REPORT-01)") Summary summary,
    @Schema(description = "재배분·과거 비교(REPORT-03). 비교 조건을 채우지 못하면 금액 필드가 null이다. 가맹점을 확인하지 못한 거래는 비교에서 빠진다.")
    Comparison comparison,
    @Schema(description = "놓친 혜택(REPORT-02). 비교 조건을 채우지 못하면 amount가 null이다.") MissedBenefit missedBenefit,
    @Schema(description = "카드 상품 원문 수집일 중 가장 오래된 날짜. 현재 약관 버전이나 지급 확정일이 아니다.")
    LocalDate sourceSnapshotDate) {

    /**
     * @param partial                 일부 내역만 계산했는지(진행 중인 달, 수집 기간 부족, 계산하지 못한 거래)
     * @param totalCount              그 달의 유효 거래 수(전액 취소 제외)
     * @param calculatedCount         혜택을 계산한 거래 수
     * @param unsupportedCardCount    카드 상품을 알 수 없어 뺀 거래 수
     * @param unidentifiedCount       업종을 확인하지 못해 계산하지 않은 거래 수. 비교(재배분·놓친 혜택)에서도 빠진다.
     * @param unidentifiedAmount      그 거래들의 순사용액 합계(원)
     * @param unidentifiedEstimatedBenefit 그 거래들이 받았을 "전 가맹점 기본 적립"의 추정 합계(원). 받은 혜택에는 더하지 않는다.
     *                                적립 제외 거래(세금 등)가 섞여 있을 수 있어 실제보다 클 수 있다. 추정할 카드가 없으면 {@code null}이다.
     * @param noRuleCount             업종은 확인했지만 카드에 계산할 수 있는 혜택 규칙이 없는 거래 수
     * @param collectionIncomplete    카드사에서 수집한 기간이 그 달 전체를 채우지 못했는지
     * @param collectedFrom           거래를 수집한 기간의 시작일. 알 수 없으면 {@code null}이다.
     * @param collectionState        COMPLETE, PARTIAL, FAILED, UNKNOWN
     * @param collectedThrough       모든 활성 카드사에서 수집 완료한 공통 종료일
     */
    @Schema(description = "계산에 쓴 데이터의 범위. '42건 중 39건을 계산했어요' 같은 안내는 totalCount와 calculatedCount로 만든다.")
    public record DataStatus(
        @Schema(description = "일부 내역만 계산했는지(진행 중인 달, 수집 기간 부족, 계산하지 못한 거래, 전월 실적을 알 수 없는 카드)")
        boolean partial,
        @Schema(description = "그 달의 유효 거래 수(전액 취소 제외). 계산에서 뺀 거래도 포함한다.") int totalCount,
        @Schema(description = "혜택을 계산한 거래 수") int calculatedCount,
        @Schema(description = "카드 상품을 알 수 없어(매칭 실패) 계산에서 뺀 거래 수") int unsupportedCardCount,
        @Schema(description = "가맹점을 확인하지 못해(업종을 알 수 없어) 혜택을 계산하지 않은 거래 수. 비교(재배분·놓친 혜택·업종별 비교)에서도 빠진다.")
        int unidentifiedCount,
        @Schema(description = "가맹점을 확인하지 못한 거래들의 순사용액 합계(원)") long unidentifiedAmount,
        @Schema(description = "가맹점을 확인하지 못한 거래들이 받았을 '전 가맹점 기본 적립'의 추정 합계(원). 받은 혜택(receivedBenefit)에는 더하지 않는다. "
            + "적립 제외 거래(세금, 공과금, 상품권 등)가 섞여 있을 수 있어 실제보다 클 수 있다. 추정할 수 있는 카드가 없으면 null. "
            + "추정에 쓸 수 있는 규칙이 있는 카드만 합한 값이라 unidentifiedAmount와 직접 비교할 수 없다. "
            + "수집이 덜 된 달(collectionIncomplete)은 수집된 거래 기준이라 방향을 알 수 없는 값이다.",
            nullable = true)
        Long unidentifiedEstimatedBenefit,
        @Schema(description = "업종은 확인했지만 카드에 계산할 수 있는 혜택 규칙이 없는 거래 수") int noRuleCount,
        @Schema(description = "카드사에서 수집한 기간이 그 달 전체를 채우지 못했는지") boolean collectionIncomplete,
        @Schema(description = "거래를 수집한 기간의 시작일. 알 수 없으면 null", nullable = true) LocalDate collectedFrom,
        @Schema(description = "그 달의 거래 수집 상태", allowableValues = {"COMPLETE", "PARTIAL", "FAILED", "UNKNOWN"})
        String collectionState,
        @Schema(description = "모든 활성 카드사에서 수집을 마친 공통 종료일. 알 수 없으면 null", nullable = true)
        LocalDate collectedThrough) {

    }

    /**
     * @param receivedBenefit      실제 사용한 카드 기준의 예상 혜택(A). 계산한 거래가 없으면 {@code null}이다.
     * @param expectedBenefit      그 달 플랜의 예상 혜택({@code GET /api/plans}의 {@code expectedBenefit}, 마지막 버전). 그 달에 플랜이
     *                             없으면 {@code null}이다. 같은 소비를 다시 배분한 혜택(O)은 {@code comparison.reallocatedBenefit}이다.
     * @param bestCard             혜택이 가장 큰 카드. 혜택이 없으면 {@code null}이다.
     * @param bestCategory         혜택이 가장 큰 업종. 혜택이 없으면 {@code null}이다.
     * @param cards                거래가 있는 카드별 혜택. 혜택이 큰 순서이고, 같으면 사용액이 큰 카드, 그다음 카드 ID 순이다.
     * @param categories           거래가 있는 업종별 혜택. 순서 규칙은 카드와 같다.
     * @param nextMonthAdjustments 다음 달 예산 조정 제안. 조건이 맞지 않으면 빈 목록이다.
     * @param nextMonthProposedBudget 새 달 플랜 화면에 선택적으로 적용할 전체 업종 제안 예산. 없으면 {@code null}이다.
     */
    // 다른 응답에도 Summary가 있어서 스펙 이름을 분리한다. (같은 이름이면 스펙에서 서로 덮어쓴다)
    @Schema(name = "ReportSummary", description = "월간 요약(REPORT-01)")
    public record Summary(
        @Schema(description = "실제 사용한 카드 기준의 예상 혜택(A). 계산한 거래가 하나도 없으면 null('계산할 수 없어요'), 0은 확인된 0원. "
            + "가맹점을 확인하지 못한 거래의 추정은 더하지 않는다.", nullable = true)
        Long receivedBenefit,
        @Schema(description = "그 달 월간 플랜의 예상 혜택(GET /api/plans의 expectedBenefit, 마지막 버전). 그 달에 플랜이 없으면 null이고 "
            + "이때 달성률 도넛과 보조 금액을 숨긴다. 같은 소비를 다시 배분한 혜택은 comparison.reallocatedBenefit이다.", nullable = true)
        Long expectedBenefit,
        @Schema(description = "혜택이 가장 큰 카드. 혜택이 없으면 null", nullable = true) CardBenefit bestCard,
        @Schema(description = "혜택이 가장 큰 업종. 혜택이 없으면 null", nullable = true) CategoryBenefit bestCategory,
        @Schema(description = "거래가 있는 카드별 혜택. 혜택이 큰 순서이고 같으면 사용액이 큰 카드, 그다음 카드 ID 순") List<CardBenefit> cards,
        @Schema(description = "거래가 있는 업종별 혜택. 순서 규칙은 카드와 같다") List<CategoryBenefit> categories,
        @Schema(description = "다음 달 예산 조정 제안(1천 원 단위, 업종 전체). 조건이 맞지 않으면 빈 목록") List<BudgetAdjustment> nextMonthAdjustments,
        @Schema(description = "새 달 플랜 화면에 선택적으로 적용할 전체 업종 제안 예산. 없으면 null", nullable = true)
        PlanCreateRequest.Budget nextMonthProposedBudget) {

    }

    /**
     * 카드 한 장의 사용액과 혜택. {@code cardId}는 보유카드 ID다. 계산한 거래가 없으면 {@code benefit}은 {@code null}이다.
     * {@code estimatedBenefit}은 가맹점을 확인하지 못한 거래의 "전 가맹점 기본 적립" 추정이다. {@code benefit}에 포함되지 않으며,
     * 미확인 거래가 없거나 추정에 쓸 수 있는 규칙이 없으면 {@code null}이다.
     */
    @Schema(description = "카드 한 장의 사용액과 혜택")
    public record CardBenefit(
        @Schema(description = "보유카드 ID(GET /api/cards)") long cardId,
        @Schema(description = "그 카드의 그 달 순사용액(원). 가맹점을 확인하지 못한 거래도 포함한다.") long spendAmount,
        @Schema(description = "그 카드의 그 달 유효 거래 수") int transactionCount,
        @Schema(description = "확인된 거래로 계산한 혜택(원). 계산한 거래가 하나도 없으면 null('계산 불가'), 규칙은 있는데 받지 못한 건 0. "
            + "estimatedBenefit은 포함하지 않는다.", nullable = true)
        Long benefit,
        @Schema(description = "가맹점을 확인하지 못한 거래의 '전 가맹점 기본 적립' 추정(원). benefit에 포함되지 않는다. 미확인 거래가 없거나 "
            + "추정에 쓸 수 있는 규칙이 없으면 null. benefit이 null이고 이 값이 있으면 '계산 불가' 대신 '약 N원(추정)'으로 보여 줄 수 있다. "
            + "적립 제외 거래가 섞여 있을 수 있어 실제보다 클 수 있다.", nullable = true)
        Long estimatedBenefit) {

    }

    /** 업종 하나의 사용액과 혜택. 계산한 거래가 없으면 {@code benefit}은 {@code null}이다. */
    @Schema(description = "업종 하나의 사용액과 혜택")
    public record CategoryBenefit(
        @Schema(description = "화면용 업종") SpendingCategory category,
        @Schema(description = "그 업종의 그 달 순사용액(원)") long spendAmount,
        @Schema(description = "그 업종의 유효 거래 수") int transactionCount,
        @Schema(description = "그 업종에서 계산한 혜택(원). 계산한 거래가 하나도 없으면 null", nullable = true) Long benefit) {

    }

    /** 다음 달 예산 조정 한 가지. */
    @Schema(description = "다음 달 예산 조정 한 가지")
    public record BudgetAdjustment(
        @Schema(description = "화면용 업종") SpendingCategory category,
        @Schema(description = "조정 금액(원). 늘리면 양수, 줄이면 음수") long amount) {

    }

    /** REPORT-03. PRE_JOIN compares O-A; POST_JOIN compares O-B when B exists. */
    // 카드 추천 응답에도 Comparison이 있어서 스펙 이름을 분리한다.
    @Schema(name = "ReportComparison",
        description = "재배분·과거 비교(REPORT-03). PRE_JOIN은 O-A, POST_JOIN은 B가 있으면 O-B를 비교한다.")
    public record Comparison(
        @Schema(description = "가입 전 달이면 PRE_JOIN, 가입 후 달이면 POST_JOIN", allowableValues = {"PRE_JOIN", "POST_JOIN"})
        String mode,
        @Schema(description = "비교의 기준. 실제 사용(ACTUAL) 또는 가입 전 습관(HABIT)", allowableValues = {"ACTUAL", "HABIT"})
        String basis,
        @Schema(description = "실제 사용 카드 기준 혜택(A). 비교할 수 없으면 null", nullable = true) Long actualBenefit,
        @Schema(description = "가입 전 사용 습관 기준 혜택(B). 계산할 수 없으면 null", nullable = true) Long habitBenefit,
        @Schema(description = "같은 소비를 다시 배분했을 때의 혜택(O). 비교할 수 없으면 null", nullable = true) Long reallocatedBenefit,
        @Schema(description = "기준 대비 추가로 받을 수 있었던 혜택. 비교할 수 없으면 null", nullable = true) Long additionalBenefit,
        @Schema(description = "개선율(%). 가입 후(POST_JOIN)이고 가입 전 습관(B)이 있을 때만 서버가 계산하고, 그 밖에는 null이다. "
            + "가입 전(PRE_JOIN)은 앱이 (O - A) / A로 계산한다.", nullable = true) Double improvementRate,
        @Schema(description = "재배분 계산 상태. OPTIMAL이면 최대 혜택이 증명된 것이고 FEASIBLE은 실행 가능한 해이다.") String optimizationStatus,
        @Schema(description = "최대 혜택이 증명됐는지. optimizationStatus가 OPTIMAL일 때만 true") boolean maximumProven,
        @Schema(description = "비교에 쓴 카드의 기준. 현재 연결된 카드 기준(CURRENT_CONNECTED_CARDS)") String cardBasis,
        @Schema(description = "업종별 비교. 가맹점을 확인하지 못한 거래(기타)는 빠진다.") List<CategoryComparison> categories,
        @Schema(description = "카드 간 이동 요약") List<CardTransition> cardTransitions,
        @Schema(description = "비교에 대한 안내 문구. 앱은 비교 금액을 숨길 때만 보여 준다.", nullable = true) String note) {
    }

    /** REPORT-02 always uses the same O-A result as REPORT-03's actual-card comparison. */
    @Schema(description = "놓친 혜택(REPORT-02). REPORT-03의 실제 카드 기준 비교(O-A)와 같은 결과를 쓴다.")
    public record MissedBenefit(
        @Schema(description = "놓친 혜택 합계(O-A, 원). 비교할 수 없으면 null", nullable = true) Long amount,
        @Schema(description = "재배분하면 오히려 혜택이 줄어드는 거래들의 감소분 합계(원). 놓친 혜택에서 이미 상쇄된 몫") long offsettingLoss,
        @Schema(description = "놓친 원인별 금액") List<ReasonAmount> reasons,
        @Schema(description = "비교한 거래 목록. 가맹점을 확인하지 못한 거래는 빠진다.") List<TransactionComparison> transactions,
        @Schema(description = "비교한 거래 수. 비교할 수 없으면 null", nullable = true) Integer comparedTransactionCount,
        @Schema(description = "재배분하면 혜택이 더 커지는 거래 수. 비교할 수 없으면 null", nullable = true) Integer betterTransactionCount) {
    }

    @Schema(description = "놓친 원인과 그 금액")
    public record ReasonAmount(
        @Schema(description = "원인 코드", allowableValues = {"PERFORMANCE_SHORT", "LIMIT_REACHED", "OTHER_CARD", "UNKNOWN"})
        String reason,
        @Schema(description = "그 원인으로 놓친 금액(원)") long amount) {
    }

    @Schema(description = "업종별 비교")
    public record CategoryComparison(
        @Schema(description = "화면용 업종") SpendingCategory category,
        @Schema(description = "기준 방식의 혜택(원)") long basisBenefit,
        @Schema(description = "재배분했을 때의 혜택(원)") long reallocatedBenefit,
        @Schema(description = "재배분 혜택 - 기준 혜택(원)") long difference,
        @Schema(description = "가장 많이 옮겨진 거래의 원래 카드 ID. 옮겨진 거래가 없으면 null", nullable = true) Long fromCardId,
        @Schema(description = "가장 많이 옮겨진 거래의 새 카드 ID. 옮겨진 거래가 없으면 null", nullable = true) Long toCardId,
        @Schema(description = "가장 많이 옮겨진 경로 외에 다른 이동 경로의 수") int otherTransitionCount) {
    }

    @Schema(description = "카드 간 이동 요약")
    public record CardTransition(
        @Schema(description = "원래 카드 ID") long fromCardId,
        @Schema(description = "옮겨 가는 카드 ID") long toCardId,
        @Schema(description = "옮겨지는 거래 수") int transactionCount,
        @Schema(description = "옮겨지는 거래의 사용액 합계(원)") long spendAmount,
        @Schema(description = "혜택 변화 합계(원)") long benefitDifference) {
    }

    @Schema(description = "거래 한 건의 실제 카드와 재배분 카드 비교")
    public record TransactionComparison(
        @Schema(description = "거래 ID") long transactionId,
        @Schema(description = "승인일시(KST)") LocalDateTime approvedAt,
        @Schema(description = "가맹점명", nullable = true) String merchantName,
        @Schema(description = "화면용 업종") SpendingCategory category,
        @Schema(description = "순사용액(원)") long spendAmount,
        @Schema(description = "실제로 결제한 보유카드 ID") long actualCardId,
        @Schema(description = "재배분했을 때의 보유카드 ID") long reallocatedCardId,
        @Schema(description = "실제 카드로 받는 혜택(원)") long actualBenefit,
        @Schema(description = "재배분 카드로 받는 혜택(원)") long reallocatedBenefit,
        @Schema(description = "재배분 혜택 - 실제 혜택(원)") long difference,
        @Schema(description = "실제 카드에서 적용한 혜택 규칙 ID별 금액") Map<String, Long> actualBenefitByRule,
        @Schema(description = "재배분 카드에서 적용한 혜택 규칙 ID별 금액") Map<String, Long> reallocatedBenefitByRule) {
    }

}
