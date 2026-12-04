package com.richreach.report.dto;

import java.util.List;

/**
 * 한 방식(A, O, B)으로 한 달 거래를 배정한 결과.
 *
 * @param status        계산 상태
 * @param assignments   거래별 배정. 결과가 없는 상태면 비어 있다.
 * @param totalBenefit  혜택 합계(원). 결과가 없는 상태면 {@code null}이다. (계산 불가는 0원이 아니다)
 * @param confirmedOnly 사람이 원문과 대조해 확인한 규칙만 썼는지
 * @param notes         계산에서 빼거나 단순화한 내용, 또는 계산하지 못한 이유
 */
public record AssignmentResult(AssignmentStatus status, List<TransactionAssignment> assignments, Long totalBenefit,
                               boolean confirmedOnly, List<String> notes) {

    public AssignmentResult {
        assignments = List.copyOf(assignments);
        notes = List.copyOf(notes);
        if (status.hasResult()) {
            if (totalBenefit == null || totalBenefit != sum(assignments)) {
                throw new IllegalArgumentException("혜택 합계가 거래별 혜택의 합과 같아야 합니다.");
            }
        } else if (totalBenefit != null || !assignments.isEmpty()) {
            throw new IllegalArgumentException("결과가 없는 상태에는 배정과 합계를 담지 않습니다.");
        }
    }

    /** 배정 결과. 합계는 거래별 혜택으로 만든다. */
    public static AssignmentResult of(AssignmentStatus status, List<TransactionAssignment> assignments,
                                      boolean confirmedOnly, List<String> notes) {
        return new AssignmentResult(status, assignments, sum(assignments), confirmedOnly, notes);
    }

    /** 결과가 없는 상태({@code FAILED}, {@code NO_BASELINE}). */
    public static AssignmentResult unavailable(AssignmentStatus status, List<String> notes) {
        return new AssignmentResult(status, List.of(), null, true, notes);
    }

    private static long sum(List<TransactionAssignment> assignments) {
        return assignments.stream().mapToLong(TransactionAssignment::benefit).reduce(0L, Math::addExact);
    }

}
