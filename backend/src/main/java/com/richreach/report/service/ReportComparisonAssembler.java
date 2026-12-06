package com.richreach.report.service;

import com.richreach.global.category.SpendingCategory;
import com.richreach.report.dto.AssignmentResult;
import com.richreach.report.dto.AssignmentStatus;
import com.richreach.report.dto.MonthlyReportResponse;
import com.richreach.report.dto.MonthlyReportResponse.CardTransition;
import com.richreach.report.dto.MonthlyReportResponse.CategoryComparison;
import com.richreach.report.dto.MonthlyReportResponse.Comparison;
import com.richreach.report.dto.MonthlyReportResponse.MissedBenefit;
import com.richreach.report.dto.MonthlyReportResponse.ReasonAmount;
import com.richreach.report.dto.MonthlyReportResponse.TransactionComparison;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import com.richreach.report.dto.TransactionAssignment;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** Derives every comparison from one set of A/B/O assignments for the same report input. */
final class ReportComparisonAssembler {
    private ReportComparisonAssembler() {
    }

    static Comparison comparison(ReportInput input, boolean preJoin, AssignmentResult actual,
                                 AssignmentResult habit, AssignmentResult optimized,
                                 boolean performanceKnown) {
        return comparison(input, preJoin, actual, habit, optimized, performanceKnown, null);
    }

    static Comparison comparison(ReportInput input, boolean preJoin, AssignmentResult actual,
                                 AssignmentResult habit, AssignmentResult optimized,
                                 boolean performanceKnown, Long knownActualBenefit) {
        AssignmentResult basis = !preJoin && hasResult(habit) ? habit : actual;
        String basisName = preJoin || !hasResult(habit) ? "ACTUAL" : "HABIT";
        Long a = knownActualBenefit != null ? knownActualBenefit
            : performanceKnown && hasResult(actual) ? actual.totalBenefit() : null;
        Long b = performanceKnown && hasResult(habit) ? habit.totalBenefit() : null;
        Long o = performanceKnown && hasResult(optimized) ? optimized.totalBenefit() : null;
        boolean comparable = performanceKnown && !input.transactions().isEmpty()
            && hasResult(basis) && hasResult(optimized)
            && sameTransactions(input, basis) && sameTransactions(input, optimized)
            && o >= basis.totalBenefit();
        Long additional = comparable && (preJoin || hasResult(habit)) ? o - basis.totalBenefit() : null;
        Double rate = !preJoin && "HABIT".equals(basisName) && additional != null && b > 0
            ? Math.round(additional * 1000.0 / b) / 10.0 : null;
        List<CategoryComparison> categories = additional != null ? categories(input, basis, optimized) : List.of();
        List<CardTransition> transitions = additional != null ? transitions(input, basis, optimized) : List.of();
        String note = !performanceKnown ? "비교에 필요한 거래·혜택 정보가 부족해 금액을 계산할 수 없습니다."
            : preJoin
            ? "현재 연결된 카드 기준 시뮬레이션"
            : hasResult(habit) ? null : "가입 전 카드 사용 패턴을 확인할 수 없어 실제 카드 기준으로 비교합니다.";
        return new Comparison(preJoin ? "PRE_JOIN" : "POST_JOIN", basisName, a, b, o,
            additional, rate, optimized.status().name(), optimized.status() == AssignmentStatus.OPTIMAL,
            "CURRENT_CONNECTED_CARDS", categories, transitions, note);
    }

    static MissedBenefit missed(ReportInput input, AssignmentResult actual, AssignmentResult optimized,
                                boolean performanceKnown) {
        if (!performanceKnown || input.transactions().isEmpty()
            || !hasResult(actual) || !hasResult(optimized) || !sameTransactions(input, actual)
            || !sameTransactions(input, optimized) || optimized.totalBenefit() < actual.totalBenefit()) {
            return new MissedBenefit(null, 0, List.of(), List.of(), null, null);
        }
        Map<Long, TransactionAssignment> a = byId(actual);
        Map<Long, TransactionAssignment> o = byId(optimized);
        // 업종을 확인하지 못한 거래는 혜택 차이가 없고 비교 대상이 아니므로 목록과 건수에서 뺀다.
        List<TransactionComparison> transactions = input.transactions().stream()
            .filter(ReportTransaction::merchantIdentified).map(t -> {
            TransactionAssignment before = a.get(t.transactionId());
            TransactionAssignment after = o.get(t.transactionId());
            return new TransactionComparison(t.transactionId(), t.approvedAt(), t.merchantName(),
                t.category(), t.netAmount(),
                before.cardId(), after.cardId(), before.benefit(), after.benefit(),
                after.benefit() - before.benefit(), before.benefitByRule(), after.benefitByRule());
        }).toList();
        long offsettingLoss = transactions.stream().filter(t -> t.difference() < 0)
            .mapToLong(t -> -t.difference()).sum();
        Map<String, Long> reasonTotals = new LinkedHashMap<>();
        for (TransactionComparison transaction : transactions) {
            if (transaction.difference() <= 0) continue;
            TransactionAssignment before = a.get(transaction.transactionId());
            String reason = before.performanceBlocked() ? "PERFORMANCE_SHORT"
                : before.limitReached() ? "LIMIT_REACHED"
                : transaction.actualCardId() != transaction.reallocatedCardId() ? "OTHER_CARD" : "UNKNOWN";
            reasonTotals.merge(reason, transaction.difference(), Long::sum);
        }
        List<ReasonAmount> reasons = new ArrayList<>();
        for (String code : List.of("PERFORMANCE_SHORT", "LIMIT_REACHED", "OTHER_CARD", "UNKNOWN")) {
            if (reasonTotals.containsKey(code)) reasons.add(new ReasonAmount(code, reasonTotals.get(code)));
        }
        return new MissedBenefit(optimized.totalBenefit() - actual.totalBenefit(), offsettingLoss,
            reasons, transactions, transactions.size(),
            (int) transactions.stream().filter(t -> t.difference() > 0).count());
    }

    private static List<CategoryComparison> categories(ReportInput input, AssignmentResult basis,
                                                       AssignmentResult optimized) {
        Map<Long, TransactionAssignment> before = byId(basis);
        Map<Long, TransactionAssignment> after = byId(optimized);
        Map<SpendingCategory, long[]> totals = new EnumMap<>(SpendingCategory.class);
        Map<SpendingCategory, Map<CardPair, Long>> moves = new EnumMap<>(SpendingCategory.class);
        input.transactions().stream().filter(ReportTransaction::merchantIdentified).forEach(t -> {
            long[] values = totals.computeIfAbsent(t.category(), ignored -> new long[2]);
            TransactionAssignment left = before.get(t.transactionId());
            TransactionAssignment right = after.get(t.transactionId());
            values[0] += left.benefit();
            values[1] += right.benefit();
            if (left.cardId() != right.cardId()) {
                moves.computeIfAbsent(t.category(), ignored -> new HashMap<>())
                    .merge(new CardPair(left.cardId(), right.cardId()), t.netAmount(), Long::sum);
            }
        });
        List<CategoryComparison> result = new ArrayList<>();
        totals.forEach((category, value) -> {
            CardPair main = moves.getOrDefault(category, Map.of()).entrySet().stream()
                .max(Map.Entry.comparingByValue()).map(Map.Entry::getKey).orElse(null);
            result.add(new CategoryComparison(category, value[0], value[1], value[1] - value[0],
                main == null ? null : main.from(), main == null ? null : main.to(),
                Math.max(0, moves.getOrDefault(category, Map.of()).size() - 1)));
        });
        result.sort(Comparator.comparingLong(CategoryComparison::difference).reversed());
        return result;
    }

    private static List<CardTransition> transitions(ReportInput input, AssignmentResult basis,
                                                    AssignmentResult optimized) {
        Map<Long, TransactionAssignment> before = byId(basis);
        Map<Long, TransactionAssignment> after = byId(optimized);
        Map<CardPair, long[]> totals = new HashMap<>();
        input.transactions().forEach(t -> {
            TransactionAssignment left = before.get(t.transactionId());
            TransactionAssignment right = after.get(t.transactionId());
            if (left.cardId() == right.cardId()) return;
            long[] value = totals.computeIfAbsent(new CardPair(left.cardId(), right.cardId()), ignored -> new long[3]);
            value[0]++;
            value[1] += t.netAmount();
            value[2] += right.benefit() - left.benefit();
        });
        List<CardTransition> result = new ArrayList<>();
        totals.forEach((pair, value) -> result.add(new CardTransition(pair.from, pair.to,
            Math.toIntExact(value[0]), value[1], value[2])));
        result.sort(Comparator.comparingLong(CardTransition::spendAmount).reversed());
        return result;
    }

    private static boolean hasResult(AssignmentResult result) {
        return result != null && result.status().hasResult();
    }

    private static boolean sameTransactions(ReportInput input, AssignmentResult result) {
        if (result.assignments().size() != input.transactions().size()) return false;
        Map<Long, TransactionAssignment> assignments = byId(result);
        return assignments.size() == input.transactions().size()
            && input.transactions().stream().allMatch(t -> assignments.containsKey(t.transactionId()));
    }

    private static Map<Long, TransactionAssignment> byId(AssignmentResult result) {
        Map<Long, TransactionAssignment> values = new LinkedHashMap<>();
        result.assignments().forEach(a -> values.put(a.transactionId(), a));
        return values;
    }

    private record CardPair(long from, long to) {
    }
}
