package com.richreach.user.service;

import com.richreach.global.exception.BusinessException;
import com.richreach.global.exception.ErrorCode;
import com.richreach.user.dto.ProfileResponse;
import com.richreach.user.entity.User;
import com.richreach.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** 로그인한 사용자 본인의 정보를 읽고 이름을 고친다. 이름과 연락처는 개인정보라서 로그에 남기지 않는다. */
@Service
@RequiredArgsConstructor
public class UserProfileService {

    private final UserRepository users;

    @Transactional(readOnly = true)
    public ProfileResponse get(long userId) {
        return ProfileResponse.from(find(userId));
    }

    @Transactional
    public ProfileResponse rename(long userId, String name) {
        User user = find(userId);
        user.rename(name.strip());
        return ProfileResponse.from(user);
    }

    /** 탈퇴한 계정의 토큰이 아직 만료되지 않은 경우는 로그인하지 않은 것과 같게 본다. */
    private User find(long userId) {
        return users.findById(userId).orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED));
    }

}
