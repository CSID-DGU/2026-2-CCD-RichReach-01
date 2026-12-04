package com.richreach.report.controller;

import com.richreach.global.response.ApiResponse;
import com.richreach.global.security.AuthenticatedUser;
import com.richreach.report.dto.MonthlyReportResponse;
import com.richreach.report.dto.ReportMonthsResponse;
import com.richreach.report.service.MonthlyReportService;
import lombok.RequiredArgsConstructor;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** 월간 리포트 API. 로그인이 필요하다. */
@RestController
@RequestMapping("/api/reports")
@RequiredArgsConstructor
public class ReportController {

    private final MonthlyReportService service;

    /** 리포트를 볼 수 있는 달과 처음 보여줄 달. */
    @GetMapping("/months")
    public ApiResponse<ReportMonthsResponse> months(@AuthenticationPrincipal AuthenticatedUser user) {
        return ApiResponse.ok(service.months(user.userId()));
    }

    /**
     * 그 달의 리포트. {@code month}가 없거나 형식이 틀리거나 아직 오지 않은 달이면 400({@code COMMON-400})이다. 그 달에 유효한
     * 거래가 없으면 {@code data}가 {@code null}이다.
     */
    @GetMapping
    public ApiResponse<MonthlyReportResponse> report(@AuthenticationPrincipal AuthenticatedUser user,
                                                     @RequestParam(required = false) String month) {
        return ApiResponse.ok(service.report(user.userId(), month).orElse(null));
    }

}
