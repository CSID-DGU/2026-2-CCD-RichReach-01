package com.richreach.report.dto;

import java.util.List;

/**
 * 리포트를 볼 수 있는 달.
 *
 * @param months       유효한 거래가 있는 달({@code yyyy-MM}). 최근 달부터이고 이번 달도 포함하며, 아직 오지 않은 달은 없다.
 * @param defaultMonth 처음 보여줄 달. 가장 최근의 지난달이고, 지난달이 없으면 이번 달이다. 거래가 없으면 {@code null}이다.
 */
public record ReportMonthsResponse(List<String> months, String defaultMonth) {

}
