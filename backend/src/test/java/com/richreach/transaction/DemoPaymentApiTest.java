package com.richreach.transaction;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.richreach.TestcontainersConfiguration;
import com.richreach.auth.repository.RefreshTokenRepository;
import com.richreach.auth.service.AuthTokenService;
import com.richreach.card.dto.CollectedCard;
import com.richreach.card.repository.OwnedCardRepository;
import com.richreach.card.service.OwnedCardService;
import com.richreach.codef.entity.CardCompany;
import com.richreach.codef.entity.CodefConnection;
import com.richreach.codef.entity.CodefOrgAccount;
import com.richreach.codef.repository.CodefConnectionRepository;
import com.richreach.codef.repository.CodefOrgAccountRepository;
import com.richreach.global.event.TransactionsChangedEvent;
import com.richreach.transaction.entity.CardTransaction;
import com.richreach.transaction.repository.CardTransactionRepository;
import com.richreach.user.entity.User;
import com.richreach.user.repository.UserRepository;
import java.security.SecureRandom;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.util.Base64;
import java.util.List;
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
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.event.ApplicationEvents;
import org.springframework.test.context.event.RecordApplicationEvents;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

/** 시연용 결제 API를 켠 서버에서 저장, 분류, 입력 검증, 사용자 격리를 실제 MySQL로 확인한다. */
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
@SpringBootTest(properties = "richreach.demo-payment.enabled=true")
@AutoConfigureMockMvc
@RecordApplicationEvents
class DemoPaymentApiTest {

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
    private CardTransactionRepository transactions;
    @Autowired
    private OwnedCardService ownedCardService;
    @Autowired
    private OwnedCardRepository ownedCards;
    @Autowired
    private UserRepository users;
    @Autowired
    private CodefConnectionRepository connections;
    @Autowired
    private CodefOrgAccountRepository orgAccounts;
    @Autowired
    private RefreshTokenRepository refreshTokens;
    @Autowired
    private AuthTokenService authTokenService;
    @Autowired
    private JdbcTemplate jdbc;
    @Autowired
    private ApplicationEvents events;

    private User user;
    private String token;
    private long card;

    @BeforeEach
    void setUp() {
        user = newUser();
        token = authTokenService.issue(user.getId()).accessToken();
        card = newCard(user, "시연 카드A");
    }

    @AfterEach
    void cleanUp() {
        jdbc.update("delete from card_transactions");
        jdbc.update("delete from user_cards");
        SelectedCards.cleanUp(jdbc);
        orgAccounts.deleteAll();
        connections.deleteAll();
        refreshTokens.deleteAll();
        users.deleteAll();
    }

    private User newUser() {
        int n = SEQUENCE.incrementAndGet();
        return users.save(new User("demopay" + n + "@example.com", "hash", "김시연", "010%08d".formatted(7000000 + n),
            "REAL", LocalDateTime.now()));
    }

    private long newCard(User owner, String cardName) {
        LocalDateTime now = LocalDateTime.now().withNano(0);
        CodefConnection connection = connections.save(
            new CodefConnection(owner, "test-connected-id-" + owner.getId(), "DEMO", now, now, now, now));
        CodefOrgAccount account = orgAccounts.save(CodefOrgAccount.connected(connection, "0301", now));
        ownedCardService.saveSynced(owner.getId(), account.getId(), CardCompany.KB,
            List.of(new CollectedCard(cardName, "1111", "check")));
        long cardId = ownedCards.findByOrgAccountId(account.getId()).get(0).getId();
        SelectedCards.select(jdbc, cardId);
        return cardId;
    }

    private ResultActions pay(String jwt, String body) throws Exception {
        var request = post("/api/transactions/demo").contentType(MediaType.APPLICATION_JSON).content(body);
        return mockMvc.perform(jwt == null ? request : request.header("Authorization", "Bearer " + jwt));
    }

    private static String body(long cardId, long amount, String extra) {
        return "{\"cardId\":%d,\"merchantName\":\"스타벅스\",\"amount\":%d%s}".formatted(cardId, amount, extra);
    }

    @Test
    @DisplayName("시연 결제를 DEMO- 승인번호의 거래로 저장하고 거래 상세와 같은 모양으로 돌려준다")
    void savesADemoPayment() throws Exception {
        pay(token, body(card, 5800, ",\"category\":\"CAFE\",\"approvedAt\":\"2026-11-30T14:20:00\""))
            .andExpect(status().isOk())
            .andExpect(jsonPath("$.data.cardId").value(card))
            .andExpect(jsonPath("$.data.merchantName").value("스타벅스"))
            .andExpect(jsonPath("$.data.netAmount").value(5800))
            .andExpect(jsonPath("$.data.category").value("CAFE"))
            .andExpect(jsonPath("$.data.approvedAt").value("2026-11-30T14:20:00"))
            .andExpect(jsonPath("$.data.status").value("APPROVED"));

        List<CardTransaction> saved = transactions.findByUserId(user.getId());
        assertThat(saved).hasSize(1);
        assertThat(saved.get(0).getApprovalNo()).startsWith("DEMO-");
    }

    @Test
    @DisplayName("같은 내용을 두 번 결제하면 거래가 두 건이고, 업종과 시각이 없으면 가맹점명 분류와 지금 시각을 쓴다")
    void everyPaymentIsANewTransaction() throws Exception {
        pay(token, body(card, 5800, "")).andExpect(status().isOk())
            .andExpect(jsonPath("$.data.category").value("CAFE"))
            .andExpect(jsonPath("$.data.approvedAt").isNotEmpty());
        pay(token, body(card, 5800, "")).andExpect(status().isOk());

        assertThat(transactions.findByUserId(user.getId())).hasSize(2);
    }

    @Test
    @DisplayName("남의 카드, 0 이하 금액, 틀린 업종, 빈 가맹점명은 400이고 저장하지 않는다")
    void rejectsBadRequests() throws Exception {
        User other = newUser();
        long othersCard = newCard(other, "시연 카드B");

        pay(token, body(othersCard, 5800, "")).andExpect(status().isBadRequest())
            .andExpect(jsonPath("$.code").value("COMMON-400"));
        pay(token, body(card, 0, "")).andExpect(status().isBadRequest());
        pay(token, body(card, -100, "")).andExpect(status().isBadRequest());
        pay(token, body(card, 5800, ",\"category\":\"GAMBLING\"")).andExpect(status().isBadRequest());
        pay(token, "{\"cardId\":%d,\"merchantName\":\" \",\"amount\":100}".formatted(card))
            .andExpect(status().isBadRequest());

        assertThat(transactions.findByUserId(user.getId())).isEmpty();
        assertThat(transactions.findByUserId(other.getId())).isEmpty();
    }

    @Test
    @DisplayName("저장하면 결제한 달의 거래 변경 이벤트를 발행해 플랜 재계산을 알린다")
    void publishesTheTransactionsChangedEvent() throws Exception {
        pay(token, body(card, 5800, ",\"approvedAt\":\"2026-11-30T14:20:00\"")).andExpect(status().isOk());

        assertThat(events.stream(TransactionsChangedEvent.class)).containsExactly(new TransactionsChangedEvent(
            user.getId(), YearMonth.of(2026, 11), TransactionsChangedEvent.Reason.SYNCED));
    }

    @Test
    @DisplayName("로그인하지 않으면 401이다")
    void requiresLogin() throws Exception {
        pay(null, body(card, 5800, "")).andExpect(status().isUnauthorized());
    }

}
