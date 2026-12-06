package com.richreach.report.service;

import static org.assertj.core.api.Assertions.assertThat;

import com.richreach.global.category.SpendingCategory;
import com.richreach.report.dto.AssignmentResult;
import com.richreach.report.dto.AssignmentStatus;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import com.richreach.report.dto.TransactionAssignment;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;

class ReportComparisonAssemblerTest {
    private static final ReportInput INPUT = new ReportInput(1, YearMonth.of(2026, 11),
        List.of(new ReportTransaction(11, LocalDateTime.of(2026, 11, 17, 9, 0),
            SpendingCategory.CAFE, 20_000, 1, true, false)),
        List.of(new ReportCard(1, 101, 0, true), new ReportCard(2, 102, 0, true)), 0);

    private static AssignmentResult result(long cardId, long benefit) {
        return AssignmentResult.of(AssignmentStatus.FEASIBLE,
            List.of(new TransactionAssignment(11, cardId, benefit, Map.of(), false, false)), true, List.of());
    }

    @Test
    void preJoinUsesActualForTopCategoryAndMissedTransactions() {
        var actual = result(1, 200);
        var optimized = result(2, 1_500);
        var comparison = ReportComparisonAssembler.comparison(INPUT, true, actual, null, optimized, true);
        var missed = ReportComparisonAssembler.missed(INPUT, actual, optimized, true);
        assertThat(comparison.mode()).isEqualTo("PRE_JOIN");
        assertThat(comparison.basis()).isEqualTo("ACTUAL");
        assertThat(comparison.additionalBenefit()).isEqualTo(1_300);
        assertThat(comparison.improvementRate()).isNull();
        assertThat(comparison.maximumProven()).isFalse();
        assertThat(comparison.categories()).singleElement().satisfies(category -> {
            assertThat(category.difference()).isEqualTo(1_300);
            assertThat(category.fromCardId()).isEqualTo(1);
            assertThat(category.toCardId()).isEqualTo(2);
        });
        assertThat(missed.amount()).isEqualTo(1_300);
        assertThat(missed.reasons()).singleElement().satisfies(reason -> {
            assertThat(reason.reason()).isEqualTo("OTHER_CARD");
            assertThat(reason.amount()).isEqualTo(1_300);
        });
        assertThat(missed.transactions()).singleElement().satisfies(transaction ->
            assertThat(transaction.difference()).isEqualTo(1_300));
    }

    @Test
    void postJoinUsesHabitButMissedStillUsesActual() {
        var actual = result(1, 200);
        var habit = result(1, 100);
        var optimized = result(2, 1_500);
        var comparison = ReportComparisonAssembler.comparison(INPUT, false, actual, habit, optimized, true);
        assertThat(comparison.mode()).isEqualTo("POST_JOIN");
        assertThat(comparison.basis()).isEqualTo("HABIT");
        assertThat(comparison.additionalBenefit()).isEqualTo(1_400);
        assertThat(comparison.improvementRate()).isEqualTo(1_400.0);
        assertThat(ReportComparisonAssembler.missed(INPUT, actual, optimized, true).amount()).isEqualTo(1_300);
    }

    @Test
    void unknownPreviousPerformanceDoesNotBecomeZeroBenefit() {
        var actual = result(1, 200);
        var optimized = result(2, 1_500);
        assertThat(ReportComparisonAssembler.comparison(INPUT, true, actual, null, optimized, false)
            .additionalBenefit()).isNull();
        assertThat(ReportComparisonAssembler.missed(INPUT, actual, optimized, false).amount()).isNull();
    }

    @Test
    void postJoinWithoutHabitKeepsActualAndOptimizedButNoBenefitGap() {
        var comparison = ReportComparisonAssembler.comparison(INPUT, false,
            result(1, 200), null, result(2, 1_500), true);
        assertThat(comparison.actualBenefit()).isEqualTo(200);
        assertThat(comparison.reallocatedBenefit()).isEqualTo(1_500);
        assertThat(comparison.additionalBenefit()).isNull();
        assertThat(comparison.improvementRate()).isNull();
        assertThat(comparison.categories()).isEmpty();
    }

    @Test
    void sameCardBenefitIncreaseHasUnknownCauseWithoutCalculationEvidence() {
        var missed = ReportComparisonAssembler.missed(INPUT, result(1, 200), result(1, 300), true);
        assertThat(missed.amount()).isEqualTo(100);
        assertThat(missed.reasons()).singleElement().satisfies(reason -> {
            assertThat(reason.reason()).isEqualTo("UNKNOWN");
            assertThat(reason.amount()).isEqualTo(100);
        });
    }

    @Test
    void negativeTransactionDifferenceOffsetsPositiveReasons() {
        var input = new ReportInput(1, YearMonth.of(2026, 11),
            List.of(new ReportTransaction(11, LocalDateTime.of(2026, 11, 1, 9, 0),
                    SpendingCategory.CAFE, 20_000, 1, true, false),
                new ReportTransaction(12, LocalDateTime.of(2026, 11, 2, 9, 0),
                    SpendingCategory.CAFE, 20_000, 1, true, false)),
            INPUT.cards(), 0);
        var actual = AssignmentResult.of(AssignmentStatus.FEASIBLE,
            List.of(new TransactionAssignment(11, 1, 50, Map.of(), false, false),
                new TransactionAssignment(12, 1, 100, Map.of(), false, false)), true, List.of());
        var optimized = AssignmentResult.of(AssignmentStatus.FEASIBLE,
            List.of(new TransactionAssignment(11, 2, 200, Map.of(), false, false),
                new TransactionAssignment(12, 1, 50, Map.of(), false, false)), true, List.of());

        var missed = ReportComparisonAssembler.missed(input, actual, optimized, true);
        assertThat(missed.amount()).isEqualTo(100);
        assertThat(missed.offsettingLoss()).isEqualTo(50);
        assertThat(missed.comparedTransactionCount()).isEqualTo(2);
        assertThat(missed.betterTransactionCount()).isEqualTo(1);
        assertThat(missed.reasons()).singleElement().satisfies(reason ->
            assertThat(reason.amount()).isEqualTo(150));
        assertThat(missed.transactions()).extracting(t -> t.difference())
            .containsExactly(150L, -50L);
    }
}
