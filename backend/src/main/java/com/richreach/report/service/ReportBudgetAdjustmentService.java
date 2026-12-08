package com.richreach.report.service;

import com.richreach.global.category.SpendingCategory;
import com.richreach.codef.service.CollectionRangeQueryService;
import com.richreach.plan.dto.PlanMonthDraftResponse;
import com.richreach.plan.dto.PlanCreateRequest;
import com.richreach.plan.service.PlanMonthDraftService;
import com.richreach.report.dto.MonthlyReportResponse.BudgetAdjustment;
import com.richreach.report.dto.ReportInput;
import com.richreach.transaction.service.TransactionSummaryService;
import java.time.Clock;
import java.time.YearMonth;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Read-only REPORT-01 budget-share suggestion. It never creates or changes a plan. */
@Service
@RequiredArgsConstructor
public class ReportBudgetAdjustmentService {
    private final TransactionSummaryService transactions;
    private final CollectionRangeQueryService collectionRanges;
    private final PlanMonthDraftService drafts;
    private final Clock clock;

    public record Proposal(List<BudgetAdjustment> adjustments, PlanCreateRequest.Budget budget) {
    }

    @Transactional(readOnly = true)
    public Proposal proposal(ReportInput input) {
        YearMonth month = input.month();
        if (!month.equals(YearMonth.now(clock).minusMonths(1))) return null;
        var collectedFrom = collectionRanges.collectedFrom(input.userId()).orElse(null);
        if (collectedFrom == null || collectedFrom.isAfter(month.minusMonths(3).atDay(1))) return null;
        for (int offset = -3; offset <= 0; offset++) {
            if (collectionRanges.coverageForMonth(input.userId(), month.plusMonths(offset))
                != CollectionRangeQueryService.MonthCoverage.COMPLETE) return null;
        }
        PlanMonthDraftResponse draft = drafts.draft(input.userId());
        if (draft.planExists() || draft.budget() == null || draft.budget().total() <= 0) return null;
        Set<Long> selected = input.candidates().stream().map(card -> card.cardId()).collect(Collectors.toSet());
        if (selected.isEmpty()) return null;
        Map<SpendingCategory, Long> before = new EnumMap<>(SpendingCategory.class);
        Map<SpendingCategory, Long> after = new EnumMap<>(SpendingCategory.class);
        for (int offset = -3; offset <= 0; offset++) {
            YearMonth source = month.plusMonths(offset);
            Map<SpendingCategory, Long> spend = new EnumMap<>(SpendingCategory.class);
            transactions.cardCategorySpend(input.userId(), source).forEach((cardId, categories) -> {
                if (selected.contains(cardId)) {
                    categories.forEach((category, amount) -> spend.merge(category, amount, Math::addExact));
                }
            });
            if (offset < 0) spend.forEach((category, amount) -> before.merge(category, amount, Math::addExact));
            if (offset > -3) spend.forEach((category, amount) -> after.merge(category, amount, Math::addExact));
        }
        long beforeTotal = before.values().stream().mapToLong(Long::longValue).sum();
        long afterTotal = after.values().stream().mapToLong(Long::longValue).sum();
        if (beforeTotal <= 0 || afterTotal <= 0) return null;
        long total = draft.budget().total();
        long unit = total % 1_000 == 0 ? 1_000 : 1;
        Map<SpendingCategory, Long> baseline = allocate(before, beforeTotal, total, unit);
        Map<SpendingCategory, Long> proposed = allocate(after, afterTotal, total, unit);
        List<BudgetAdjustment> result = new ArrayList<>();
        for (SpendingCategory category : SpendingCategory.values()) {
            long difference = proposed.get(category) - baseline.get(category);
            if (difference != 0) result.add(new BudgetAdjustment(category, difference));
        }
        result.sort(Comparator.comparingLong((BudgetAdjustment item) -> Math.abs(item.amount())).reversed()
            .thenComparing(item -> item.category().name()));
        if (result.isEmpty()) return null;
        var categories = new ArrayList<PlanCreateRequest.CategoryBudget>();
        for (SpendingCategory category : SpendingCategory.values()) {
            categories.add(new PlanCreateRequest.CategoryBudget(category.name(), proposed.get(category)));
        }
        return new Proposal(result, new PlanCreateRequest.Budget(total, categories));
    }

    /** Largest remainder allocation; both compared allocations sum exactly to the same budget. */
    static Map<SpendingCategory, Long> allocate(Map<SpendingCategory, Long> spend,
                                                long spendTotal, long budget, long unit) {
        long units = budget / unit;
        Map<SpendingCategory, Long> result = new EnumMap<>(SpendingCategory.class);
        List<SpendingCategory> order = new ArrayList<>(List.of(SpendingCategory.values()));
        long used = 0;
        for (SpendingCategory category : order) {
            long numerator = Math.multiplyExact(units, spend.getOrDefault(category, 0L));
            long share = numerator / spendTotal;
            result.put(category, share * unit);
            used += share;
        }
        order.sort(Comparator.comparingLong((SpendingCategory category) ->
            Math.multiplyExact(units, spend.getOrDefault(category, 0L)) % spendTotal).reversed()
            .thenComparing(Enum::name));
        for (int i = 0; i < units - used; i++) {
            result.merge(order.get(i), unit, Math::addExact);
        }
        return result;
    }
}
