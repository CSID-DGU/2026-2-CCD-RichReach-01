package com.richreach.user;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.richreach.TestcontainersConfiguration;
import com.richreach.auth.repository.RefreshTokenRepository;
import com.richreach.auth.service.AuthTokenService;
import com.richreach.user.entity.User;
import com.richreach.user.repository.UserRepository;
import java.security.SecureRandom;
import java.time.LocalDateTime;
import java.util.Base64;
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

/** 내 정보 조회와 이름 수정({@code /api/users/me})을 보안 필터와 실제 MySQL로 확인한다. */
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
@SpringBootTest
@AutoConfigureMockMvc
class UserProfileApiTest {

    @DynamicPropertySource
    static void encryptionKey(DynamicPropertyRegistry registry) {
        byte[] key = new byte[32];
        new SecureRandom().nextBytes(key);
        registry.add("app.encryption.key", () -> Base64.getEncoder().encodeToString(key));
    }

    private static final AtomicInteger SEQUENCE = new AtomicInteger();

    @Autowired
    private MockMvc mockMvc;
    @Autowired
    private UserRepository users;
    @Autowired
    private RefreshTokenRepository refreshTokens;
    @Autowired
    private AuthTokenService authTokenService;

    private User user;
    private String token;

    @BeforeEach
    void setUp() {
        user = newUser("김리치");
        token = authTokenService.issue(user.getId()).accessToken();
    }

    @AfterEach
    void cleanUp() {
        refreshTokens.deleteAll();
        users.deleteAll();
    }

    private User newUser(String name) {
        int n = SEQUENCE.incrementAndGet();
        return users.save(new User("profile" + n + "@example.com", "hash", name, "010%08d".formatted(8000000 + n),
            "REAL", LocalDateTime.now()));
    }

    private ResultActions me(String jwt) throws Exception {
        var request = get("/api/users/me");
        return mockMvc.perform(jwt == null ? request : request.header("Authorization", "Bearer " + jwt));
    }

    private ResultActions rename(String jwt, String body) throws Exception {
        var request = patch("/api/users/me").contentType(MediaType.APPLICATION_JSON).content(body);
        return mockMvc.perform(jwt == null ? request : request.header("Authorization", "Bearer " + jwt));
    }

    private String nameOf(User target) {
        return users.findById(target.getId()).orElseThrow().getName();
    }

    @Test
    @DisplayName("내 이름, 이메일, 휴대폰 번호만 돌려준다")
    void returnsMyProfile() throws Exception {
        me(token).andExpect(status().isOk())
            .andExpect(jsonPath("$.data.name").value("김리치"))
            .andExpect(jsonPath("$.data.email").value(user.getEmail()))
            .andExpect(jsonPath("$.data.phoneNumber").value(user.getPhone()))
            .andExpect(jsonPath("$.data.length()").value(3));
    }

    @Test
    @DisplayName("이름을 고치면 앞뒤 공백을 지워 저장하고, 다른 사용자는 바뀌지 않는다")
    void renamesOnlyMe() throws Exception {
        User other = newUser("박다른");

        rename(token, "{\"name\": \"  새이름  \", \"email\": \"changed@example.com\"}").andExpect(status().isOk())
            .andExpect(jsonPath("$.data.name").value("새이름"))
            .andExpect(jsonPath("$.data.email").value(user.getEmail()));

        assertThat(nameOf(user)).isEqualTo("새이름");
        assertThat(nameOf(other)).isEqualTo("박다른");
        me(token).andExpect(jsonPath("$.data.name").value("새이름"));
    }

    @Test
    @DisplayName("빈 이름과 100자를 넘는 이름은 400이고 바뀌지 않는다")
    void rejectsABadName() throws Exception {
        rename(token, "{\"name\": \"   \"}").andExpect(status().isBadRequest())
            .andExpect(jsonPath("$.code").value("COMMON-400"));
        rename(token, "{}").andExpect(status().isBadRequest());
        rename(token, "{\"name\": \"" + "가".repeat(101) + "\"}").andExpect(status().isBadRequest());

        assertThat(nameOf(user)).isEqualTo("김리치");
    }

    @Test
    @DisplayName("로그인하지 않았거나 삭제된 계정의 토큰이면 401 AUTH-001이다")
    void requiresAnExistingLogin() throws Exception {
        me(null).andExpect(status().isUnauthorized()).andExpect(jsonPath("$.code").value("AUTH-001"));
        rename(null, "{\"name\": \"새이름\"}").andExpect(status().isUnauthorized());

        refreshTokens.deleteAll();
        users.deleteById(user.getId());
        me(token).andExpect(status().isUnauthorized()).andExpect(jsonPath("$.code").value("AUTH-001"));
    }

}
