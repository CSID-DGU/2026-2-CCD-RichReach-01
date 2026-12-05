package com.richreach.report.habit;

import com.richreach.benefit.service.BenefitCalculator;
import com.richreach.card.service.BenefitRuleQueryService;
import com.richreach.global.category.SpendingCategory;
import com.richreach.report.calculation.MonthlyBenefitEvaluator;
import com.richreach.report.dto.AssignmentResult;
import com.richreach.report.dto.AssignmentStatus;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;

/** B: pre-join card choice habits applied to this month's unchanged purchases. */
@Component
@RequiredArgsConstructor
public class HabitBenefitCalculator {
    private final BenefitCalculator calculator;
    private final BenefitRuleQueryService ruleQuery;

    public AssignmentResult calculate(ReportInput input, HabitHistory history) {
        if (!validHistory(input, history)) {
            return AssignmentResult.unavailable(AssignmentStatus.NO_BASELINE,
                List.of("가입 전 최대 3개월 거래 기준이 없거나 기간을 확인할 수 없습니다."));
        }
        Set<Long> candidates = new HashSet<>();
        input.candidates().forEach(card -> candidates.add(card.cardId()));
        Map<Long, Stats> overall = new HashMap<>();
        Map<SpendingCategory, Map<Long, Stats>> byCategory = new HashMap<>();
        for (HabitTransaction transaction : history.transactions()) {
            overall.computeIfAbsent(transaction.cardId(), ignored -> new Stats()).add(transaction.netAmount());
            byCategory.computeIfAbsent(transaction.category(), ignored -> new HashMap<>())
                .computeIfAbsent(transaction.cardId(), ignored -> new Stats()).add(transaction.netAmount());
        }
        Map<Long, Long> selected = new LinkedHashMap<>();
        for (ReportTransaction transaction : input.transactions()) {
            if (transaction.fixed() || !transaction.merchantIdentified()) {
                selected.put(transaction.transactionId(), transaction.actualCardId());
                continue;
            }
            Map<Long, Stats> category = byCategory.getOrDefault(transaction.category(), Map.of());
            int sampleCount = category.values().stream().mapToInt(stats -> stats.count).sum();
            List<Long> ranked = rank(sampleCount < 3 ? overall : category);
            Set<Long> available = history.availableCardIdsByTransaction().get(transaction.transactionId());
            if (available == null) {
                return AssignmentResult.unavailable(AssignmentStatus.NO_BASELINE,
                    List.of("거래 당시 사용 가능했던 카드 정보가 없습니다."));
            }
            Long chosen = ranked.stream().filter(cardId -> candidates.contains(cardId) && available.contains(cardId))
                .findFirst().orElse(null);
            if (chosen == null) {
                return AssignmentResult.unavailable(AssignmentStatus.NO_BASELINE,
                    List.of("기존 카드 사용 패턴에서 당시 사용 가능한 카드가 없습니다."));
            }
            selected.put(transaction.transactionId(), chosen);
        }
        try {
            MonthlyBenefitEvaluator evaluator = new MonthlyBenefitEvaluator(calculator, ruleQuery, input);
            return evaluator.replay(input, selected, AssignmentStatus.OPTIMAL);
        } catch (RuntimeException exception) {
            return AssignmentResult.unavailable(AssignmentStatus.FAILED,
                List.of("기존 방식 혜택을 계산하지 못했습니다."));
        }
    }

    private static boolean validHistory(ReportInput input, HabitHistory history) {
        if (history == null || history.joinedAt() == null || history.transactions().isEmpty()) return false;
        Set<Long> ids = new HashSet<>();
        Set<Long> reportIds = new HashSet<>();
        input.transactions().forEach(transaction -> reportIds.add(transaction.transactionId()));
        for (HabitTransaction transaction : history.transactions()) {
            if (transaction == null || transaction.approvedAt() == null || transaction.category() == null
                || transaction.netAmount() <= 0 || transaction.cardId() <= 0
                || !ids.add(transaction.transactionId()) || reportIds.contains(transaction.transactionId())
                || transaction.approvedAt().isBefore(history.joinedAt().minusMonths(3))
                || !transaction.approvedAt().isBefore(history.joinedAt())) return false;
        }
        return true;
    }

    private static List<Long> rank(Map<Long, Stats> values) {
        List<Long> ranked = new ArrayList<>(values.keySet());
        ranked.sort(Comparator.<Long>comparingInt(cardId -> values.get(cardId).count).reversed()
            .thenComparing(Comparator.<Long>comparingLong(cardId -> values.get(cardId).spend).reversed())
            .thenComparingLong(Long::longValue));
        return ranked;
    }

    private static final class Stats {
        int count;
        long spend;

        void add(long amount) {
            count = Math.addExact(count, 1);
            spend = Math.addExact(spend, amount);
        }
    }
}
