package com.richreach.user.dto;

import com.richreach.user.entity.NotificationSettings;

/**
 * 알림 설정. 항목 이름은 앱의 알림 종류와 같다.
 *
 * @param planChange      플랜 변경 알림
 * @param benefitAchieved 혜택 달성률 알림
 * @param limitNearing    혜택 한도 임박
 * @param syncFailed      거래 동기화 실패
 */
public record NotificationSettingsResponse(boolean planChange, boolean benefitAchieved, boolean limitNearing,
                                           boolean syncFailed) {

    /** 저장한 적이 없는 사용자의 값. 앱과 같이 모두 켜짐이다. */
    public static final NotificationSettingsResponse ALL_ON = new NotificationSettingsResponse(true, true, true, true);

    public static NotificationSettingsResponse from(NotificationSettings settings) {
        return new NotificationSettingsResponse(settings.isPlanChange(), settings.isBenefitAchieved(),
            settings.isLimitNearing(), settings.isSyncFailed());
    }

}
