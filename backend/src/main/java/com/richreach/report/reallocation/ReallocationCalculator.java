package com.richreach.report.reallocation;

import com.richreach.benefit.dto.BenefitPurchase;
import com.richreach.benefit.service.BenefitCalculator;
import com.richreach.card.service.BenefitRuleQueryService;
import com.richreach.global.category.SpendingCategory;
import com.richreach.plan.optimizer.PlanStrategyInput;
import com.richreach.plan.optimizer.cpsat.CpSatPlanStrategyRunner;
import com.richreach.report.calculation.MonthlyBenefitEvaluator;
import com.richreach.report.dto.AssignmentResult;
import com.richreach.report.dto.AssignmentStatus;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import com.richreach.report.dto.TransactionAssignment;
import java.time.Duration;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;

/**
 * 거래 재배분 O. 기존 월간 플랜 CP-SAT의 한도 모델을 재사용하고,
 * 거래별 배정을 원래 혜택 계산기로 월 전체 재검산한다.
 */
@Component
@RequiredArgsConstructor
public class ReallocationCalculator {

    private final BenefitCalculator calculator;
    private final BenefitRuleQueryService ruleQuery;
    private final CpSatPlanStrategyRunner planner;

    public AssignmentResult calculate(ReportInput input, Duration timeLimit) {
        return calculate(input, timeLimit, null);
    }

    public AssignmentResult calculate(ReportInput input, Duration timeLimit, AssignmentResult habit) {
        if (timeLimit == null || timeLimit.isZero() || timeLimit.isNegative()) {
            return AssignmentResult.unavailable(AssignmentStatus.FAILED, List.of("계산 시간 제한이 필요합니다."));
        }
        long started = System.nanoTime();
        Map<Long, Long> selected = new LinkedHashMap<>();
        for (ReportTransaction transaction : input.transactions()) {
            selected.put(transaction.transactionId(), transaction.actualCardId());
        }
        if (input.transactions().isEmpty()) {
            return AssignmentResult.of(AssignmentStatus.OPTIMAL, List.of(), true, List.of());
        }
        try {
            MonthlyBenefitEvaluator evaluator = new MonthlyBenefitEvaluator(calculator, ruleQuery, input);
            AssignmentResult best = evaluator.replay(input, selected, AssignmentStatus.FEASIBLE);
            Map<Long, Long> habitSelected = validHabit(input, habit);
            if (habitSelected != null) {
                AssignmentResult checked = evaluator.replay(input, habitSelected, AssignmentStatus.FEASIBLE);
                if (checked.totalBenefit().equals(habit.totalBenefit())
                    && checked.totalBenefit() > best.totalBenefit()) {
                    best = checked;
                    selected = habitSelected;
                }
            }
            if (System.nanoTime() - started >= timeLimit.toNanos()) {
                return withLimitNote(input, best);
            }
            List<ReportTransaction> movable = input.transactions().stream()
                .filter(t -> !t.fixed() && t.merchantIdentified()).toList();
            if (movable.isEmpty()) {
                return evaluator.replay(input, selected, AssignmentStatus.OPTIMAL);
            }
            if (input.candidates().isEmpty()) {
                return evaluator.replay(input, selected, AssignmentStatus.OPTIMAL);
            }
            if (input.candidates().size() == 1) {
                long onlyCardId = input.candidates().get(0).cardId();
                for (ReportTransaction transaction : movable) {
                    selected.put(transaction.transactionId(), onlyCardId);
                }
                AssignmentResult only = evaluator.replay(input, selected, AssignmentStatus.OPTIMAL);
                if (only.totalBenefit() >= best.totalBenefit()) return only;
                return AssignmentResult.of(AssignmentStatus.FEASIBLE, best.assignments(), best.confirmedOnly(),
                    List.of("실제 사용 배정을 유지했습니다. 현재 후보보다 혜택이 높지만 전체 최적성은 증명하지 않았습니다."));
            }

            // Fixed and unidentified purchases remain approved on their actual cards.
            Map<Long, List<BenefitPurchase>> fixed = new LinkedHashMap<>();
            Map<Long, Map<SpendingCategory, Long>> committed = new LinkedHashMap<>();
            Map<SpendingCategory, Long> budget = new EnumMap<>(SpendingCategory.class);
            for (ReportTransaction transaction : input.transactions()) {
                budget.merge(transaction.category(), transaction.netAmount(), Math::addExact);
                if (transaction.fixed() || !transaction.merchantIdentified()) {
                    fixed.computeIfAbsent(transaction.actualCardId(), ignored -> new ArrayList<>())
                        .add(transaction.toPurchase());
                    committed.computeIfAbsent(transaction.actualCardId(), ignored -> new EnumMap<>(SpendingCategory.class))
                        .merge(transaction.category(), transaction.netAmount(), Math::addExact);
                }
            }
            long remainingNanos = timeLimit.toNanos() - (System.nanoTime() - started)
                - Math.min(Duration.ofMillis(500).toNanos(), timeLimit.toNanos() / 5);
            if (remainingNanos > 0) {
                PlanStrategyInput planInput = new PlanStrategyInput(input.userId(), input.month(), budget,
                    input.cards().stream().map(card -> new PlanStrategyInput.CardInput(
                        card.cardId(), card.cardProductId(), card.previousMonthSpend())).toList(),
                    Duration.ofNanos(remainingNanos), movable.stream().map(ReportTransaction::toPurchase).toList(), fixed);
                Set<Long> eligible = input.candidates().stream().map(ReportCard::cardId).collect(Collectors.toSet());
                try {
                    var proposal = planner.runReportPurchases(planInput, committed, eligible,
                        evaluator.rulesByProduct());
                    if (proposal.result().success() && proposal.cardByPurchase().size() == movable.size()) {
                        Map<Long, Long> proposed = new LinkedHashMap<>(selected);
                        proposed.putAll(proposal.cardByPurchase());
                        AssignmentResult checked = evaluator.replay(input, proposed, AssignmentStatus.FEASIBLE);
                        if (checked.totalBenefit() > best.totalBenefit()) {
                            best = checked;
                            selected = proposed;
                        }
                    }
                } catch (RuntimeException | LinkageError ignored) {
                    // A/B remain valid monthly-replayed candidates when native solving fails.
                }
            }
            // The model omits some special rules; search only with full-month replay.
            for (ReportTransaction transaction : movable) {
                if (System.nanoTime() - started >= timeLimit.toNanos()) break;
                for (ReportCard card : input.candidates()) {
                    if (System.nanoTime() - started >= timeLimit.toNanos()) break;
                    if (selected.get(transaction.transactionId()) == card.cardId()) continue;
                    Map<Long, Long> trial = new LinkedHashMap<>(selected);
                    trial.put(transaction.transactionId(), card.cardId());
                    AssignmentResult evaluated = evaluator.replay(input, trial, AssignmentStatus.FEASIBLE);
                    if (evaluated.totalBenefit() > best.totalBenefit()) {
                        best = evaluated;
                        selected = trial;
                    }
                }
            }
            // Monthly caps can require exchanging two purchases at once.
            for (int first = 0; first < movable.size(); first++) {
                if (System.nanoTime() - started >= timeLimit.toNanos()) break;
                for (int second = first + 1; second < movable.size(); second++) {
                    if (System.nanoTime() - started >= timeLimit.toNanos()) break;
                    long leftId = movable.get(first).transactionId();
                    long rightId = movable.get(second).transactionId();
                    long leftCard = selected.get(leftId);
                    long rightCard = selected.get(rightId);
                    if (leftCard == rightCard) continue;
                    Map<Long, Long> trial = new LinkedHashMap<>(selected);
                    trial.put(leftId, rightCard);
                    trial.put(rightId, leftCard);
                    AssignmentResult evaluated = evaluator.replay(input, trial, AssignmentStatus.FEASIBLE);
                    if (evaluated.totalBenefit() > best.totalBenefit()) {
                        best = evaluated;
                        selected = trial;
                    }
                }
            }
            List<String> notes = new ArrayList<>(best.notes());
            notes.add("월 전체 혜택으로 재검산했습니다. 전체 최적성은 증명하지 않았습니다.");
            return AssignmentResult.of(AssignmentStatus.FEASIBLE, best.assignments(), best.confirmedOnly(), notes);
        } catch (RuntimeException | LinkageError exception) {
            return AssignmentResult.unavailable(AssignmentStatus.FAILED,
                List.of("재배분 계산을 완료하지 못했습니다."));
        }
    }

    private static AssignmentResult withLimitNote(ReportInput input, AssignmentResult result) {
        boolean same = result.assignments().stream().allMatch(assignment -> input.transactions().stream()
            .anyMatch(transaction -> transaction.transactionId() == assignment.transactionId()
                && transaction.actualCardId() == assignment.cardId()));
        List<String> notes = new ArrayList<>(result.notes());
        notes.add(same ? "시간 제한으로 실제 카드 배분을 유지했습니다. 전체 최적성은 증명하지 않았습니다."
            : "시간 제한 안에서 찾은 배분이며 전체 최적성은 증명하지 않았습니다.");
        return AssignmentResult.of(AssignmentStatus.FEASIBLE, result.assignments(), result.confirmedOnly(), notes);
    }

    private static Map<Long, Long> validHabit(ReportInput input, AssignmentResult habit) {
        if (habit == null || !habit.status().hasResult()
            || habit.assignments().size() != input.transactions().size()) return null;
        Map<Long, Long> byTransaction = new LinkedHashMap<>();
        for (TransactionAssignment assignment : habit.assignments()) {
            if (byTransaction.putIfAbsent(assignment.transactionId(), assignment.cardId()) != null) return null;
        }
        for (ReportTransaction transaction : input.transactions()) {
            Long cardId = byTransaction.get(transaction.transactionId());
            if (cardId == null || ((transaction.fixed() || !transaction.merchantIdentified())
                && cardId != transaction.actualCardId())
                || (!transaction.fixed() && transaction.merchantIdentified()
                    && input.candidates().stream().noneMatch(card -> card.cardId() == cardId))) return null;
        }
        return byTransaction;
    }
}
