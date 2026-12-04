package com.richreach.report.reallocation;

import com.google.ortools.Loader;
import com.google.ortools.sat.BoolVar;
import com.google.ortools.sat.CpModel;
import com.google.ortools.sat.CpSolver;
import com.google.ortools.sat.CpSolverStatus;
import com.google.ortools.sat.LinearExpr;
import com.richreach.benefit.dto.BenefitResult;
import com.richreach.benefit.service.BenefitCalculator;
import com.richreach.card.service.BenefitRuleQueryService;
import com.richreach.report.calculation.MonthlyBenefitEvaluator;
import com.richreach.report.dto.AssignmentResult;
import com.richreach.report.dto.AssignmentStatus;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import com.richreach.report.dto.TransactionAssignment;
import java.time.Duration;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;

/**
 * 거래 재배분 O. CP-SAT으로 건별 후보를 만들고, 월 한도가 적용된 원래 혜택 계산기로
 * 전체 배분을 재검산한다. CP-SAT의 건별 점수와 월 전체 혜택은 다를 수 있으므로
 * 여러 배분 중 선택한 결과는 FEASIBLE로만 표시한다.
 */
@Component
@RequiredArgsConstructor
public class ReallocationCalculator {

    private final BenefitCalculator calculator;
    private final BenefitRuleQueryService ruleQuery;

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

            // Reserve time for CP-SAT on small inputs; on large inputs return the best
            // monthly replay found within a bounded budget instead of starting native code.
            long searchSpace = (long) movable.size() * input.candidates().size();
            boolean largeThreeSecondRequest = searchSpace > 120 && timeLimit.compareTo(Duration.ofSeconds(3)) <= 0;
            long greedyBudget = largeThreeSecondRequest
                ? Math.min(timeLimit.toNanos() / 2, Duration.ofMillis(800).toNanos())
                : Math.min(timeLimit.toNanos() / 3, Duration.ofMillis(750).toNanos());
            for (ReportTransaction transaction : movable) {
                if (System.nanoTime() - started >= greedyBudget) break;
                for (ReportCard card : input.candidates()) {
                    if (System.nanoTime() - started >= greedyBudget) break;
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

            if (largeThreeSecondRequest) {
                List<String> notes = new ArrayList<>(best.notes());
                notes.add(sameActual(input, best)
                    ? "거래가 많아 제한된 탐색에서 추가 혜택을 확인하지 못했습니다. 전체 최적성은 증명하지 않았습니다."
                    : "거래가 많아 제한된 탐색에서 찾은 재배분 결과입니다. 전체 최적성은 증명하지 않았습니다.");
                return AssignmentResult.of(AssignmentStatus.FEASIBLE,
                    best.assignments(), best.confirmedOnly(), notes);
            }

            if (System.nanoTime() - started >= timeLimit.toNanos()) {
                return withLimitNote(input, best);
            }
            Loader.loadNativeLibraries();
            if (System.nanoTime() - started >= timeLimit.toNanos()) {
                return withLimitNote(input, best);
            }
            CpModel model = new CpModel();
            Map<Long, Map<Long, BoolVar>> choice = new LinkedHashMap<>();
            List<BoolVar> variables = new ArrayList<>();
            List<Long> weights = new ArrayList<>();
            for (ReportTransaction transaction : movable) {
                Map<Long, BoolVar> options = new LinkedHashMap<>();
                for (ReportCard card : input.candidates()) {
                    BoolVar var = model.newBoolVar("t" + transaction.transactionId() + "c" + card.cardId());
                    options.put(card.cardId(), var);
                    BenefitResult one = evaluator.calculateSingle(card, transaction);
                    if (one != null && one.totalBenefit() > 0) {
                        variables.add(var);
                        weights.add(one.totalBenefit());
                    }
                }
                model.addExactlyOne(options.values().toArray(BoolVar[]::new));
                choice.put(transaction.transactionId(), options);
            }
            if (!variables.isEmpty()) {
                model.maximize(LinearExpr.weightedSum(variables.toArray(BoolVar[]::new),
                    weights.stream().mapToLong(Long::longValue).toArray()));
            }
            double remainingSeconds = timeLimit.toNanos() / 1_000_000_000.0
                - (System.nanoTime() - started) / 1_000_000_000.0;
            if (remainingSeconds <= 0) {
                return withLimitNote(input, best);
            }
            CpSolver solver = new CpSolver();
            solver.getParameters().setMaxTimeInSeconds(remainingSeconds);
            solver.getParameters().setNumSearchWorkers(1);
            CpSolverStatus status = solver.solve(model);
            if (status == CpSolverStatus.OPTIMAL || status == CpSolverStatus.FEASIBLE) {
                Map<Long, Long> proposed = new LinkedHashMap<>(selected);
                for (ReportTransaction transaction : movable) {
                    for (Map.Entry<Long, BoolVar> option : choice.get(transaction.transactionId()).entrySet()) {
                        if (solver.value(option.getValue()) == 1) {
                            proposed.put(transaction.transactionId(), option.getKey());
                            break;
                        }
                    }
                }
                AssignmentResult evaluated = evaluator.replay(input, proposed, AssignmentStatus.FEASIBLE);
                if (evaluated.totalBenefit() > best.totalBenefit()) {
                    best = evaluated;
                    selected = proposed;
                }
            }
            // The independent proxy can lose against another allocation once monthly caps apply.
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
            List<String> notes = new ArrayList<>(best.notes());
            notes.add("월 전체 혜택으로 재검산했습니다. 전체 최적성은 증명하지 않았습니다.");
            return AssignmentResult.of(AssignmentStatus.FEASIBLE, best.assignments(), best.confirmedOnly(), notes);
        } catch (RuntimeException | LinkageError exception) {
            return AssignmentResult.unavailable(AssignmentStatus.FAILED,
                List.of("재배분 계산을 완료하지 못했습니다."));
        }
    }

    private static AssignmentResult withLimitNote(ReportInput input, AssignmentResult result) {
        List<String> notes = new ArrayList<>(result.notes());
        notes.add(sameActual(input, result)
            ? "시간 제한으로 실제 카드 배분을 유지했습니다. 전체 최적성은 증명하지 않았습니다."
            : "시간 제한 안에서 찾은 배분이며 전체 최적성은 증명하지 않았습니다.");
        return AssignmentResult.of(AssignmentStatus.FEASIBLE, result.assignments(), result.confirmedOnly(), notes);
    }

    private static boolean sameActual(ReportInput input, AssignmentResult result) {
        return result.assignments().stream().allMatch(assignment -> input.transactions().stream()
            .anyMatch(transaction -> transaction.transactionId() == assignment.transactionId()
                && transaction.actualCardId() == assignment.cardId()));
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
