package com.richreach.global.event;

import java.time.YearMonth;

/**
 * 사용자의 분석 대상 카드 선택이 바뀌었다는 알림. 카드 도메인이 월간 플랜 도메인을 직접 알지 않고, 플랜 쪽이 이 알림을 받아 남은
 * 기간의 플랜을 다시 계산한다.
 *
 * @param userId 선택을 바꾼 사용자
 * @param month  선택을 바꾼 달
 */
public record CardSelectionChangedEvent(long userId, YearMonth month) {

}
