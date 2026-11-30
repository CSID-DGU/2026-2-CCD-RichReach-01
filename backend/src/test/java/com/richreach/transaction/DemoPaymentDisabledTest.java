package com.richreach.transaction;

import static org.assertj.core.api.Assertions.assertThat;

import com.richreach.TestcontainersConfiguration;
import com.richreach.transaction.controller.DemoPaymentController;
import com.richreach.transaction.service.DemoPaymentService;
import java.security.SecureRandom;
import java.util.Base64;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.ApplicationContext;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

/** 설정을 켜지 않은 서버에는 시연용 결제 API가 만들어지지 않는다. */
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
@SpringBootTest
class DemoPaymentDisabledTest {

    @DynamicPropertySource
    static void encryptionKey(DynamicPropertyRegistry registry) {
        byte[] key = new byte[32];
        new SecureRandom().nextBytes(key);
        registry.add("app.encryption.key", () -> Base64.getEncoder().encodeToString(key));
    }

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName("기본 설정에서는 시연용 결제 컨트롤러와 서비스가 없다")
    void isOffByDefault() {
        assertThat(context.getBeanNamesForType(DemoPaymentController.class)).isEmpty();
        assertThat(context.getBeanNamesForType(DemoPaymentService.class)).isEmpty();
    }

}
