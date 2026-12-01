package com.richreach.auth.config;

import com.richreach.auth.service.LoggingVerificationCodeSender;
import com.richreach.auth.service.SmtpVerificationCodeSender;
import com.richreach.auth.service.VerificationCodeSender;
import java.util.Properties;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import lombok.extern.slf4j.Slf4j;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.mail.javamail.JavaMailSenderImpl;

/**
 * 인증번호 발송기를 고른다. 메일 계정 설정이 있으면 이메일로 보내고, 없으면 개발용 발송기를 쓴다.
 *
 * <p>메일 객체와 실행기는 빈으로 등록하지 않는다. 빈이면 메일 서버 상태가 {@code /actuator/health}에 들어가 메일 장애로 서버가
 * 비정상 판정을 받고, 실행기는 Spring의 기본 실행기 설정에 영향을 준다.
 */
@Slf4j
@Configuration
@EnableConfigurationProperties(VerificationMailProperties.class)
public class VerificationSenderConfig {

    private static final String TIMEOUT_MILLIS = "5000";
    private static final int MAIL_QUEUE_CAPACITY = 20;

    @Bean
    public VerificationCodeSender verificationCodeSender(VerificationMailProperties mail,
                                                         PasswordResetProperties reset) {
        if (!mail.enabled()) {
            return new LoggingVerificationCodeSender(reset);
        }
        log.info("인증번호를 이메일로 보냅니다.");
        return new SmtpVerificationCodeSender(mailSender(mail), mail.username(), reset.codeTtl(), mailExecutor());
    }

    static JavaMailSenderImpl mailSender(VerificationMailProperties mail) {
        JavaMailSenderImpl sender = new JavaMailSenderImpl();
        sender.setHost(mail.host());
        sender.setPort(mail.port());
        sender.setUsername(mail.username());
        sender.setPassword(mail.password());
        sender.setDefaultEncoding("UTF-8");
        Properties properties = sender.getJavaMailProperties();
        properties.setProperty("mail.smtp.auth", "true");
        // 암호화되지 않은 연결로는 계정 비밀번호와 인증번호를 보내지 않는다.
        properties.setProperty("mail.smtp.starttls.enable", "true");
        properties.setProperty("mail.smtp.starttls.required", "true");
        properties.setProperty("mail.smtp.ssl.checkserveridentity", "true");
        properties.setProperty("mail.smtp.connectiontimeout", TIMEOUT_MILLIS);
        properties.setProperty("mail.smtp.timeout", TIMEOUT_MILLIS);
        properties.setProperty("mail.smtp.writetimeout", TIMEOUT_MILLIS);
        return sender;
    }

    private static ExecutorService mailExecutor() {
        // 대기열이 길면 인증번호(유효 3분)가 만료된 뒤에 도착할 수 있어 짧게 둔다. 넘치면 보내지 않고 경고를 남긴다.
        ThreadPoolExecutor executor = new ThreadPoolExecutor(2, 2, 60, TimeUnit.SECONDS,
            new ArrayBlockingQueue<>(MAIL_QUEUE_CAPACITY), runnable -> new Thread(runnable, "verification-mail"));
        executor.allowCoreThreadTimeOut(true);
        return executor;
    }

}
