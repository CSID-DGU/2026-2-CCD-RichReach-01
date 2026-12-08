package com.richreach.user.controller;

import com.richreach.global.response.ApiResponse;
import com.richreach.global.security.AuthenticatedUser;
import com.richreach.user.dto.NotificationSettingsRequest;
import com.richreach.user.dto.NotificationSettingsResponse;
import com.richreach.user.service.NotificationSettingsService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** 내 알림 설정 API. 로그인이 필요하다. */
@RestController
@RequestMapping("/api/users/me/notification-settings")
@RequiredArgsConstructor
public class NotificationSettingsController {

    private final NotificationSettingsService service;

    /** 저장한 적이 없으면 모두 켜짐이다. */
    @GetMapping
    public ApiResponse<NotificationSettingsResponse> get(@AuthenticationPrincipal AuthenticatedUser user) {
        return ApiResponse.ok(service.get(user.userId()));
    }

    /** 네 항목 전체를 저장한다. 항목이 빠지면 400({@code COMMON-400})이다. */
    @PutMapping
    public ApiResponse<NotificationSettingsResponse> save(@AuthenticationPrincipal AuthenticatedUser user,
                                                          @Valid @RequestBody NotificationSettingsRequest request) {
        return ApiResponse.ok(service.save(user.userId(), request));
    }

}
