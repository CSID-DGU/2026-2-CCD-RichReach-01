package com.richreach.user.dto;

import com.richreach.user.entity.User;

/**
 * 내 정보. 비밀번호 해시 등 그 밖의 값은 내려주지 않는다.
 *
 * @param name        이름
 * @param email       로그인 이메일
 * @param phoneNumber 휴대폰 번호(숫자만)
 */
public record ProfileResponse(String name, String email, String phoneNumber) {

    public static ProfileResponse from(User user) {
        return new ProfileResponse(user.getName(), user.getEmail(), user.getPhone());
    }

}
