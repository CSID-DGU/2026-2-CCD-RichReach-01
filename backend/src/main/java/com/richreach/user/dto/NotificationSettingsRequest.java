package com.richreach.user.dto;

import jakarta.validation.constraints.NotNull;

/** 알림 설정 저장 요청. 네 항목을 모두 보낸다. */
public record NotificationSettingsRequest(
    @NotNull Boolean planChange,
    @NotNull Boolean benefitAchieved,
    @NotNull Boolean limitNearing,
    @NotNull Boolean syncFailed) {

}
