package com.richreach.auth.config;

import static org.assertj.core.api.Assertions.assertThat;

import com.richreach.auth.service.LoggingVerificationCodeSender;
import com.richreach.auth.service.SmtpVerificationCodeSender;
import com.richreach.auth.service.VerificationCodeSender;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.context.annotation.Configuration;

class VerificationSenderConfigTest {

    @Configuration
    @EnableConfigurationProperties(PasswordResetProperties.class)
    static class ResetProperties {

    }

    private final ApplicationContextRunner runner = new ApplicationContextRunner()
        .withUserConfiguration(ResetProperties.class, VerificationSenderConfig.class);

    @Test
    @DisplayName("메일 계정이나 비밀번호가 없으면 개발용 발송기를 쓴다")
    void loggingSenderWithoutAnAccount() {
        runner.run(context -> assertThat(context.getBean(VerificationCodeSender.class))
            .isInstanceOf(LoggingVerificationCodeSender.class));
        runner.withPropertyValues("app.auth.mail.username=team@example.com", "app.auth.mail.password=   ")
            .run(context -> assertThat(context.getBean(VerificationCodeSender.class))
                .isInstanceOf(LoggingVerificationCodeSender.class));
    }

    @Test
    @DisplayName("계정과 비밀번호가 있으면 이메일로 보낸다")
    void smtpSenderWithAnAccount() {
        runner.withPropertyValues("app.auth.mail.username=team@example.com", "app.auth.mail.password=abcd efgh")
            .run(context -> assertThat(context.getBean(VerificationCodeSender.class))
                .isInstanceOf(SmtpVerificationCodeSender.class));
    }

    @Test
    @DisplayName("암호화(STARTTLS)를 강제하고 시간 제한을 두며, 설정 문자열에 비밀번호를 남기지 않는다")
    void secureMailSettings() {
        VerificationMailProperties properties =
            new VerificationMailProperties("smtp.gmail.com", 587, " team@example.com ", "abcd efgh ijkl mnop");

        var mail = VerificationSenderConfig.mailSender(properties);

        assertThat(mail.getUsername()).isEqualTo("team@example.com");
        assertThat(mail.getPassword()).isEqualTo("abcdefghijklmnop");
        assertThat(mail.getJavaMailProperties())
            .containsEntry("mail.smtp.starttls.required", "true")
            .containsEntry("mail.smtp.connectiontimeout", "5000")
            .containsEntry("mail.smtp.timeout", "5000");
        assertThat(properties.toString()).doesNotContain("abcd").doesNotContain("team@");
    }

    @Test
    @DisplayName("Gmail이 아닌 서버의 비밀번호는 공백까지 그대로 쓴다")
    void keepsSpacesForOtherServers() {
        var properties = new VerificationMailProperties("smtp.example.com", 587, "team@example.com", "ab cd");

        assertThat(VerificationSenderConfig.mailSender(properties).getPassword()).isEqualTo("ab cd");
    }

}
