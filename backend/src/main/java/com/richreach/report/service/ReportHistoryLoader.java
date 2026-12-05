package com.richreach.report.service;

import com.richreach.report.dto.ReportInput;
import com.richreach.report.habit.HabitHistory;
import com.richreach.report.habit.HabitTransaction;
import com.richreach.transaction.service.TransactionBenefitService;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Builds the pre-join card-choice baseline without changing the target month's transactions. */
@Service
@RequiredArgsConstructor
public class ReportHistoryLoader {
    private final TransactionBenefitService purchases;

    @Transactional(readOnly = true)
    public HabitHistory load(ReportInput input, LocalDateTime joinedAt) {
        List<HabitTransaction> history = new ArrayList<>();
        Set<Long> targetIds = new HashSet<>();
        input.transactions().forEach(t -> targetIds.add(t.transactionId()));
        YearMonth first = YearMonth.from(joinedAt.minusMonths(3));
        YearMonth last = YearMonth.from(joinedAt);
        for (var card : input.cards()) {
            for (YearMonth month = first; !month.isAfter(last); month = month.plusMonths(1)) {
                purchases.cardPurchases(input.userId(), card.cardId(), month).stream()
                    .filter(p -> p.amount() > 0 && p.merchantIdentified()
                        && !targetIds.contains(p.id())
                        && !p.approvedAt().isBefore(joinedAt.minusMonths(3))
                        && p.approvedAt().isBefore(joinedAt))
                    .forEach(p -> history.add(new HabitTransaction(p.id(), p.approvedAt(), p.category(),
                        p.amount(), card.cardId())));
            }
        }
        // Historical ownership is not stored. This is a current-connected-card simulation.
        Set<Long> available = new HashSet<>();
        input.candidates().forEach(card -> available.add(card.cardId()));
        Map<Long, Set<Long>> byTransaction = new HashMap<>();
        input.transactions().forEach(t -> byTransaction.put(t.transactionId(), available));
        return new HabitHistory(joinedAt, history, byTransaction);
    }
}
