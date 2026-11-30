package com.richreach.user.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/**
 * 이름 수정 요청. 검증 규칙은 회원가입과 같다.
 *
 * @param name 새 이름. 앞뒤 공백은 지우고 저장한다.
 */
public record UpdateNameRequest(
    @NotBlank(message = "이름을 입력해 주세요.")
    @Size(max = 100, message = "이름은 100자 이하여야 합니다.")
    String name) {

}
