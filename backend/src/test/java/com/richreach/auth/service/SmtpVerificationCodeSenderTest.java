package com.richreach.auth.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;

import java.time.Duration;
import java.util.concurrent.Executor;
import java.util.concurrent.RejectedExecutionException;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.mail.MailSendException;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

class SmtpVerificationCodeSenderTest {

    private final JavaMailSender mail = mock(JavaMailSender.class);

    private SmtpVerificationCodeSender sender(Executor executor) {
        return new SmtpVerificationCodeSender(mail, "team@example.com", Duration.ofMinutes(3), executor);
    }

    @AfterEach
    void clearSynchronization() {
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.clearSynchronization();
        }
    }

    @Test
    @DisplayName("받는 사람, 발신 계정, 인증번호와 유효 시간을 담은 메일을 보낸다")
    void sendsTheCode() {
        sender(Runnable::run).send("user@example.com", "123456");

        ArgumentCaptor<SimpleMailMessage> message = ArgumentCaptor.forClass(SimpleMailMessage.class);
        verify(mail).send(message.capture());
        assertThat(message.getValue().getTo()).containsExactly("user@example.com");
        assertThat(message.getValue().getFrom()).isEqualTo("team@example.com");
        assertThat(message.getValue().getSubject()).isEqualTo(SmtpVerificationCodeSender.SUBJECT);
        assertThat(message.getValue().getText()).contains("123456").contains("3분");
    }

    @Test
    @DisplayName("트랜잭션 안에서는 커밋된 뒤에만 보낸다")
    void sendsOnlyAfterCommit() {
        TransactionSynchronizationManager.initSynchronization();

        sender(Runnable::run).send("user@example.com", "123456");
        verify(mail, never()).send(any(SimpleMailMessage.class));

        TransactionSynchronizationManager.getSynchronizations().forEach(TransactionSynchronization::afterCommit);
        verify(mail).send(any(SimpleMailMessage.class));
    }

    @Test
    @DisplayName("메일 서버가 실패하거나 대기열이 가득 차도 요청에는 오류를 올리지 않는다")
    void swallowsDeliveryFailures() {
        doThrow(new MailSendException("user@example.com 거절")).when(mail).send(any(SimpleMailMessage.class));

        assertThatCode(() -> sender(Runnable::run).send("user@example.com", "123456")).doesNotThrowAnyException();
        assertThatCode(() -> sender(task -> {
            throw new RejectedExecutionException();
        }).send("user@example.com", "123456")).doesNotThrowAnyException();
    }

}
