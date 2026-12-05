package com.richreach.report.calculation;

import com.richreach.benefit.dto.BenefitResult;
import com.richreach.benefit.service.BenefitCalculator;
import com.richreach.card.dto.CalculationRule;
import com.richreach.card.service.BenefitRuleQueryService;
import com.richreach.report.dto.AssignmentResult;
import com.richreach.report.dto.AssignmentStatus;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import com.richreach.report.dto.TransactionAssignment;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/** Replays one full-month assignment with one read of each card product's benefit rules. */
public final class MonthlyBenefitEvaluator {
    private final BenefitCalculator calculator;
    private final Map<Long, List<CalculationRule>> rulesByProduct = new HashMap<>();

    public MonthlyBenefitEvaluator(BenefitCalculator calculator, BenefitRuleQueryService ruleQuery,
                                   ReportInput input) {
        this.calculator = calculator;
        for (ReportCard card : input.cards()) {
            rulesByProduct.computeIfAbsent(card.cardProductId(), ruleQuery::findForCalculation);
        }
    }

    public BenefitResult calculateSingle(ReportCard card, ReportTransaction transaction) {
        return cardResults(card, List.of(transaction)).get(transaction.transactionId());
    }

    public Map<Long, List<CalculationRule>> rulesByProduct() {
        return Map.copyOf(rulesByProduct);
    }

    public AssignmentResult replay(ReportInput input, Map<Long, Long> selected, AssignmentStatus status) {
        Map<Long, ReportCard> cards = new HashMap<>();
        input.cards().forEach(card -> cards.put(card.cardId(), card));
        Map<Long, List<ReportTransaction>> byCard = new LinkedHashMap<>();
        for (ReportTransaction transaction : input.transactions()) {
            Long cardId = selected.get(transaction.transactionId());
            if (cardId == null || !cards.containsKey(cardId)) {
                throw new IllegalArgumentException("거래 배정에 없는 보유카드가 있습니다.");
            }
            byCard.computeIfAbsent(cardId, ignored -> new ArrayList<>()).add(transaction);
        }
        Map<Long, TransactionAssignment> byTransaction = new HashMap<>();
        Set<String> notes = new LinkedHashSet<>();
        boolean confirmedOnly = true;
        for (Map.Entry<Long, List<ReportTransaction>> group : byCard.entrySet()) {
            ReportCard card = cards.get(group.getKey());
            List<ReportTransaction> ordered = group.getValue().stream()
                .sorted(Comparator.comparing(ReportTransaction::approvedAt)
                    .thenComparingLong(ReportTransaction::transactionId)).toList();
            Map<Long, BenefitResult> calculated = cardResults(card, ordered);
            Map<String, Long> priorByRule = new HashMap<>();
            for (ReportTransaction transaction : ordered) {
                BenefitResult value = calculated.get(transaction.transactionId());
                if (value == null) {
                    throw new IllegalStateException("일부 거래의 혜택 계산 결과가 없습니다.");
                }
                confirmedOnly &= value.confirmedOnly();
                notes.addAll(value.notes());
                var flags = ReportBenefitDiagnostics.forPurchase(card, transaction, value,
                    rulesByProduct.get(card.cardProductId()), priorByRule);
                byTransaction.put(transaction.transactionId(), new TransactionAssignment(
                    transaction.transactionId(), card.cardId(), value.totalBenefit(),
                    value.benefitByRule(), flags.performanceBlocked(), flags.limitReached()));
                value.benefitByRule().forEach((id, amount) ->
                    priorByRule.merge(id, amount, Math::addExact));
            }
        }
        return AssignmentResult.of(status, input.transactions().stream()
            .map(transaction -> byTransaction.get(transaction.transactionId())).toList(),
            confirmedOnly, List.copyOf(notes));
    }

    private Map<Long, BenefitResult> cardResults(ReportCard card, List<ReportTransaction> ordered) {
        return calculator.calculatePurchases(card.cardProductId(),
            ordered.stream().map(ReportTransaction::toPurchase).toList(), card.previousMonthSpend(),
            rulesByProduct.get(card.cardProductId()));
    }
}
