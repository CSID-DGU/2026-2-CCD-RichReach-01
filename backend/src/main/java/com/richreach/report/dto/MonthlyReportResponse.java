package com.richreach.report.dto;

import com.richreach.global.category.SpendingCategory;
import com.richreach.plan.dto.PlanCreateRequest;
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
public record MonthlyReportResponse(String month, boolean inProgress, LocalDateTime aggregatedAt,
                                    DataStatus dataStatus, boolean confirmedOnly, Summary summary,
                                    Comparison comparison, MissedBenefit missedBenefit,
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
    public record DataStatus(boolean partial, int totalCount, int calculatedCount, int unsupportedCardCount,
                             int unidentifiedCount, long unidentifiedAmount, Long unidentifiedEstimatedBenefit,
                             int noRuleCount, boolean collectionIncomplete,
                             LocalDate collectedFrom, String collectionState, LocalDate collectedThrough) {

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
    public record Summary(Long receivedBenefit, Long expectedBenefit, CardBenefit bestCard,
                          CategoryBenefit bestCategory, List<CardBenefit> cards, List<CategoryBenefit> categories,
                          List<BudgetAdjustment> nextMonthAdjustments,
                          PlanCreateRequest.Budget nextMonthProposedBudget) {

    }

    /**
     * 카드 한 장의 사용액과 혜택. {@code cardId}는 보유카드 ID다. 계산한 거래가 없으면 {@code benefit}은 {@code null}이다.
     * {@code estimatedBenefit}은 가맹점을 확인하지 못한 거래의 "전 가맹점 기본 적립" 추정이다. {@code benefit}에 포함되지 않으며,
     * 미확인 거래가 없거나 추정에 쓸 수 있는 규칙이 없으면 {@code null}이다.
     */
    public record CardBenefit(long cardId, long spendAmount, int transactionCount, Long benefit,
                              Long estimatedBenefit) {

    }

    /** 업종 하나의 사용액과 혜택. 계산한 거래가 없으면 {@code benefit}은 {@code null}이다. */
    public record CategoryBenefit(SpendingCategory category, long spendAmount, int transactionCount, Long benefit) {

    }

    /** 다음 달 예산 조정 한 가지. */
    public record BudgetAdjustment(SpendingCategory category, long amount) {

    }

    /** REPORT-03. PRE_JOIN compares O-A; POST_JOIN compares O-B when B exists. */
    public record Comparison(String mode, String basis, Long actualBenefit, Long habitBenefit,
                             Long reallocatedBenefit, Long additionalBenefit, Double improvementRate,
                             String optimizationStatus, boolean maximumProven, String cardBasis,
                             List<CategoryComparison> categories, List<CardTransition> cardTransitions,
                             String note) {
    }

    /** REPORT-02 always uses the same O-A result as REPORT-03's actual-card comparison. */
    public record MissedBenefit(Long amount, long offsettingLoss, List<ReasonAmount> reasons,
                                List<TransactionComparison> transactions,
                                Integer comparedTransactionCount, Integer betterTransactionCount) {
    }

    public record ReasonAmount(String reason, long amount) {
    }

    public record CategoryComparison(SpendingCategory category, long basisBenefit,
                                     long reallocatedBenefit, long difference,
                                     Long fromCardId, Long toCardId, int otherTransitionCount) {
    }

    public record CardTransition(long fromCardId, long toCardId, int transactionCount,
                                 long spendAmount, long benefitDifference) {
    }

    public record TransactionComparison(long transactionId, LocalDateTime approvedAt, String merchantName,
                                        SpendingCategory category, long spendAmount,
                                        long actualCardId, long reallocatedCardId,
                                        long actualBenefit, long reallocatedBenefit, long difference,
                                        Map<String, Long> actualBenefitByRule,
                                        Map<String, Long> reallocatedBenefitByRule) {
    }

}
