package com.richreach.report.service;

import com.richreach.benefit.dto.BenefitResult;
import com.richreach.benefit.service.BenefitCalculator;
import com.richreach.report.dto.AssignmentResult;
import com.richreach.report.dto.AssignmentStatus;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import com.richreach.report.dto.TransactionAssignment;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * 실제 사용 기준 예상 혜택(A). 각 거래를 실제 결제한 카드에 두고, 카드별로 승인 순서대로 계산해 월 한도를 한 번만 쓴다. 거래 혜택
 * 계산과 같은 계산기를 쓴다. 전월실적 차단과 한도 도달 여부는 아직 판정하지 않아 {@code false}다.
 */
@Component
@RequiredArgsConstructor
public class ActualBenefitCalculator {

    private final BenefitCalculator calculator;

    @Transactional(readOnly = true)
    public AssignmentResult calculate(ReportInput input) {
        List<TransactionAssignment> assignments = new ArrayList<>();
        Set<String> notes = new LinkedHashSet<>();
        boolean confirmedOnly = true;
        for (ReportCard card : input.cards()) {
            List<ReportTransaction> own = input.transactions().stream()
                .filter(transaction -> transaction.actualCardId() == card.cardId()).toList();
            if (own.isEmpty()) {
                continue;
            }
            Map<Long, BenefitResult> results = calculator.calculatePurchases(card.cardProductId(),
                own.stream().map(ReportTransaction::toPurchase).toList(), card.previousMonthSpend());
            for (ReportTransaction transaction : own) {
                BenefitResult result = results.get(transaction.transactionId());
                long benefit = result == null ? 0 : result.totalBenefit();
                if (result != null) {
                    confirmedOnly &= result.confirmedOnly();
                    notes.addAll(result.notes());
                }
                assignments.add(new TransactionAssignment(transaction.transactionId(), card.cardId(), benefit,
                    result == null ? Map.of() : result.benefitByRule(), false, false));
            }
        }
        return AssignmentResult.of(AssignmentStatus.OPTIMAL, assignments, confirmedOnly, List.copyOf(notes));
    }

}
