package com.richreach.report.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.richreach.card.dto.BenefitMetaResponse;
import com.richreach.card.dto.CalculationRule;
import com.richreach.card.service.BenefitMetaService;
import com.richreach.card.service.BenefitRuleQueryService;
import com.richreach.codef.service.CollectionRangeQueryService;
import com.richreach.global.category.SpendingCategory;
import com.richreach.plan.service.PlanQueryService;
import com.richreach.report.dto.AssignmentResult;
import com.richreach.report.dto.AssignmentStatus;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import com.richreach.report.dto.TransactionAssignment;
import com.richreach.report.habit.HabitBenefitCalculator;
import com.richreach.report.reallocation.ReallocationCalculator;
import com.richreach.transaction.dto.CardScope;
import com.richreach.transaction.dto.TransactionSummaryResponse;
import com.richreach.transaction.service.TransactionSummaryService;
import com.richreach.user.entity.User;
import com.richreach.user.repository.UserRepository;
import java.math.BigDecimal;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.time.ZoneId;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.OptionalLong;
import java.util.Set;
import org.junit.jupiter.api.Test;

class MonthlyReportServiceTest {
    @Test
    void unknownPerformanceKeepsKnownActualBenefitAndPartialCardBreakdown() {
        var loader = mock(ReportInputLoader.class);
        var actual = mock(ActualBenefitCalculator.class);
        var habit = mock(HabitBenefitCalculator.class);
        var reallocation = mock(ReallocationCalculator.class);
        var history = mock(ReportHistoryLoader.class);
        var users = mock(UserRepository.class);
        var rules = mock(BenefitRuleQueryService.class);
        var meta = mock(BenefitMetaService.class);
        var budgets = mock(ReportBudgetAdjustmentService.class);
        var coverage = mock(ReportCoverage.class);
        var transactions = mock(TransactionSummaryService.class);
        var plans = mock(PlanQueryService.class);
        var estimator = mock(UnidentifiedBenefitEstimator.class);
        when(estimator.estimate(any(), any())).thenReturn(UnidentifiedBenefitEstimator.Estimate.none());
        var ranges = mock(CollectionRangeQueryService.class);
        var clock = Clock.fixed(Instant.parse("2026-12-06T03:00:00Z"), ZoneId.of("Asia/Seoul"));
        var service = new MonthlyReportService(loader, actual, habit, reallocation, history, users,
            rules, meta, budgets, coverage, estimator, transactions, plans, ranges, clock);
        var month = YearMonth.of(2026, 11);
        when(plans.findExpectedBenefit(1, month)).thenReturn(OptionalLong.of(4_321));
        var input = new ReportInput(1, month, List.of(
            new ReportTransaction(1, LocalDateTime.of(2026,11,3,12,0), SpendingCategory.CAFE, 10_000, 11, true, false),
            new ReportTransaction(2, LocalDateTime.of(2026,11,4,12,0), SpendingCategory.CAFE, 10_000, 12, true, false)),
            List.of(new ReportCard(11, 101, 200_000, true, true),
                new ReportCard(12, 102, 0, true, false)), 0);
        var result = AssignmentResult.of(AssignmentStatus.OPTIMAL, List.of(
            new TransactionAssignment(1, 11, 1_000, Map.of(), false, false),
            new TransactionAssignment(2, 12, 0, Map.of(), false, false)), true, List.of());
        when(loader.load(1, month)).thenReturn(input);
        when(actual.calculate(input)).thenReturn(result);
        when(reallocation.calculate(any(), any(), any())).thenReturn(result);
        var user = mock(User.class);
        when(user.getCreatedAt()).thenReturn(LocalDateTime.of(2026, 10, 1, 0, 0));
        when(users.findById(1L)).thenReturn(Optional.of(user));
        when(habit.calculate(any(), any())).thenReturn(AssignmentResult.unavailable(AssignmentStatus.NO_BASELINE, List.of()));
        when(rules.findForCalculation(102)).thenReturn(List.of(new CalculationRule(200L,
            Set.of(SpendingCategory.CAFE), false, false, BigDecimal.TEN, "KRW", null,
            null, null, null, null, null, null, null, "BASE", 100_000L, null, true)));
        when(coverage.calculableCardIds(input)).thenReturn(Set.of(11L, 12L));
        when(transactions.summarize(1, month, CardScope.ALL)).thenReturn(new TransactionSummaryResponse(
            null, "2026-11", LocalDate.of(2026,11,1), LocalDate.of(2026,11,30),
            LocalDate.of(2026,11,1), false, 20_000, 0, 2, null, List.of(), List.of()));
        when(ranges.coverageForMonth(1, month)).thenReturn(CollectionRangeQueryService.MonthCoverage.COMPLETE);
        when(ranges.collectedThrough(1)).thenReturn(Optional.of(LocalDate.of(2026,11,30)));
        when(meta.get()).thenReturn(new BenefitMetaResponse(LocalDate.of(2026,11,1)));
        var report = service.report(1, "2026-11").orElseThrow();
        assertThat(report.summary().receivedBenefit()).isEqualTo(1_000);
        assertThat(report.summary().cards()).extracting(c -> c.benefit()).contains(1_000L).containsNull();
        assertThat(report.comparison().actualBenefit()).isEqualTo(1_000);
        assertThat(report.comparison().additionalBenefit()).isNull();
        // 전월 실적을 몰라 비교는 꺼져도, 그 달 플랜의 예상 혜택은 그대로 내려간다.
        assertThat(report.summary().expectedBenefit()).isEqualTo(4_321L);
        assertThat(report.dataStatus().calculatedCount()).isEqualTo(1);
        assertThat(report.dataStatus().collectedThrough()).isEqualTo(LocalDate.of(2026,11,30));
    }
}
