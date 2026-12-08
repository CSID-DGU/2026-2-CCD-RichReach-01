package com.richreach.report.habit;

import com.richreach.global.category.SpendingCategory;
import java.time.LocalDateTime;

/** A purchase made before the user joined the service, used only to rank habitual card choices. */
public record HabitTransaction(long transactionId, LocalDateTime approvedAt, SpendingCategory category,
                               long netAmount, long cardId) {
}
