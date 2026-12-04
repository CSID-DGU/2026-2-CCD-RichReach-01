package com.richreach.report.dto;

/** 거래를 카드에 배정한 계산의 상태. */
public enum AssignmentStatus {

    /** 계산을 마쳤고 가장 좋은 배정임이 확인되었다. 실제 사용(A)처럼 최적화가 없는 계산의 성공도 이 값이다. */
    OPTIMAL,
    /** 시간 제한 안에서 실행 가능한 배정을 찾았지만 가장 좋은지는 확인하지 못했다. */
    FEASIBLE,
    /** 계산하지 못했다. */
    FAILED,
    /** 비교 기준(서비스 사용 전 거래 등)이 부족하다. */
    NO_BASELINE;

    /** 배정과 혜택이 있는 상태인지. */
    public boolean hasResult() {
        return this == OPTIMAL || this == FEASIBLE;
    }

}
