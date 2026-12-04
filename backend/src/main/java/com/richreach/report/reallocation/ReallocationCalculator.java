package com.richreach.report.reallocation;

import com.google.ortools.Loader;
import com.google.ortools.sat.BoolVar;
import com.google.ortools.sat.CpModel;
import com.google.ortools.sat.CpSolver;
import com.google.ortools.sat.CpSolverStatus;
import com.google.ortools.sat.LinearExpr;
import com.richreach.benefit.dto.BenefitResult;
import com.richreach.benefit.service.BenefitCalculator;
import com.richreach.report.dto.AssignmentResult;
import com.richreach.report.dto.AssignmentStatus;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import com.richreach.report.dto.TransactionAssignment;
import java.time.Duration;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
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

    public AssignmentResult calculate(ReportInput input, Duration timeLimit) {
        if (timeLimit == null || timeLimit.isZero() || timeLimit.isNegative()) {
            return AssignmentResult.unavailable(AssignmentStatus.FAILED, List.of("계산 시간 제한이 필요합니다."));
        }
        long started = System.nanoTime();
        Map<Long, ReportCard> cards = new LinkedHashMap<>();
        input.cards().forEach(card -> cards.put(card.cardId(), card));
        Map<Long, Long> selected = new LinkedHashMap<>();
        for (ReportTransaction transaction : input.transactions()) {
            selected.put(transaction.transactionId(), transaction.actualCardId());
        }
        if (input.transactions().isEmpty()) {
            return AssignmentResult.of(AssignmentStatus.OPTIMAL, List.of(), true, List.of());
        }
        try {
            AssignmentResult best = replay(input, cards, selected, AssignmentStatus.FEASIBLE);
            List<ReportTransaction> movable = input.transactions().stream()
                .filter(t -> !t.fixed() && t.merchantIdentified()).toList();
            if (movable.isEmpty()) {
                return replay(input, cards, selected, AssignmentStatus.OPTIMAL);
            }
            if (input.candidates().isEmpty()) {
                return AssignmentResult.unavailable(AssignmentStatus.NO_BASELINE,
                    List.of("재배분할 분석 대상 카드가 없습니다."));
            }
            if (input.candidates().size() == 1) {
                long onlyCardId = input.candidates().get(0).cardId();
                for (ReportTransaction transaction : movable) {
                    selected.put(transaction.transactionId(), onlyCardId);
                }
                return replay(input, cards, selected, AssignmentStatus.OPTIMAL);
            }

            // A cheap exact replay move comes first so native CP-SAT startup cannot
            // consume the entire request budget without improving the actual assignment.
            for (ReportTransaction transaction : movable) {
                if (System.nanoTime() - started >= timeLimit.toNanos()) break;
                for (ReportCard card : input.candidates()) {
                    if (System.nanoTime() - started >= timeLimit.toNanos()) break;
                    if (selected.get(transaction.transactionId()) == card.cardId()) continue;
                    Map<Long, Long> trial = new LinkedHashMap<>(selected);
                    trial.put(transaction.transactionId(), card.cardId());
                    AssignmentResult evaluated = replay(input, cards, trial, AssignmentStatus.FEASIBLE);
                    if (evaluated.totalBenefit() > best.totalBenefit()) {
                        best = evaluated;
                        selected = trial;
                    }
                }
            }

            if (System.nanoTime() - started >= timeLimit.toNanos()) {
                return withLimitNote(best);
            }
            Loader.loadNativeLibraries();
            CpModel model = new CpModel();
            Map<Long, Map<Long, BoolVar>> choice = new LinkedHashMap<>();
            List<BoolVar> variables = new ArrayList<>();
            List<Long> weights = new ArrayList<>();
            for (ReportTransaction transaction : movable) {
                Map<Long, BoolVar> options = new LinkedHashMap<>();
                for (ReportCard card : input.candidates()) {
                    BoolVar var = model.newBoolVar("t" + transaction.transactionId() + "c" + card.cardId());
                    options.put(card.cardId(), var);
                    BenefitResult one = calculator.calculatePurchases(card.cardProductId(),
                        List.of(transaction.toPurchase()), card.previousMonthSpend()).get(transaction.transactionId());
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
                return withLimitNote(best);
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
                AssignmentResult evaluated = replay(input, cards, proposed, AssignmentStatus.FEASIBLE);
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
                    AssignmentResult evaluated = replay(input, cards, trial, AssignmentStatus.FEASIBLE);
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

    private static AssignmentResult withLimitNote(AssignmentResult result) {
        List<String> notes = new ArrayList<>(result.notes());
        notes.add("시간 제한으로 실제 카드 배분을 유지했습니다. 전체 최적성은 증명하지 않았습니다.");
        return AssignmentResult.of(AssignmentStatus.FEASIBLE, result.assignments(), result.confirmedOnly(), notes);
    }

    private AssignmentResult replay(ReportInput input, Map<Long, ReportCard> cards,
                                    Map<Long, Long> selected, AssignmentStatus status) {
        Map<Long, List<ReportTransaction>> byCard = new LinkedHashMap<>();
        input.transactions().forEach(transaction -> byCard
            .computeIfAbsent(selected.get(transaction.transactionId()), ignored -> new ArrayList<>()).add(transaction));
        Map<Long, TransactionAssignment> byTransaction = new HashMap<>();
        Set<String> notes = new LinkedHashSet<>();
        boolean confirmedOnly = true;
        for (Map.Entry<Long, List<ReportTransaction>> group : byCard.entrySet()) {
            ReportCard card = cards.get(group.getKey());
            Map<Long, BenefitResult> calculated = calculator.calculatePurchases(card.cardProductId(),
                group.getValue().stream().map(ReportTransaction::toPurchase).toList(), card.previousMonthSpend());
            for (ReportTransaction transaction : group.getValue()) {
                BenefitResult value = calculated.get(transaction.transactionId());
                if (value == null) notes.add("일부 거래의 혜택 계산 결과가 없습니다.");
                else {
                    confirmedOnly &= value.confirmedOnly();
                    notes.addAll(value.notes());
                }
                byTransaction.put(transaction.transactionId(), new TransactionAssignment(
                    transaction.transactionId(), card.cardId(), value == null ? 0 : value.totalBenefit(),
                    value == null ? Map.of() : value.benefitByRule(), false, false));
            }
        }
        return AssignmentResult.of(status, input.transactions().stream()
            .map(transaction -> byTransaction.get(transaction.transactionId())).toList(),
            confirmedOnly, List.copyOf(notes));
    }
}
