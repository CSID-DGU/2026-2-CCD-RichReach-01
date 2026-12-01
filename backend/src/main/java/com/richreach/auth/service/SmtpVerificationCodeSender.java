package com.richreach.auth.service;

import java.time.Duration;
import java.util.concurrent.Executor;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.RejectedExecutionException;
import lombok.extern.slf4j.Slf4j;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

/**
 * 인증번호를 이메일로 보낸다.
 *
 * <ul>
 *   <li>인증번호를 저장한 트랜잭션이 <b>커밋된 뒤에</b> 보낸다. 롤백되면 보내지 않는다.</li>
 *   <li>별도 스레드에서 보낸다. 메일 서버가 느려도 요청과 DB 연결을 붙잡지 않고, 가입한 이메일만 응답이 늦어지지 않는다.</li>
 *   <li>보내지 못해도 요청은 성공이다. 사용자는 재전송 대기 시간이 지나면 다시 요청할 수 있다.</li>
 *   <li>인증번호와 이메일 전체 주소는 로그에 남기지 않는다.</li>
 * </ul>
 */
@Slf4j
public class SmtpVerificationCodeSender implements VerificationCodeSender, AutoCloseable {

    static final String SUBJECT = "[카드루트] 비밀번호 재설정 인증번호";

    private final JavaMailSender mailSender;
    private final String from;
    private final Duration codeTtl;
    private final Executor executor;

    public SmtpVerificationCodeSender(JavaMailSender mailSender, String from, Duration codeTtl, Executor executor) {
        this.mailSender = mailSender;
        this.from = from;
        this.codeTtl = codeTtl;
        this.executor = executor;
    }

    @Override
    public void send(String loginId, String code) {
        if (!TransactionSynchronizationManager.isSynchronizationActive()) {
            dispatch(loginId, code);
            return;
        }
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override
            public void afterCommit() {
                dispatch(loginId, code);
            }
        });
    }

    private void dispatch(String loginId, String code) {
        try {
            executor.execute(() -> deliver(loginId, code));
        } catch (RejectedExecutionException e) {
            log.warn("인증번호 메일 대기열이 가득 차 보내지 못했습니다. (받는 사람: {})", EmailMasker.mask(loginId));
        }
    }

    private void deliver(String loginId, String code) {
        SimpleMailMessage message = new SimpleMailMessage();
        message.setFrom(from);
        message.setTo(loginId);
        message.setSubject(SUBJECT);
        message.setText("""
            비밀번호 재설정 인증번호는 %s 입니다.
            %d분 안에 입력해 주세요.

            직접 요청하지 않았다면 이 메일을 무시해 주세요.
            """.formatted(code, codeTtl.toMinutes()));
        try {
            mailSender.send(message);
        } catch (RuntimeException e) {
            // 예외 메시지에 받는 주소가 들어갈 수 있어서 종류만 남긴다.
            log.warn("인증번호 메일을 보내지 못했습니다: type={}, 받는 사람={}", e.getClass().getSimpleName(),
                EmailMasker.mask(loginId));
        }
    }

    /** 서버를 끌 때 대기 중인 메일은 마저 보낸다. */
    @Override
    public void close() {
        if (executor instanceof ExecutorService service) {
            service.shutdown();
        }
    }

}
