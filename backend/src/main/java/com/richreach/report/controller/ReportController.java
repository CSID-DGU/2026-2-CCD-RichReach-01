package com.richreach.report.controller;

import com.richreach.global.response.ApiResponse;
import com.richreach.global.security.AuthenticatedUser;
import com.richreach.report.dto.MonthlyReportResponse;
import com.richreach.report.dto.ReportMonthsResponse;
import com.richreach.report.service.MonthlyReportService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.RequiredArgsConstructor;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** 월간 리포트 API. 로그인이 필요하다. */
@Tag(name = "리포트", description = "월간 리포트(REPORT-01~03). 로그인이 필요하다.")
@RestController
@RequestMapping("/api/reports")
@RequiredArgsConstructor
public class ReportController {

    private final MonthlyReportService service;

    /** 리포트를 볼 수 있는 달과 처음 보여줄 달. */
    @Operation(summary = "리포트를 볼 수 있는 달 목록",
        description = "유효한 거래가 있는 달(yyyy-MM)을 최근 달부터 돌려준다. 이번 달도 포함하고 가입 월(KST) 직전 달부터만 담는다. "
            + "defaultMonth는 처음 보여줄 달로, 가장 최근의 지난달이고 지난달이 없으면 이번 달이다. 거래가 없으면 null이다.")
    @GetMapping("/months")
    public ApiResponse<ReportMonthsResponse> months(@AuthenticationPrincipal AuthenticatedUser user) {
        return ApiResponse.ok(service.months(user.userId()));
    }

    /**
     * 그 달의 리포트. {@code month}가 없거나 형식이 틀리거나 아직 오지 않은 달이면 400({@code COMMON-400})이다. 그 달에 유효한
     * 거래가 없으면 {@code data}가 {@code null}이다.
     */
    @Operation(summary = "그 달의 월간 리포트",
        description = "요약(REPORT-01), 재배분·과거 비교(REPORT-03), 놓친 혜택(REPORT-02)을 한 번에 돌려준다. "
            + "month가 없거나 형식이 틀리거나 아직 오지 않은 달이면 400(COMMON-400)이다. 유효한 거래가 없거나 달 목록에 없는 달"
            + "(가입 월 직전 달보다 이전)이면 data가 null이다. 혜택이 null이면 '계산할 수 없음'이고 0원과 다르다.")
    @GetMapping
    public ApiResponse<MonthlyReportResponse> report(
        @AuthenticationPrincipal AuthenticatedUser user,
        @Parameter(description = "리포트 달(yyyy-MM)", example = "2026-11", required = true)
        @RequestParam(required = false) String month) {
        return ApiResponse.ok(service.report(user.userId(), month).orElse(null));
    }

}
