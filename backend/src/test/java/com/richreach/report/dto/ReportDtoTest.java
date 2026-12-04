package com.richreach.report.dto;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.richreach.global.category.SpendingCategory;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

class ReportDtoTest {

    private static final LocalDateTime AT = LocalDateTime.of(2026, 11, 10, 12, 0);

    private static ReportTransaction transaction(long id, long cardId, boolean identified) {
        return new ReportTransaction(id, AT, SpendingCategory.CAFE, 10_000, cardId, identified, false);
    }

    private static TransactionAssignment assignment(long id, long benefit) {
        return new TransactionAssignment(id, 1, benefit, Map.of(), false, false);
    }

    @Test
    @DisplayName("입력은 후보 카드, 유효 거래 수, 업종 미확인 거래 수를 알려준다")
    void summarizesTheInput() {
        ReportInput input = new ReportInput(1, YearMonth.of(2026, 11),
            List.of(transaction(1, 10, true), transaction(2, 20, false)),
            List.of(new ReportCard(10, 100, 0, true), new ReportCard(20, 200, 0, false)), 3);

        assertThat(input.candidates()).extracting(ReportCard::cardId).containsExactly(10L);
        assertThat(input.validTransactionCount()).isEqualTo(5);
        assertThat(input.unidentifiedCount()).isEqualTo(1);
    }

    @Test
    @DisplayName("중복 거래, 중복 카드, 카드가 없는 거래, 0원 거래는 만들 수 없다")
    void rejectsInconsistentInput() {
        ReportCard card = new ReportCard(10, 100, 0, true);
        YearMonth month = YearMonth.of(2026, 11);

        assertThatThrownBy(() -> new ReportInput(1, month, List.of(transaction(1, 10, true), transaction(1, 10, true)),
            List.of(card), 0)).isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ReportInput(1, month, List.of(), List.of(card, card), 0))
            .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ReportInput(1, month, List.of(transaction(1, 99, true)), List.of(card), 0))
            .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new ReportTransaction(1, AT, SpendingCategory.CAFE, 0, 10, true, false))
            .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    @DisplayName("결과의 합계는 거래별 혜택의 합이고, 계산하지 못한 결과는 0원이 아니라 null이다")
    void separatesZeroFromUnavailable() {
        AssignmentResult zero = AssignmentResult.of(AssignmentStatus.OPTIMAL, List.of(assignment(1, 0)), true, List.of());
        AssignmentResult some = AssignmentResult.of(AssignmentStatus.FEASIBLE,
            List.of(assignment(1, 100), assignment(2, 200)), true, List.of());
        AssignmentResult failed = AssignmentResult.unavailable(AssignmentStatus.FAILED, List.of("시간 초과"));

        assertThat(zero.totalBenefit()).isZero();
        assertThat(some.totalBenefit()).isEqualTo(300);
        assertThat(failed.totalBenefit()).isNull();
        assertThatThrownBy(() -> new AssignmentResult(AssignmentStatus.OPTIMAL, List.of(assignment(1, 100)), 999L, true,
            List.of())).isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new AssignmentResult(AssignmentStatus.NO_BASELINE, List.of(), 0L, true, List.of()))
            .isInstanceOf(IllegalArgumentException.class);
    }

}
