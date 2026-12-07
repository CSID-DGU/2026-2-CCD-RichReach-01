package com.richreach.report;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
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
import com.richreach.global.category.SpendingCategory;
import com.richreach.plan.entity.MonthlyPlan;
import com.richreach.plan.entity.PlanStrategy;
import com.richreach.plan.entity.SpendingProfile;
import com.richreach.plan.repository.MonthlyPlanRepository;
import com.richreach.plan.repository.SpendingProfileRepository;
import com.richreach.transaction.SelectedCards;
import com.richreach.transaction.dto.CollectedTransaction;
import com.richreach.transaction.service.TransactionStoreService;
import com.richreach.user.entity.User;
import com.richreach.user.repository.UserRepository;
import java.security.SecureRandom;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.LocalDate;
import java.time.YearMonth;
import java.time.ZoneId;
import java.util.Base64;
import java.util.List;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.context.annotation.Primary;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

/** 리포트 달 목록과 월간 요약을 보안 필터와 실제 MySQL로 확인한다. */
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
@SpringBootTest
@AutoConfigureMockMvc
class ReportApiTest {

    @DynamicPropertySource
    static void encryptionKey(DynamicPropertyRegistry registry) {
        byte[] key = new byte[32];
        new SecureRandom().nextBytes(key);
        registry.add("app.encryption.key", () -> Base64.getEncoder().encodeToString(key));
    }

    private static final Clock CLOCK = Clock.fixed(Instant.parse("2026-12-10T03:00:00Z"), ZoneId.of("Asia/Seoul"));
    private static final AtomicInteger SEQUENCE = new AtomicInteger();

    @TestConfiguration
    static class FixedClockConfig {

        @Bean
        @Primary
        Clock fixedClock() {
            return CLOCK;
        }

    }

    @Autowired
    private MockMvc mockMvc;
    @Autowired
    private TransactionStoreService store;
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
    private MonthlyPlanRepository plans;
    @Autowired
    private SpendingProfileRepository profiles;

    private User user;
    private String token;
    private long strong;
    private long weak;

    @BeforeEach
    void setUp() {
        user = newUser();
        token = authTokenService.issue(user.getId()).accessToken();
        List<Long> cards = newCards(user, 2);
        strong = cards.get(0);
        weak = cards.get(1);
        // strong: 카페 10%(월 한도 1,500원), weak: 카페 1%
        select(strong, 10, 1_500);
        select(weak, 1, 100_000);
    }

    @AfterEach
    void cleanUp() {
        jdbc.update("delete from card_transactions");
        jdbc.update("delete from monthly_plans");
        jdbc.update("delete from spending_profiles");
        jdbc.update("delete from user_cards");
        jdbc.update("delete from benefit_rules where source_benefit_id like 'report-rule-%'");
        SelectedCards.cleanUp(jdbc);
        orgAccounts.deleteAll();
        connections.deleteAll();
        refreshTokens.deleteAll();
        users.deleteAll();
    }

    private User newUser() {
        int n = SEQUENCE.incrementAndGet();
        User saved = users.save(new User("reportapi" + n + "@example.com", "hash", "김리포트", "010%08d".formatted(5000000 + n),
            "REAL", LocalDateTime.now(CLOCK)));
        // createdAt은 JPA 감사로 실제 실행 시각이 들어가므로, 가입 월 기준 테스트가 실행 날짜에 흔들리지 않게 고정 시계에 맞춘다
        jdbc.update("update users set created_at = ? where id = ?", LocalDateTime.now(CLOCK), saved.getId());
        return saved;
    }

    private List<Long> newCards(User owner, int count) {
        LocalDateTime now = LocalDateTime.now(CLOCK).withNano(0);
        CodefConnection connection = connections.save(
            new CodefConnection(owner, "test-connected-id-" + owner.getId(), "DEMO", now, now, now, now));
        CodefOrgAccount account = CodefOrgAccount.connected(connection, "0301", now);
        account.recordCollectedRange(LocalDate.of(2026, 9, 1), LocalDate.of(2026, 12, 31), null);
        account = orgAccounts.save(account);
        List<CollectedCard> collected = new java.util.ArrayList<>();
        for (int i = 0; i < count; i++) {
            collected.add(new CollectedCard("리포트 API 카드" + i, "888800001111%04d".formatted(i), "check"));
        }
        ownedCardService.saveSynced(owner.getId(), account.getId(), CardCompany.KB, collected);
        return ownedCards.findByOrgAccountId(account.getId()).stream().map(card -> card.getId()).sorted().toList();
    }

    private void select(long card, double rate, long monthlyLimit) {
        SelectedCards.select(jdbc, card);
        long productId = jdbc.queryForObject("select card_product_id from user_cards where id = ?", Long.class, card);
        jdbc.update("INSERT INTO benefit_rules (card_product_id, source_benefit_id, benefit_type, category, "
                + "category_name, merchants, target_raw, rate_percent, monthly_limit, monthly_limit_unit, "
                + "monthly_limit_status, review_status, rule_engine_ready, source_scope_id, extraction_method) "
                + "VALUES (?, ?, 'DISCOUNT', 'CAFE', '카페', NULL, '카페 전 가맹점', ?, ?, 'KRW', 'LIMITED', "
                + "'SNAPSHOT_FIELDS_REVIEWED', true, 'scope-report', 'TABLE')", productId,
            "report-rule-" + SEQUENCE.incrementAndGet(), rate, monthlyLimit);
    }

    /** 업종과 상관없이 모든 소비에 적용되는 승인된 기본 규칙을 그 카드 상품에 더한다. */
    private void addBaseRuleForAllMerchants(long card, double rate) {
        long productId = jdbc.queryForObject("select card_product_id from user_cards where id = ?", Long.class, card);
        jdbc.update("INSERT INTO benefit_rules (card_product_id, source_benefit_id, benefit_type, category, "
                + "category_name, merchants, target_raw, rate_percent, monthly_limit, monthly_limit_unit, "
                + "monthly_limit_status, review_status, rule_engine_ready, source_scope_id, extraction_method) "
                + "VALUES (?, ?, 'DISCOUNT', 'ALL_MERCHANTS', '전 가맹점', NULL, '국내외 전 가맹점', ?, 1000000, 'KRW', "
                + "'LIMITED', 'SNAPSHOT_FIELDS_REVIEWED', true, 'scope-report', 'TABLE')", productId,
            "report-rule-" + SEQUENCE.incrementAndGet(), rate);
    }

    private void save(long card, LocalDateTime at, long amount, long canceled) {
        save(card, at, amount, canceled, SpendingCategory.CAFE);
    }

    private void save(long card, LocalDateTime at, long amount, long canceled, SpendingCategory category) {
        store.saveCollected(user.getId(), card, List.of(new CollectedTransaction("AP-RA-" + SEQUENCE.incrementAndGet(),
            at, "스타벅스", amount, canceled, 0, false, category.name())));
    }

    private ResultActions api(String jwt, String url) throws Exception {
        return mockMvc.perform(jwt == null ? get(url) : get(url).header("Authorization", "Bearer " + jwt));
    }

    @Test
    @DisplayName("실제 카드 기준 혜택과 같은 거래의 재배분을 계산한다")
    void summarizesTheActualBenefit() throws Exception {
        save(strong, LocalDateTime.of(2026, 11, 3, 9, 0), 10_000, 0);
        save(strong, LocalDateTime.of(2026, 11, 4, 9, 0), 10_000, 0);
        save(weak, LocalDateTime.of(2026, 11, 5, 9, 0), 30_000, 10_000);

        String body = api(token, "/api/reports?month=2026-11").andExpect(status().isOk())
            .andExpect(jsonPath("$.data.month").value("2026-11"))
            .andExpect(jsonPath("$.data.inProgress").value(false))
            .andExpect(jsonPath("$.data.aggregatedAt").isNotEmpty())
            .andExpect(jsonPath("$.data.dataStatus.totalCount").value(3))
            .andExpect(jsonPath("$.data.dataStatus.calculatedCount").value(3))
            // 1,000 + 500(한도) + 200
            .andExpect(jsonPath("$.data.summary.receivedBenefit").value(1_700))
            // 그 달 플랜이 없으면 예상 혜택은 null이고, 재배분 혜택(O)은 comparison에만 있다.
            .andExpect(jsonPath("$.data.summary.expectedBenefit").doesNotExist())
            .andExpect(jsonPath("$.data.comparison.reallocatedBenefit").value(1_700))
            .andExpect(jsonPath("$.data.comparison.mode").value("PRE_JOIN"))
            .andExpect(jsonPath("$.data.comparison.basis").value("ACTUAL"))
            .andExpect(jsonPath("$.data.comparison.improvementRate").doesNotExist())
            .andExpect(jsonPath("$.data.missedBenefit.amount").value(0))
            .andExpect(jsonPath("$.data.summary.bestCard.cardId").value(strong))
            .andExpect(jsonPath("$.data.summary.bestCard.benefit").value(1_500))
            .andExpect(jsonPath("$.data.summary.bestCategory.category").value("CAFE"))
            .andExpect(jsonPath("$.data.summary.cards[1].cardId").value(weak))
            .andExpect(jsonPath("$.data.summary.cards[1].spendAmount").value(20_000))
            .andExpect(jsonPath("$.data.summary.categories[0].transactionCount").value(3))
            .andExpect(jsonPath("$.data.summary.nextMonthAdjustments").isEmpty())
            .andReturn().getResponse().getContentAsString();

        // 거래 요약(모든 카드)의 그달 예상 혜택과 같아야 한다.
        String summary = api(token, "/api/transactions/summary?month=2026-11&cardScope=ALL").andReturn()
            .getResponse().getContentAsString();
        assertThat(JsonPath.<Integer>read(summary, "$.data.benefitAmount"))
            .isEqualTo(JsonPath.<Integer>read(body, "$.data.summary.receivedBenefit"));
    }

    @Test
    @DisplayName("예상 혜택은 그 달 플랜의 마지막 버전 값이고, 재배분 혜택(O)과 따로 온다")
    void expectedBenefitIsThePlanBenefit() throws Exception {
        save(weak, LocalDateTime.of(2026, 11, 17, 9, 0), 20_000, 0);
        SpendingProfile profile = profiles.save(SpendingProfile.create(user.getId(), YearMonth.of(2026, 11),
            LocalDate.of(2026, 10, 1), LocalDate.of(2026, 10, 31)));
        plans.save(MonthlyPlan.create(user.getId(), profile.getId(), YearMonth.of(2026, 11), PlanStrategy.CP_SAT, 1,
            100_000, 1_000));
        plans.save(MonthlyPlan.create(user.getId(), profile.getId(), YearMonth.of(2026, 11), PlanStrategy.CP_SAT, 2,
            100_000, 4_321));
        long planCount = plans.count();

        api(token, "/api/reports?month=2026-11")
            .andExpect(jsonPath("$.data.summary.expectedBenefit").value(4_321))
            .andExpect(jsonPath("$.data.comparison.reallocatedBenefit").value(1_500));
        assertThat(plans.count()).isEqualTo(planCount); // 리포트는 플랜을 만들거나 바꾸지 않는다
    }

    @Test
    @DisplayName("가맹점을 확인하지 못한 거래는 빼고 나머지로 비교한다")
    void comparesConfirmedTransactionsAndExcludesUnidentifiedOnes() throws Exception {
        save(weak, LocalDateTime.of(2026, 11, 17, 9, 0), 20_000, 0);
        save(weak, LocalDateTime.of(2026, 11, 18, 9, 0), 50_000, 0, SpendingCategory.ETC);

        api(token, "/api/reports?month=2026-11")
            .andExpect(jsonPath("$.data.dataStatus.totalCount").value(2))
            .andExpect(jsonPath("$.data.dataStatus.calculatedCount").value(1))
            .andExpect(jsonPath("$.data.dataStatus.unidentifiedCount").value(1))
            .andExpect(jsonPath("$.data.dataStatus.unidentifiedAmount").value(50_000))
            .andExpect(jsonPath("$.data.summary.receivedBenefit").value(200))
            // 확인된 거래(20,000원)만 비교한다. 미확인 거래는 실제 카드에 고정되고 혜택 0이다.
            .andExpect(jsonPath("$.data.comparison.actualBenefit").value(200))
            .andExpect(jsonPath("$.data.comparison.reallocatedBenefit").value(1_500))
            .andExpect(jsonPath("$.data.comparison.additionalBenefit").value(1_300))
            .andExpect(jsonPath("$.data.missedBenefit.amount").value(1_300))
            .andExpect(jsonPath("$.data.missedBenefit.comparedTransactionCount").value(1))
            .andExpect(jsonPath("$.data.missedBenefit.transactions.length()").value(1))
            .andExpect(jsonPath("$.data.comparison.categories.length()").value(1))
            .andExpect(jsonPath("$.data.comparison.categories[0].category").value("CAFE"));
    }

    @Test
    @DisplayName("거래가 전부 가맹점 미확인인 카드는 혜택은 계산 불가이고, 전 가맹점 기본 적립은 추정으로 내려 준다")
    void estimatesTheBaseBenefitForACardWhoseTransactionsAreAllUnidentified() throws Exception {
        addBaseRuleForAllMerchants(weak, 0.2);
        save(weak, LocalDateTime.of(2026, 11, 17, 9, 0), 8_100, 0, SpendingCategory.ETC);

        api(token, "/api/reports?month=2026-11")
            .andExpect(jsonPath("$.data.summary.receivedBenefit").doesNotExist())
            .andExpect(jsonPath("$.data.summary.cards[0].cardId").value(weak))
            .andExpect(jsonPath("$.data.summary.cards[0].benefit").doesNotExist())
            .andExpect(jsonPath("$.data.summary.cards[0].estimatedBenefit").value(16)) // 8,100원 x 0.2%
            .andExpect(jsonPath("$.data.dataStatus.unidentifiedCount").value(1))
            .andExpect(jsonPath("$.data.dataStatus.unidentifiedEstimatedBenefit").value(16));
    }

    @Test
    @DisplayName("미확인 거래의 추정은 확인된 거래의 받은 혜택에 더해지지 않는다")
    void theEstimateIsNotAddedToTheReceivedBenefit() throws Exception {
        addBaseRuleForAllMerchants(weak, 0.2);
        save(weak, LocalDateTime.of(2026, 11, 17, 9, 0), 20_000, 0);                          // 확인된 카페
        save(weak, LocalDateTime.of(2026, 11, 18, 9, 0), 5_000, 0, SpendingCategory.ETC);     // 미확인

        api(token, "/api/reports?month=2026-11")
            // 확인된 20,000원: 카페 1% 200원 + 전 가맹점 0.2% 40원
            .andExpect(jsonPath("$.data.summary.receivedBenefit").value(240))
            .andExpect(jsonPath("$.data.summary.cards[0].benefit").value(240))
            // 미확인 5,000원: 전 가맹점 0.2%만 적용되어 10원
            .andExpect(jsonPath("$.data.summary.cards[0].estimatedBenefit").value(10))
            .andExpect(jsonPath("$.data.dataStatus.unidentifiedEstimatedBenefit").value(10));
    }

    @Test
    @DisplayName("미확인 거래가 없으면 추정은 없다")
    void hasNoEstimateWithoutUnidentifiedTransactions() throws Exception {
        addBaseRuleForAllMerchants(weak, 0.2);
        save(weak, LocalDateTime.of(2026, 11, 17, 9, 0), 20_000, 0);

        api(token, "/api/reports?month=2026-11")
            .andExpect(jsonPath("$.data.summary.cards[0].estimatedBenefit").doesNotExist())
            .andExpect(jsonPath("$.data.dataStatus.unidentifiedEstimatedBenefit").doesNotExist());
    }

    @Test
    @DisplayName("확인된 거래가 하나도 없으면 비교는 계산 불가다")
    void doesNotCompareWhenEveryTransactionIsUnidentified() throws Exception {
        save(weak, LocalDateTime.of(2026, 11, 17, 9, 0), 20_000, 0, SpendingCategory.ETC);

        api(token, "/api/reports?month=2026-11")
            .andExpect(jsonPath("$.data.dataStatus.calculatedCount").value(0))
            .andExpect(jsonPath("$.data.dataStatus.unidentifiedCount").value(1))
            .andExpect(jsonPath("$.data.dataStatus.unidentifiedAmount").value(20_000))
            .andExpect(jsonPath("$.data.summary.receivedBenefit").doesNotExist())
            .andExpect(jsonPath("$.data.comparison.additionalBenefit").doesNotExist())
            .andExpect(jsonPath("$.data.missedBenefit.amount").doesNotExist());
    }

    @Test
    void partialCollectionKeepsSummaryButHidesComparisons() throws Exception {
        CodefOrgAccount account = orgAccounts.findActiveByUserId(user.getId()).get(0);
        account.recordCollectedRange(LocalDate.of(2026, 11, 15), LocalDate.of(2026, 11, 30), null);
        orgAccounts.save(account);
        save(weak, LocalDateTime.of(2026, 11, 17, 9, 0), 20_000, 0);
        api(token, "/api/reports?month=2026-11")
            .andExpect(jsonPath("$.data.dataStatus.collectionIncomplete").value(true))
            .andExpect(jsonPath("$.data.dataStatus.collectionState").value("PARTIAL"))
            .andExpect(jsonPath("$.data.summary.receivedBenefit").value(200))
            .andExpect(jsonPath("$.data.summary.expectedBenefit").doesNotExist())
            .andExpect(jsonPath("$.data.comparison.additionalBenefit").doesNotExist())
            .andExpect(jsonPath("$.data.missedBenefit.amount").doesNotExist());
    }

    @Test
    void failedCollectionIsDistinctFromPartialAndComplete() throws Exception {
        CodefOrgAccount account = orgAccounts.findActiveByUserId(user.getId()).get(0);
        account.recordCollectedRange(null, null, null);
        account.recordSyncError("SYNC_FAILED");
        orgAccounts.save(account);
        save(weak, LocalDateTime.of(2026, 11, 17, 9, 0), 20_000, 0);
        api(token, "/api/reports?month=2026-11")
            .andExpect(jsonPath("$.data.dataStatus.collectionState").value("FAILED"))
            .andExpect(jsonPath("$.data.summary.receivedBenefit").value(200))
            .andExpect(jsonPath("$.data.comparison.additionalBenefit").doesNotExist());
    }

    @Test
    @DisplayName("12월 가입자가 11월 플랜 없이 동기화한 거래로 O-A 리포트를 본다")
    void comparesPreJoinMonthWithoutPlan() throws Exception {
        save(weak, LocalDateTime.of(2026, 11, 17, 9, 0), 20_000, 0);
        api(token, "/api/reports/months")
            .andExpect(jsonPath("$.data.defaultMonth").value("2026-11"));
        api(token, "/api/reports?month=2026-11")
            .andExpect(jsonPath("$.data.summary.receivedBenefit").value(200))
            .andExpect(jsonPath("$.data.summary.expectedBenefit").doesNotExist())
            .andExpect(jsonPath("$.data.comparison.mode").value("PRE_JOIN"))
            .andExpect(jsonPath("$.data.comparison.actualBenefit").value(200))
            .andExpect(jsonPath("$.data.comparison.reallocatedBenefit").value(1_500))
            .andExpect(jsonPath("$.data.comparison.additionalBenefit").value(1_300))
            .andExpect(jsonPath("$.data.comparison.improvementRate").doesNotExist())
            .andExpect(jsonPath("$.data.comparison.cardBasis").value("CURRENT_CONNECTED_CARDS"))
            .andExpect(jsonPath("$.data.missedBenefit.amount").value(1_300))
            .andExpect(jsonPath("$.data.comparison.categories[0].difference").value(1_300))
            .andExpect(jsonPath("$.data.missedBenefit.transactions[0].difference").value(1_300));
    }

    @Test
    @DisplayName("가입 후 같은 달 거래에는 가입 전 패턴 B를 별도로 적용하고 O-B를 보여준다")
    void comparesPostJoinHabitFromPreJoinTransactions() throws Exception {
        save(weak, LocalDateTime.of(2026, 11, 3, 9, 0), 10_000, 0);
        save(weak, LocalDateTime.of(2026, 11, 4, 9, 0), 10_000, 0);
        save(weak, LocalDateTime.of(2026, 11, 5, 9, 0), 10_000, 0);
        save(strong, LocalDateTime.of(2026, 12, 8, 9, 0), 10_000, 0);
        api(token, "/api/reports?month=2026-12")
            .andExpect(jsonPath("$.data.comparison.mode").value("POST_JOIN"))
            .andExpect(jsonPath("$.data.comparison.basis").value("HABIT"))
            .andExpect(jsonPath("$.data.comparison.actualBenefit").value(1_000))
            .andExpect(jsonPath("$.data.comparison.habitBenefit").value(100))
            .andExpect(jsonPath("$.data.comparison.reallocatedBenefit").value(1_000))
            .andExpect(jsonPath("$.data.comparison.additionalBenefit").value(900))
            .andExpect(jsonPath("$.data.missedBenefit.amount").value(0));
    }

    @Test
    @DisplayName("가입 전 패턴이 없으면 가입 후 B 지표는 숨기고 A/O는 유지한다")
    void postJoinWithoutHabitDoesNotInventBaseline() throws Exception {
        save(weak, LocalDateTime.of(2026, 12, 8, 9, 0), 20_000, 0);
        api(token, "/api/reports?month=2026-12")
            .andExpect(jsonPath("$.data.comparison.mode").value("POST_JOIN"))
            .andExpect(jsonPath("$.data.comparison.actualBenefit").value(200))
            .andExpect(jsonPath("$.data.comparison.reallocatedBenefit").value(1_500))
            .andExpect(jsonPath("$.data.comparison.habitBenefit").doesNotExist())
            .andExpect(jsonPath("$.data.comparison.additionalBenefit").doesNotExist())
            .andExpect(jsonPath("$.data.comparison.improvementRate").doesNotExist())
            .andExpect(jsonPath("$.data.missedBenefit.amount").value(1_300));
    }

    @Test
    @DisplayName("분석에서 뺀 카드의 혜택도 실제 사용 혜택에 넣고, 규칙이 있는데 받지 못한 것은 확인된 0원이다")
    void includesExcludedCardsAndShowsConfirmedZero() throws Exception {
        jdbc.update("update user_cards set selected = false where id = ?", weak);
        save(weak, LocalDateTime.of(2026, 11, 5, 9, 0), 20_000, 0);
        api(token, "/api/reports?month=2026-11").andExpect(jsonPath("$.data.summary.receivedBenefit").value(200));

        // 카페 규칙만 있는 카드의 외식 결제는 확인된 0원이다. (달은 리포트를 볼 수 있는 범위 안이어야 한다)
        save(strong, LocalDateTime.of(2026, 12, 5, 9, 0), 10_000, 0, SpendingCategory.DINING);
        api(token, "/api/reports?month=2026-12").andExpect(jsonPath("$.data.summary.receivedBenefit").value(0))
            .andExpect(jsonPath("$.data.dataStatus.calculatedCount").value(1))
            .andExpect(jsonPath("$.data.dataStatus.noRuleCount").value(0))
            .andExpect(jsonPath("$.data.summary.cards[0].benefit").value(0))
            .andExpect(jsonPath("$.data.summary.bestCard").doesNotExist())
            .andExpect(jsonPath("$.data.summary.bestCategory").doesNotExist());
    }

    @Test
    @DisplayName("계산할 수 있는 규칙이 없는 카드의 혜택은 0원이 아니라 null이고, 그런 거래만 있으면 합계도 null이다")
    void unknownBenefitIsNotZero() throws Exception {
        save(strong, LocalDateTime.of(2026, 11, 3, 9, 0), 10_000, 0);
        save(weak, LocalDateTime.of(2026, 11, 4, 9, 0), 50_000, 0);
        // weak의 규칙을 확인 전으로 바꾼다. (기본 설정은 확인된 규칙만 쓴다)
        jdbc.update("update benefit_rules set rule_engine_ready = false where card_product_id = "
            + "(select card_product_id from user_cards where id = ?)", weak);

        api(token, "/api/reports?month=2026-11")
            .andExpect(jsonPath("$.data.summary.receivedBenefit").value(1_000))
            .andExpect(jsonPath("$.data.dataStatus.totalCount").value(2))
            .andExpect(jsonPath("$.data.dataStatus.calculatedCount").value(1))
            .andExpect(jsonPath("$.data.dataStatus.noRuleCount").value(1))
            .andExpect(jsonPath("$.data.dataStatus.partial").value(true))
            .andExpect(jsonPath("$.data.summary.cards[0].cardId").value(strong))
            .andExpect(jsonPath("$.data.summary.cards[1].cardId").value(weak))
            .andExpect(jsonPath("$.data.summary.cards[1].benefit").doesNotExist());

        jdbc.update("delete from benefit_rules where source_benefit_id like 'report-rule-%'");
        api(token, "/api/reports?month=2026-11")
            .andExpect(jsonPath("$.data.summary.receivedBenefit").doesNotExist())
            .andExpect(jsonPath("$.data.dataStatus.calculatedCount").value(0))
            .andExpect(jsonPath("$.data.dataStatus.noRuleCount").value(2))
            .andExpect(jsonPath("$.data.summary.categories[0].benefit").doesNotExist())
            .andExpect(jsonPath("$.data.summary.bestCard").doesNotExist());
    }

    @Test
    @DisplayName("진행 중인 달은 일부 집계이고, 달 목록은 최근부터이며 처음 보여줄 달은 가장 최근 지난달이다")
    void listsMonthsAndMarksTheCurrentMonth() throws Exception {
        api(token, "/api/reports/months").andExpect(jsonPath("$.data.months").isEmpty())
            .andExpect(jsonPath("$.data.defaultMonth").doesNotExist());

        save(strong, LocalDateTime.of(2026, 12, 2, 9, 0), 10_000, 0);
        api(token, "/api/reports/months").andExpect(jsonPath("$.data.defaultMonth").value("2026-12"));

        save(strong, LocalDateTime.of(2026, 11, 30, 23, 59), 10_000, 0);
        save(strong, LocalDateTime.of(2026, 10, 1, 0, 0), 10_000, 10_000); // 전액 취소만 있는 달
        api(token, "/api/reports/months")
            .andExpect(jsonPath("$.data.months[0]").value("2026-12"))
            .andExpect(jsonPath("$.data.months[1]").value("2026-11"))
            .andExpect(jsonPath("$.data.months.length()").value(2))
            .andExpect(jsonPath("$.data.defaultMonth").value("2026-11"));
        api(token, "/api/reports?month=2026-12").andExpect(jsonPath("$.data.inProgress").value(true))
            .andExpect(jsonPath("$.data.dataStatus.partial").value(true));
    }

    @Test
    @DisplayName("12월 가입자의 달 목록은 11월부터이고, 그 이전 달 거래가 있어도 나오지 않는다")
    void listsMonthsFromTheMonthBeforeJoining() throws Exception {
        save(strong, LocalDateTime.of(2026, 9, 15, 9, 0), 10_000, 0);
        save(strong, LocalDateTime.of(2026, 10, 20, 9, 0), 10_000, 0);
        save(strong, LocalDateTime.of(2026, 12, 2, 9, 0), 10_000, 0);
        // 가입 직전 달(11월)에 거래가 없으면 그 달은 없고, 10월 이전은 거래가 있어도 제외된다
        api(token, "/api/reports/months")
            .andExpect(jsonPath("$.data.months[0]").value("2026-12"))
            .andExpect(jsonPath("$.data.months.length()").value(1))
            .andExpect(jsonPath("$.data.defaultMonth").value("2026-12"));

        save(strong, LocalDateTime.of(2026, 11, 1, 0, 0), 10_000, 0);
        api(token, "/api/reports/months")
            .andExpect(jsonPath("$.data.months[0]").value("2026-12"))
            .andExpect(jsonPath("$.data.months[1]").value("2026-11"))
            .andExpect(jsonPath("$.data.months.length()").value(2))
            .andExpect(jsonPath("$.data.defaultMonth").value("2026-11"));
    }

    @Test
    @DisplayName("달 목록에 없는 달(가입 월 직전 달보다 이전)은 거래가 있어도 리포트가 비어 있다")
    void returnsNoReportForAMonthBeforeTheMonthBeforeJoining() throws Exception {
        save(strong, LocalDateTime.of(2026, 9, 15, 9, 0), 10_000, 0);
        save(strong, LocalDateTime.of(2026, 10, 20, 9, 0), 10_000, 0);
        save(strong, LocalDateTime.of(2026, 11, 3, 9, 0), 10_000, 0);

        // 10월 거래가 있어도 가입 월(12월) 직전 달(11월)보다 이전이라 data가 null이다
        api(token, "/api/reports?month=2026-10").andExpect(status().isOk())
            .andExpect(jsonPath("$.data").doesNotExist());
        api(token, "/api/reports?month=2026-09").andExpect(status().isOk())
            .andExpect(jsonPath("$.data").doesNotExist());
        // 가입 직전 달(11월)은 그대로 나온다
        api(token, "/api/reports?month=2026-11").andExpect(status().isOk())
            .andExpect(jsonPath("$.data.month").value("2026-11"));
    }

    @Test
    @DisplayName("거래가 없는 달은 data가 없고, 잘못된 달은 400, 비로그인은 401, 남의 거래는 보이지 않는다")
    void handlesEmptyInvalidAndOtherUsers() throws Exception {
        save(strong, LocalDateTime.of(2026, 11, 3, 9, 0), 10_000, 0);
        String othersToken = authTokenService.issue(newUser().getId()).accessToken();

        api(token, "/api/reports?month=2026-09").andExpect(status().isOk()).andExpect(jsonPath("$.data").doesNotExist());
        api(othersToken, "/api/reports?month=2026-11").andExpect(jsonPath("$.data").doesNotExist());
        api(othersToken, "/api/reports/months").andExpect(jsonPath("$.data.months").isEmpty());
        for (String url : new String[] {"/api/reports?month=2027-01", "/api/reports?month=2026-13", "/api/reports"}) {
            api(token, url).andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("COMMON-400"));
        }
        api(null, "/api/reports/months").andExpect(status().isUnauthorized());
        api(null, "/api/reports?month=2026-11").andExpect(status().isUnauthorized());
    }

}
