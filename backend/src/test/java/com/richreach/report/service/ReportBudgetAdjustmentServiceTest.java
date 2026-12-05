package com.richreach.report.service;

import static org.assertj.core.api.Assertions.assertThat;

import com.richreach.global.category.SpendingCategory;
import com.richreach.codef.service.CollectionRangeQueryService;
import com.richreach.plan.dto.PlanCreateRequest;
import com.richreach.plan.dto.PlanMonthDraftResponse;
import com.richreach.plan.service.PlanMonthDraftService;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import com.richreach.transaction.service.TransactionSummaryService;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.YearMonth;
import java.time.ZoneId;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

class ReportBudgetAdjustmentServiceTest {
    @Test
    void twoPeriodsUseTheSameBudgetAndLargestRemainder() {
        var before = ReportBudgetAdjustmentService.allocate(Map.of(
            SpendingCategory.SHOPPING, 250L,
            SpendingCategory.TRANSPORT, 100L,
            SpendingCategory.DINING, 650L), 1_000, 1_000_000, 1_000);
        var after = ReportBudgetAdjustmentService.allocate(Map.of(
            SpendingCategory.SHOPPING, 230L,
            SpendingCategory.TRANSPORT, 115L,
            SpendingCategory.DINING, 655L), 1_000, 1_000_000, 1_000);
        assertThat(before.values().stream().mapToLong(Long::longValue).sum()).isEqualTo(1_000_000);
        assertThat(after.values().stream().mapToLong(Long::longValue).sum()).isEqualTo(1_000_000);
        assertThat(after.get(SpendingCategory.SHOPPING) - before.get(SpendingCategory.SHOPPING))
            .isEqualTo(-20_000);
        assertThat(after.get(SpendingCategory.TRANSPORT) - before.get(SpendingCategory.TRANSPORT))
            .isEqualTo(15_000);
        assertThat(after.get(SpendingCategory.DINING) - before.get(SpendingCategory.DINING))
            .isEqualTo(5_000);
    }

    @Test
    void returnsFullProposedBudgetForThePlanScreenWithoutMutatingTheDraft() {
        var transactions = mock(TransactionSummaryService.class);
        var ranges = mock(CollectionRangeQueryService.class);
        var drafts = mock(PlanMonthDraftService.class);
        var clock = Clock.fixed(Instant.parse("2026-12-05T00:00:00Z"), ZoneId.of("Asia/Seoul"));
        var service = new ReportBudgetAdjustmentService(transactions, ranges, drafts, clock);
        var input = new ReportInput(1, YearMonth.of(2026, 11), List.of(),
            List.of(new ReportCard(10, 100, 0, true)), 0);
        when(ranges.collectedFrom(1)).thenReturn(Optional.of(LocalDate.of(2026, 8, 1)));
        for (int m = 8; m <= 11; m++) {
            when(ranges.coverageForMonth(1, YearMonth.of(2026, m)))
                .thenReturn(CollectionRangeQueryService.MonthCoverage.COMPLETE);
        }
        var originalBudget = new PlanCreateRequest.Budget(900_000L, List.of());
        when(drafts.draft(1)).thenReturn(new PlanMonthDraftResponse("2026-12", false,
            PlanMonthDraftResponse.SOURCE_PREVIOUS_BUDGET, originalBudget, "2026-11", 0));
        when(transactions.cardCategorySpend(1, YearMonth.of(2026, 8)))
            .thenReturn(Map.of(10L, Map.of(SpendingCategory.SHOPPING, 100L)));
        when(transactions.cardCategorySpend(1, YearMonth.of(2026, 9)))
            .thenReturn(Map.of(10L, Map.of(SpendingCategory.TRANSPORT, 100L)));
        when(transactions.cardCategorySpend(1, YearMonth.of(2026, 10)))
            .thenReturn(Map.of(10L, Map.of(SpendingCategory.SHOPPING, 100L)));
        when(transactions.cardCategorySpend(1, YearMonth.of(2026, 11)))
            .thenReturn(Map.of(10L, Map.of(SpendingCategory.TRANSPORT, 100L)));

        var proposal = service.proposal(input);
        assertThat(proposal).isNotNull();
        assertThat(proposal.adjustments()).contains(
            new com.richreach.report.dto.MonthlyReportResponse.BudgetAdjustment(SpendingCategory.SHOPPING, -300_000),
            new com.richreach.report.dto.MonthlyReportResponse.BudgetAdjustment(SpendingCategory.TRANSPORT, 300_000));
        assertThat(proposal.budget().byCategory().stream().mapToLong(item -> item.amount()).sum())
            .isEqualTo(900_000);
        assertThat(proposal.budget().byCategory()).hasSize(SpendingCategory.values().length);
        assertThat(originalBudget.byCategory()).isEmpty();
    }
    @Test
    void noProposalWhenOneSourceMonthWasOnlyPartlyCollected() {
        var transactions = mock(TransactionSummaryService.class);
        var ranges = mock(CollectionRangeQueryService.class);
        var drafts = mock(PlanMonthDraftService.class);
        var clock = Clock.fixed(Instant.parse("2026-12-05T00:00:00Z"), ZoneId.of("Asia/Seoul"));
        var service = new ReportBudgetAdjustmentService(transactions, ranges, drafts, clock);
        var input = new ReportInput(1, YearMonth.of(2026, 11), List.of(),
            List.of(new ReportCard(10, 100, 0, true)), 0);
        when(ranges.collectedFrom(1)).thenReturn(Optional.of(LocalDate.of(2026, 8, 1)));
        for (int m = 8; m <= 11; m++) {
            when(ranges.coverageForMonth(1, YearMonth.of(2026, m))).thenReturn(
                m == 10 ? CollectionRangeQueryService.MonthCoverage.PARTIAL
                    : CollectionRangeQueryService.MonthCoverage.COMPLETE);
        }
        assertThat(service.proposal(input)).isNull();
    }
}
