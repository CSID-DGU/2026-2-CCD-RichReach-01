package com.richreach.report.habit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.richreach.benefit.dto.BenefitResult;
import com.richreach.benefit.service.BenefitCalculator;
import com.richreach.global.category.SpendingCategory;
import com.richreach.report.dto.AssignmentStatus;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import com.richreach.report.service.ActualBenefitCalculator;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;

class HabitBenefitCalculatorTest {

    @Test
    void keepsTheCardActuallyUsedForTheHabitBaseline() {
        BenefitCalculator calculator = mock(BenefitCalculator.class);
        when(calculator.calculatePurchases(eq(101L), anyList(), eq(200_000L))).thenReturn(Map.of(
            1L, new BenefitResult(500L, Map.of(SpendingCategory.CAFE, 500L), true, List.of())));
        ReportInput input = new ReportInput(1L, YearMonth.of(2026, 11), List.of(
            new ReportTransaction(1L, LocalDateTime.of(2026, 11, 2, 12, 0),
                SpendingCategory.CAFE, 10_000L, 11L, true, false)), List.of(
                    new ReportCard(11L, 101L, 200_000L, true),
                    new ReportCard(22L, 202L, 200_000L, true)), 0);

        var result = new HabitBenefitCalculator(new ActualBenefitCalculator(calculator)).calculate(input);

        assertThat(result.status()).isEqualTo(AssignmentStatus.OPTIMAL);
        assertThat(result.totalBenefit()).isEqualTo(500L);
        assertThat(result.assignments()).singleElement().satisfies(assignment -> {
            assertThat(assignment.transactionId()).isEqualTo(1L);
            assertThat(assignment.cardId()).isEqualTo(11L);
            assertThat(assignment.benefit()).isEqualTo(500L);
        });
        verify(calculator).calculatePurchases(eq(101L), anyList(), eq(200_000L));
    }
}
