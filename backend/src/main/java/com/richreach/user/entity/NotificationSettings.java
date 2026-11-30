package com.richreach.user.entity;

import com.richreach.global.entity.BaseEntity;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import lombok.AccessLevel;
import lombok.Getter;
import lombok.NoArgsConstructor;

/** 사용자 한 명의 알림 설정. */
@Entity
@Table(name = "user_notification_settings")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
public class NotificationSettings extends BaseEntity {

    @Id
    @Column(name = "user_id")
    private Long userId;

    @Column(name = "plan_change", nullable = false)
    private boolean planChange;

    @Column(name = "benefit_achieved", nullable = false)
    private boolean benefitAchieved;

    @Column(name = "limit_nearing", nullable = false)
    private boolean limitNearing;

    @Column(name = "sync_failed", nullable = false)
    private boolean syncFailed;

    public NotificationSettings(long userId) {
        this.userId = userId;
    }

    public void change(boolean planChange, boolean benefitAchieved, boolean limitNearing, boolean syncFailed) {
        this.planChange = planChange;
        this.benefitAchieved = benefitAchieved;
        this.limitNearing = limitNearing;
        this.syncFailed = syncFailed;
    }

}
