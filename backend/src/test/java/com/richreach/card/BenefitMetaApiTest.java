package com.richreach.card;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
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
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

/** 혜택 데이터 기준일({@code GET /api/benefits/meta})을 보안 필터와 실제 MySQL로 확인한다. */
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
@SpringBootTest
@AutoConfigureMockMvc
class BenefitMetaApiTest {

    @DynamicPropertySource
    static void encryptionKey(DynamicPropertyRegistry registry) {
        byte[] key = new byte[32];
        new SecureRandom().nextBytes(key);
        registry.add("app.encryption.key", () -> Base64.getEncoder().encodeToString(key));
    }

    private static final String PREFIX = "test-meta-";

    @Autowired
    private MockMvc mockMvc;
    @Autowired
    private UserRepository users;
    @Autowired
    private RefreshTokenRepository refreshTokens;
    @Autowired
    private AuthTokenService authTokenService;
    @Autowired
    private JdbcTemplate jdbc;

    private String token;

    @BeforeEach
    void setUp() {
        User user = users.save(new User("benefitmeta@example.com", "hash", "김기준", "01097770000", "REAL",
            LocalDateTime.now()));
        token = authTokenService.issue(user.getId()).accessToken();
    }

    @AfterEach
    void cleanUp() {
        jdbc.update("delete from card_products where card_id like ?", PREFIX + "%");
        refreshTokens.deleteAll();
        users.deleteAll();
    }

    private void insertProduct(String id, String snapshotDate) {
        jdbc.update("""
            insert into card_products (issuer_code, issuer, card_id, card_name, card_type, card_status, product_class,
                recommendable, source_snapshot_date, source_text_sha256, review_status)
            values ('kb', '테스트카드사', ?, '기준일 테스트 상품', 'credit', 'listed', 'PAYMENT_CARD', true, ?, ?,
                'AUTO_EXTRACTED_NEEDS_REVIEW')
            """, PREFIX + id, snapshotDate, "0".repeat(64));
    }

    private ResultActions meta(String jwt) throws Exception {
        var request = get("/api/benefits/meta");
        return mockMvc.perform(jwt == null ? request : request.header("Authorization", "Bearer " + jwt));
    }

    @Test
    @DisplayName("카드 상품의 원문 저장일 중 가장 오래된 날짜를 준다")
    void returnsTheOldestSnapshotDate() throws Exception {
        insertProduct("a", "2026-10-20");
        insertProduct("b", "2020-01-02");
        insertProduct("c", "2026-11-27");

        meta(token).andExpect(status().isOk())
            .andExpect(jsonPath("$.data.sourceSnapshotDate").value("2020-01-02"));
    }

    @Test
    @DisplayName("카드 상품이 없으면 날짜가 null이다")
    void nullWithoutProducts() throws Exception {
        meta(token).andExpect(status().isOk())
            .andExpect(jsonPath("$.success").value(true))
            .andExpect(jsonPath("$.data.sourceSnapshotDate").doesNotExist());
    }

    @Test
    @DisplayName("로그인하지 않으면 401 AUTH-001이다")
    void requiresLogin() throws Exception {
        meta(null).andExpect(status().isUnauthorized()).andExpect(jsonPath("$.code").value("AUTH-001"));
    }

}
