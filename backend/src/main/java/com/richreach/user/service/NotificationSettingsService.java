package com.richreach.user.service;

import com.richreach.global.exception.BusinessException;
import com.richreach.global.exception.ErrorCode;
import com.richreach.user.dto.NotificationSettingsRequest;
import com.richreach.user.dto.NotificationSettingsResponse;
import com.richreach.user.entity.NotificationSettings;
import com.richreach.user.repository.NotificationSettingsRepository;
import com.richreach.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** 로그인한 사용자 본인의 알림 설정을 읽고 저장한다. 설정만 저장하며 알림을 보내지는 않는다. */
@Service
@RequiredArgsConstructor
public class NotificationSettingsService {

    private final NotificationSettingsRepository settings;
    private final UserRepository users;
    private final UserLockService userLock;

    @Transactional(readOnly = true)
    public NotificationSettingsResponse get(long userId) {
        requireUser(userId);
        return settings.findById(userId).map(NotificationSettingsResponse::from)
            .orElse(NotificationSettingsResponse.ALL_ON);
    }

    /** 삭제된 계정의 토큰이면 {@link UserLockService}의 규칙대로 {@code AUTH-005}(401)다. */
    @Transactional
    public NotificationSettingsResponse save(long userId, NotificationSettingsRequest request) {
        // 처음 저장하는 요청이 동시에 와도 한 행만 만들도록 사용자 행을 잠근다. 이 트랜잭션의 첫 조회여야 한다. 앞에 일반 조회가
        // 있으면 그때의 스냅샷(REPEATABLE READ)이 남아, 기다리는 동안 먼저 저장된 행을 보지 못하고 중복 키로 실패한다.
        userLock.lock(userId);
        NotificationSettings found = settings.findById(userId).orElseGet(() -> new NotificationSettings(userId));
        found.change(request.planChange(), request.benefitAchieved(), request.limitNearing(), request.syncFailed());
        return NotificationSettingsResponse.from(settings.save(found));
    }

    /** 탈퇴한 계정의 토큰이 아직 만료되지 않은 경우는 로그인하지 않은 것과 같게 본다. */
    private void requireUser(long userId) {
        if (!users.existsById(userId)) {
            throw new BusinessException(ErrorCode.UNAUTHORIZED);
        }
    }

}
