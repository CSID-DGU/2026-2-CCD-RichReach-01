package com.richreach.transaction.service;

import com.richreach.card.service.OwnedCardQueryService;
import com.richreach.global.category.SpendingCategory;
import com.richreach.global.event.TransactionsChangedEvent;
import com.richreach.global.exception.BusinessException;
import com.richreach.global.exception.ErrorCode;
import com.richreach.transaction.dto.CollectedTransaction;
import com.richreach.transaction.dto.DemoPaymentRequest;
import com.richreach.transaction.dto.TransactionResponse;
import com.richreach.transaction.repository.CardTransactionRepository;
import java.time.Clock;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;
import lombok.RequiredArgsConstructor;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 시연용 결제 한 건을 동기화로 수집한 거래와 같은 방식으로 저장한다. 실제 결제는 일어나지 않는다. 설정
 * {@code richreach.demo-payment.enabled}가 켜진 서버에만 있다.
 *
 * <p>승인번호는 {@code DEMO-}로 시작해 카드사 거래와 겹치지 않는다. 동기화는 거래를 추가하고 갱신할 뿐 지우지 않아서 시연
 * 거래는 남는다. (카드사 연결을 해제하면 함께 지워진다)
 */
@Service
@RequiredArgsConstructor
@ConditionalOnProperty(name = "richreach.demo-payment.enabled", havingValue = "true")
public class DemoPaymentService {

    static final String APPROVAL_PREFIX = "DEMO-";

    private final OwnedCardQueryService ownedCards;
    private final TransactionStoreService store;
    private final CardTransactionRepository transactions;
    private final TransactionQueryService queryService;
    private final ApplicationEventPublisher events;
    private final Clock clock;

    @Transactional
    public TransactionResponse pay(long userId, DemoPaymentRequest request) {
        long cardId = request.cardId();
        if (ownedCards.list(userId).stream().noneMatch(card -> card.cardId() == cardId)) {
            throw new BusinessException(ErrorCode.INVALID_INPUT_VALUE, "내 보유카드가 아닙니다.");
        }
        // 업종이 없으면 빈 문자열로 넘겨 저장할 때 가맹점명으로 분류한다.
        String category = request.category() == null || request.category().isBlank() ? ""
            : SpendingCategory.fromCode(request.category())
                .orElseThrow(() -> new BusinessException(ErrorCode.INVALID_INPUT_VALUE, "지원하지 않는 업종입니다."))
                .name();
        LocalDateTime approvedAt = (request.approvedAt() == null ? LocalDateTime.now(clock) : request.approvedAt())
            .truncatedTo(ChronoUnit.SECONDS);
        String approvalNo = APPROVAL_PREFIX + UUID.randomUUID().toString().replace("-", "").substring(0, 20);
        String merchantName = request.merchantName().strip();

        store.saveCollected(userId, cardId, List.of(new CollectedTransaction(approvalNo, approvedAt, merchantName,
            request.amount(), 0, 0, false, category)));
        // 승인번호가 있는 거래의 키는 승인번호와 승인일시로 정해진다.
        String key = TransactionKeys.key(
            TransactionKeys.base(approvalNo, approvedAt, request.amount(), merchantName), 0);
        long transactionId = transactions.findByUserCardIdAndDedupeKeyIn(cardId, List.of(key)).get(0).getId();

        // 커밋된 뒤 이번 달 플랜을 다시 계산한다. (다른 달 거래는 재계산하지 않는다)
        events.publishEvent(new TransactionsChangedEvent(userId, YearMonth.from(approvedAt),
            TransactionsChangedEvent.Reason.SYNCED));
        return queryService.get(userId, transactionId);
    }

}
