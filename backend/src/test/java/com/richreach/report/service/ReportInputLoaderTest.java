package com.richreach.report.service;

import static org.assertj.core.api.Assertions.assertThat;

import com.richreach.TestcontainersConfiguration;
import com.richreach.card.dto.CollectedCard;
import com.richreach.card.repository.OwnedCardRepository;
import com.richreach.card.service.OwnedCardService;
import com.richreach.codef.entity.CardCompany;
import com.richreach.codef.entity.CodefConnection;
import com.richreach.codef.entity.CodefOrgAccount;
import com.richreach.codef.repository.CodefConnectionRepository;
import com.richreach.codef.repository.CodefOrgAccountRepository;
import com.richreach.global.category.SpendingCategory;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import com.richreach.transaction.SelectedCards;
import com.richreach.transaction.dto.CollectedTransaction;
import com.richreach.transaction.service.TransactionStoreService;
import com.richreach.user.entity.User;
import com.richreach.user.repository.UserRepository;
import java.security.SecureRandom;
import java.time.LocalDateTime;
import java.time.LocalDate;
import java.time.YearMonth;
import java.util.Base64;
import java.util.List;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.annotation.Import;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

/** 월 거래 정리(월 경계, 취소, 분석에서 뺀 카드, 상품이 없는 카드, 사용자 격리)를 실제 MySQL로 확인한다. */
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
@SpringBootTest
class ReportInputLoaderTest {

    @DynamicPropertySource
    static void encryptionKey(DynamicPropertyRegistry registry) {
        byte[] key = new byte[32];
        new SecureRandom().nextBytes(key);
        registry.add("app.encryption.key", () -> Base64.getEncoder().encodeToString(key));
    }

    private static final AtomicInteger SEQUENCE = new AtomicInteger();
    private static final YearMonth MONTH = YearMonth.of(2026, 11);

    @Autowired
    private ReportInputLoader loader;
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
    private JdbcTemplate jdbc;

    private final AtomicInteger approvals = new AtomicInteger();

    @AfterEach
    void cleanUp() {
        jdbc.update("delete from card_transactions");
        jdbc.update("delete from user_cards");
        SelectedCards.cleanUp(jdbc);
        orgAccounts.deleteAll();
        connections.deleteAll();
        users.deleteAll();
    }

    private User newUser() {
        int n = SEQUENCE.incrementAndGet();
        return users.save(new User("report" + n + "@example.com", "hash", "김리포트", "010%08d".formatted(6000000 + n),
            "REAL", LocalDateTime.now()));
    }

    /** 사용자의 카드사 계정 하나에 카드 여러 장을 만든다. 상품 매칭과 선택은 호출한 쪽이 정한다. */
    private List<Long> newCards(User owner, int count) {
        LocalDateTime now = LocalDateTime.now().withNano(0);
        CodefConnection connection = connections.save(
            new CodefConnection(owner, "test-connected-id-" + owner.getId(), "DEMO", now, now, now, now));
        CodefOrgAccount account = CodefOrgAccount.connected(connection, "0301", now);
        account.recordCollectedRange(LocalDate.of(2026, 9, 1), LocalDate.of(2026, 12, 31), null);
        account = orgAccounts.save(account);
        List<CollectedCard> collected = new java.util.ArrayList<>();
        for (int i = 0; i < count; i++) {
            collected.add(new CollectedCard("리포트 테스트 카드" + i, "999900001111%04d".formatted(i), "check"));
        }
        ownedCardService.saveSynced(owner.getId(), account.getId(), CardCompany.KB, collected);
        return ownedCards.findByOrgAccountId(account.getId()).stream().map(card -> card.getId()).sorted().toList();
    }

    private void save(User owner, long card, LocalDateTime at, long amount, long canceled) {
        store.saveCollected(owner.getId(), card, List.of(new CollectedTransaction("AP-R-" + approvals.incrementAndGet(),
            at, "스타벅스", amount, canceled, 0, false, SpendingCategory.CAFE.name())));
    }

    @Test
    @DisplayName("승인월의 거래만 시각 순으로 담고, 전액 취소는 빼고 부분 취소는 남은 금액으로 담는다")
    void keepsOnlyValidTransactionsOfTheMonth() {
        User user = newUser();
        long card = newCards(user, 1).get(0);
        SelectedCards.select(jdbc, card);
        save(user, card, LocalDateTime.of(2026, 10, 31, 23, 59, 59), 7_000, 0);
        save(user, card, LocalDateTime.of(2026, 11, 30, 23, 59, 59), 3_000, 0);
        save(user, card, LocalDateTime.of(2026, 11, 1, 0, 0), 10_000, 4_000);
        save(user, card, LocalDateTime.of(2026, 11, 15, 12, 0), 5_000, 5_000);
        save(user, card, LocalDateTime.of(2026, 12, 1, 0, 0), 9_000, 0);

        ReportInput input = loader.load(user.getId(), MONTH);

        assertThat(input.transactions()).extracting(ReportTransaction::netAmount).containsExactly(6_000L, 3_000L);
        assertThat(input.transactions()).extracting(ReportTransaction::merchantName)
            .containsExactly("스타벅스", "스타벅스");
        assertThat(input.transactions()).allMatch(item -> item.actualCardId() == card && !item.fixed()
            && item.category() == SpendingCategory.CAFE && item.merchantIdentified());
        assertThat(input.cards()).containsExactly(
            new ReportCard(card, input.cards().get(0).cardProductId(), 7_000, true, true));
        assertThat(input.validTransactionCount()).isEqualTo(2);
    }

    @Test
    @DisplayName("분석에서 뺀 카드의 거래는 고정하고, 상품을 알 수 없는 카드의 거래는 건수만 남긴다")
    void fixesExcludedCardsAndCountsUnsupportedOnes() {
        User user = newUser();
        List<Long> cards = newCards(user, 4);
        long chosen = cards.get(0);
        long excluded = cards.get(1);
        long unmatched = cards.get(2);
        long unused = cards.get(3);
        SelectedCards.select(jdbc, chosen);
        SelectedCards.select(jdbc, excluded);
        SelectedCards.select(jdbc, unused);
        jdbc.update("update user_cards set selected = false where id in (?, ?)", excluded, unused);
        save(user, chosen, LocalDateTime.of(2026, 11, 2, 9, 0), 1_000, 0);
        save(user, excluded, LocalDateTime.of(2026, 11, 3, 9, 0), 2_000, 0);
        save(user, unmatched, LocalDateTime.of(2026, 11, 4, 9, 0), 3_000, 0);
        save(user, unmatched, LocalDateTime.of(2026, 11, 5, 9, 0), 3_000, 3_000);

        ReportInput input = loader.load(user.getId(), MONTH);

        assertThat(input.transactions()).extracting(ReportTransaction::actualCardId, ReportTransaction::fixed)
            .containsExactly(org.assertj.core.groups.Tuple.tuple(chosen, false),
                org.assertj.core.groups.Tuple.tuple(excluded, true));
        assertThat(input.cards()).extracting(ReportCard::cardId).containsExactly(chosen, excluded);
        assertThat(input.candidates()).extracting(ReportCard::cardId).containsExactly(chosen);
        assertThat(input.unsupportedCardCount()).isEqualTo(1);
    }

    @Test
    @DisplayName("거래가 없는 달은 빈 거래이고, 다른 사용자의 거래와 카드는 섞이지 않는다")
    void isolatesUsersAndHandlesEmptyMonths() {
        User user = newUser();
        long mine = newCards(user, 1).get(0);
        SelectedCards.select(jdbc, mine);
        User other = newUser();
        long others = newCards(other, 1).get(0);
        SelectedCards.select(jdbc, others);
        save(other, others, LocalDateTime.of(2026, 11, 10, 9, 0), 8_000, 0);

        ReportInput input = loader.load(user.getId(), MONTH);

        assertThat(input.transactions()).isEmpty();
        assertThat(input.cards()).extracting(ReportCard::cardId).containsExactly(mine);
        assertThat(input.validTransactionCount()).isZero();
    }

}
