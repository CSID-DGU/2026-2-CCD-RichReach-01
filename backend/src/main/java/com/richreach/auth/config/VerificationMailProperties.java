package com.richreach.auth.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * 인증번호 메일 설정 ({@code app.auth.mail.*}). 계정과 비밀번호가 모두 있어야 메일을 보낸다.
 *
 * @param host     SMTP 서버
 * @param port     SMTP 포트(STARTTLS)
 * @param username 발신 계정
 * @param password 발신 계정의 앱 비밀번호. 로그에 남기지 않는다.
 */
@ConfigurationProperties("app.auth.mail")
public record VerificationMailProperties(
    @DefaultValue("smtp.gmail.com") String host,
    @DefaultValue("587") int port,
    @DefaultValue("") String username,
    @DefaultValue("") String password) {

    private static final String GMAIL_HOST = "smtp.gmail.com";

    public VerificationMailProperties {
        username = username.strip();
        // Gmail은 앱 비밀번호를 네 글자씩 띄어서 보여주므로 공백을 지운다. 다른 서버의 비밀번호는 공백도 값이라 그대로 둔다.
        if (GMAIL_HOST.equalsIgnoreCase(host.strip())) {
            password = password.replaceAll("\\s", "");
        }
    }

    public boolean enabled() {
        return !username.isEmpty() && !password.isBlank();
    }

    /** 레코드 기본 문자열은 비밀번호까지 담으므로 가린다. */
    @Override
    public String toString() {
        return "VerificationMailProperties[host=" + host + ", port=" + port + ", enabled=" + enabled() + "]";
    }

}
