package com.richreach.user;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.richreach.TestcontainersConfiguration;
import com.richreach.auth.repository.RefreshTokenRepository;
import com.richreach.auth.service.AuthTokenService;
import com.richreach.user.entity.User;
import com.richreach.user.repository.NotificationSettingsRepository;
import com.richreach.user.repository.UserRepository;
import java.security.SecureRandom;
import java.time.LocalDateTime;
import java.util.Base64;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.transaction.support.TransactionTemplate;

/** 알림 설정 조회·저장을 보안 필터와 실제 MySQL(V34)로 확인한다. */
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
@SpringBootTest
@AutoConfigureMockMvc
class NotificationSettingsApiTest {

    @DynamicPropertySource
    static void encryptionKey(DynamicPropertyRegistry registry) {
        byte[] key = new byte[32];
        new SecureRandom().nextBytes(key);
        registry.add("app.encryption.key", () -> Base64.getEncoder().encodeToString(key));
    }

    private static final AtomicInteger SEQUENCE = new AtomicInteger();
    private static final String URL = "/api/users/me/notification-settings";
    private static final String MIXED =
        "{\"planChange\":false,\"benefitAchieved\":true,\"limitNearing\":false,\"syncFailed\":true}";

    @Autowired
    private MockMvc mockMvc;
    @Autowired
    private UserRepository users;
    @Autowired
    private NotificationSettingsRepository settings;
    @Autowired
    private RefreshTokenRepository refreshTokens;
    @Autowired
    private AuthTokenService authTokenService;
    @Autowired
    private TransactionTemplate transaction;

    private User user;
    private String token;

    @BeforeEach
    void setUp() {
        user = newUser();
        token = authTokenService.issue(user.getId()).accessToken();
    }

    @AfterEach
    void cleanUp() {
        refreshTokens.deleteAll();
        users.deleteAll();
    }

    private User newUser() {
        int n = SEQUENCE.incrementAndGet();
        return users.save(new User("notify" + n + "@example.com", "hash", "김알림", "010%08d".formatted(9000000 + n),
            "REAL", LocalDateTime.now()));
    }

    private ResultActions read(String jwt) throws Exception {
        var request = get(URL);
        return mockMvc.perform(jwt == null ? request : request.header("Authorization", "Bearer " + jwt));
    }

    private ResultActions save(String jwt, String body) throws Exception {
        var request = put(URL).contentType(MediaType.APPLICATION_JSON).content(body);
        return mockMvc.perform(jwt == null ? request : request.header("Authorization", "Bearer " + jwt));
    }

    @Test
    @DisplayName("저장한 적이 없으면 모두 켜짐이고, 조회만으로는 행이 생기지 않는다")
    void allOnByDefault() throws Exception {
        read(token).andExpect(status().isOk())
            .andExpect(jsonPath("$.data.planChange").value(true))
            .andExpect(jsonPath("$.data.benefitAchieved").value(true))
            .andExpect(jsonPath("$.data.limitNearing").value(true))
            .andExpect(jsonPath("$.data.syncFailed").value(true));

        assertThat(settings.count()).isZero();
    }

    @Test
    @DisplayName("저장하면 내 설정만 바뀌고, 다시 저장하면 같은 행을 고친다")
    void savesOnlyMine() throws Exception {
        User other = newUser();

        save(token, MIXED).andExpect(status().isOk()).andExpect(jsonPath("$.data.planChange").value(false));
        read(token).andExpect(jsonPath("$.data.planChange").value(false))
            .andExpect(jsonPath("$.data.benefitAchieved").value(true))
            .andExpect(jsonPath("$.data.limitNearing").value(false))
            .andExpect(jsonPath("$.data.syncFailed").value(true));
        read(authTokenService.issue(other.getId()).accessToken())
            .andExpect(jsonPath("$.data.planChange").value(true));

        save(token, MIXED.replace("\"planChange\":false", "\"planChange\":true")).andExpect(status().isOk());
        read(token).andExpect(jsonPath("$.data.planChange").value(true));
        assertThat(settings.count()).isEqualTo(1);
    }

    @Test
    @DisplayName("처음 저장하는 요청 두 개가 겹쳐도 둘 다 성공하고 한 행만 남는다")
    void concurrentFirstSavesBothSucceed() throws Exception {
        CountDownLatch locked = new CountDownLatch(1);
        CountDownLatch release = new CountDownLatch(1);
        ExecutorService pool = Executors.newFixedThreadPool(3);
        try {
            // 사용자 행을 먼저 잠가서 두 요청이 모두 잠금 앞에서 기다리게 만든다.
            Future<?> holder = pool.submit(() -> transaction.executeWithoutResult(status -> {
                users.findByIdForUpdate(user.getId());
                locked.countDown();
                try {
                    release.await(10, TimeUnit.SECONDS);
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                }
            }));
            assertThat(locked.await(5, TimeUnit.SECONDS)).isTrue();

            Future<Integer> first = pool.submit(() -> save(token, MIXED).andReturn().getResponse().getStatus());
            Future<Integer> second = pool.submit(() -> save(token, MIXED).andReturn().getResponse().getStatus());
            Thread.sleep(1_000);
            release.countDown();
            holder.get(10, TimeUnit.SECONDS);

            assertThat(List.of(first.get(10, TimeUnit.SECONDS), second.get(10, TimeUnit.SECONDS)))
                .containsExactly(200, 200);
            assertThat(settings.count()).isEqualTo(1);
        } finally {
            release.countDown();
            pool.shutdownNow();
        }
    }

    @Test
    @DisplayName("항목이 빠지면 400이고 저장하지 않는다")
    void rejectsAMissingItem() throws Exception {
        save(token, "{\"planChange\":false}").andExpect(status().isBadRequest())
            .andExpect(jsonPath("$.code").value("COMMON-400"));

        assertThat(settings.count()).isZero();
    }

    @Test
    @DisplayName("사용자를 삭제하면 설정도 지워지고, 남은 토큰과 비로그인은 401이다")
    void removedWithTheUser() throws Exception {
        save(token, MIXED).andExpect(status().isOk());
        read(null).andExpect(status().isUnauthorized()).andExpect(jsonPath("$.code").value("AUTH-001"));
        save(null, MIXED).andExpect(status().isUnauthorized());

        refreshTokens.deleteAll();
        users.deleteById(user.getId());

        assertThat(settings.count()).isZero();
        read(token).andExpect(status().isUnauthorized());
        save(token, MIXED).andExpect(status().isUnauthorized()).andExpect(jsonPath("$.code").value("AUTH-005"));
    }

}
