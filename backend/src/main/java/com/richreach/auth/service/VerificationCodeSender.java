package com.richreach.auth.service;

/**
 * 인증번호를 사용자에게 보낸다. 메일 설정이 있으면 {@link SmtpVerificationCodeSender}, 없으면
 * {@link LoggingVerificationCodeSender}를 쓴다.
 */
public interface VerificationCodeSender {

    /**
     * @param loginId 받는 사람의 아이디(이메일)
     * @param code    6자리 인증번호
     */
    void send(String loginId, String code);

}
