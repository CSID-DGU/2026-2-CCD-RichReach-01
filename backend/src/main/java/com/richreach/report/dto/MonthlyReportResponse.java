package com.richreach.report.dto;

import com.richreach.global.category.SpendingCategory;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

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
                                    DataStatus dataStatus, boolean confirmedOnly, Summary summary) {

    /**
     * @param partial                 일부 내역만 계산했는지(진행 중인 달, 수집 기간 부족, 계산하지 못한 거래)
     * @param totalCount              그 달의 유효 거래 수(전액 취소 제외)
     * @param calculatedCount         혜택을 계산한 거래 수
     * @param unsupportedCardCount    카드 상품을 알 수 없어 뺀 거래 수
     * @param unidentifiedCount       업종을 확인하지 못해 계산하지 않은 거래 수
     * @param noRuleCount             업종은 확인했지만 카드에 계산할 수 있는 혜택 규칙이 없는 거래 수
     * @param collectionIncomplete    카드사에서 수집한 기간이 그 달 전체를 채우지 못했는지
     * @param collectedFrom           거래를 수집한 기간의 시작일. 알 수 없으면 {@code null}이다.
     */
    public record DataStatus(boolean partial, int totalCount, int calculatedCount, int unsupportedCardCount,
                             int unidentifiedCount, int noRuleCount, boolean collectionIncomplete,
                             LocalDate collectedFrom) {

    }

    /**
     * @param receivedBenefit      실제 사용한 카드 기준의 예상 혜택(A). 계산한 거래가 없으면 {@code null}이다.
     * @param expectedBenefit      같은 소비를 다시 배분했을 때의 예상 혜택(O). 아직 계산하지 않아 {@code null}이다.
     * @param bestCard             혜택이 가장 큰 카드. 혜택이 없으면 {@code null}이다.
     * @param bestCategory         혜택이 가장 큰 업종. 혜택이 없으면 {@code null}이다.
     * @param cards                거래가 있는 카드별 혜택. 혜택이 큰 순서이고, 같으면 사용액이 큰 카드, 그다음 카드 ID 순이다.
     * @param categories           거래가 있는 업종별 혜택. 순서 규칙은 카드와 같다.
     * @param nextMonthAdjustments 다음 달 예산에 반영할 내용. 계산 규칙이 정해지기 전이라 항상 빈 목록이다.
     */
    public record Summary(Long receivedBenefit, Long expectedBenefit, CardBenefit bestCard,
                          CategoryBenefit bestCategory, List<CardBenefit> cards, List<CategoryBenefit> categories,
                          List<BudgetAdjustment> nextMonthAdjustments) {

    }

    /** 카드 한 장의 사용액과 혜택. {@code cardId}는 보유카드 ID다. 계산한 거래가 없으면 {@code benefit}은 {@code null}이다. */
    public record CardBenefit(long cardId, long spendAmount, int transactionCount, Long benefit) {

    }

    /** 업종 하나의 사용액과 혜택. 계산한 거래가 없으면 {@code benefit}은 {@code null}이다. */
    public record CategoryBenefit(SpendingCategory category, long spendAmount, int transactionCount, Long benefit) {

    }

    /** 다음 달 예산 조정 한 가지. */
    public record BudgetAdjustment(SpendingCategory category, long amount) {

    }

}
