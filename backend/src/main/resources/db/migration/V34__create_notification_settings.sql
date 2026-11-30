-- 사용자의 알림 설정(#389). 사용자당 한 행이고, 저장한 적이 없는 사용자는 행이 없으며 앱 기본값(모두 켜짐)으로 본다.
-- 설정만 저장한다. 푸시 발송은 아직 없다.
CREATE TABLE user_notification_settings (
    user_id          BIGINT   NOT NULL,
    plan_change      BOOLEAN  NOT NULL COMMENT '플랜 변경 알림',
    benefit_achieved BOOLEAN  NOT NULL COMMENT '혜택 달성률 알림',
    limit_nearing    BOOLEAN  NOT NULL COMMENT '혜택 한도 임박',
    sync_failed      BOOLEAN  NOT NULL COMMENT '거래 동기화 실패',
    created_at       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id),
    CONSTRAINT fk_user_notification_settings_user
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
