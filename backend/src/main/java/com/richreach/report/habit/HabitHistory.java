package com.richreach.report.habit;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;

/**
 * The backend supplies up to three months of pre-join transactions and the cards available at
 * each report purchase. Availability is explicit because current card selection does not prove
 * that a card was available when an older purchase was approved.
 */
public record HabitHistory(LocalDateTime joinedAt, List<HabitTransaction> transactions,
                           Map<Long, Set<Long>> availableCardIdsByTransaction) {
    public HabitHistory {
        transactions = transactions == null ? List.of() : List.copyOf(transactions);
        availableCardIdsByTransaction = availableCardIdsByTransaction == null ? Map.of()
            : availableCardIdsByTransaction.entrySet().stream().collect(Collectors.toUnmodifiableMap(
                Map.Entry::getKey, entry -> Set.copyOf(entry.getValue())));
    }
}
