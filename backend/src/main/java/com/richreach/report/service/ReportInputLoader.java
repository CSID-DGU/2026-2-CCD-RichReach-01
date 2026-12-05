package com.richreach.report.service;

import com.richreach.card.dto.OwnedCardResponse;
import com.richreach.card.service.OwnedCardQueryService;
import com.richreach.codef.service.CollectionRangeQueryService;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.dto.ReportTransaction;
import com.richreach.transaction.service.TransactionBenefitService;
import com.richreach.transaction.service.TransactionSummaryService;
import com.richreach.transaction.repository.CardTransactionRepository;
import com.richreach.transaction.repository.TransactionNet;
import java.time.YearMonth;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 한 달 리포트의 계산 입력을 만든다. 실제 사용(A), 재배분(O), 기존 방식(B)은 거래를 따로 고르지 않고 이 입력을 쓴다.
 *
 * <ul>
 *   <li>월은 승인일 기준으로 그달 1일 0시 이상, 다음 달 1일 0시 미만이다. 취소·환불은 원거래의 승인월에 반영된다.</li>
 *   <li>전액 취소된 거래는 빼고, 부분 취소는 남은 금액으로 담는다.</li>
 *   <li>거래의 업종 판단은 거래 혜택 계산({@link TransactionBenefitService})과 같다.</li>
 *   <li>분석 대상이 아닌 카드의 거래는 그 카드에 고정하고, 그 카드는 다시 배분할 후보에서 뺀다.</li>
 *   <li>보유 이력은 저장하지 않아서 <b>지금의</b> 활성 보유카드를 기준으로 한다. 카드 상품을 알 수 없는 카드의 거래는 건수만
 *       남긴다.</li>
 * </ul>
 * 거래 금액은 소비 정보라서 로그에 남기지 않는다.
 */
@Service
@RequiredArgsConstructor
public class ReportInputLoader {

    private final OwnedCardQueryService ownedCards;
    private final TransactionBenefitService purchases;
    private final TransactionSummaryService transactions;
    private final CollectionRangeQueryService collectionRanges;
    private final CardTransactionRepository transactionRepository;

    @Transactional(readOnly = true)
    public ReportInput load(long userId, YearMonth month) {
        List<OwnedCardResponse> matched = ownedCards.list(userId).stream()
            .filter(card -> card.cardProductId() != null).toList();
        Map<Long, Long> previousSpend = transactions.cardSpend(userId, month.minusMonths(1));
        boolean previousMonthKnown = collectionRanges.coverageForMonth(userId, month.minusMonths(1))
            == CollectionRangeQueryService.MonthCoverage.COMPLETE;

        List<ReportTransaction> items = new ArrayList<>();
        List<ReportCard> cards = new ArrayList<>();
        for (OwnedCardResponse card : matched) {
            boolean candidate = card.selected();
            Map<Long, String> merchants = transactionRepository.findNets(userId, card.cardId(),
                    month.atDay(1).atStartOfDay(), month.plusMonths(1).atDay(1).atStartOfDay()).stream()
                .filter(net -> net.merchantName() != null && !net.merchantName().isBlank())
                .collect(Collectors.toMap(TransactionNet::id, TransactionNet::merchantName));
            List<ReportTransaction> own = purchases.cardPurchases(userId, card.cardId(), month).stream()
                .filter(purchase -> purchase.amount() > 0)
                .map(purchase -> new ReportTransaction(purchase.id(), purchase.approvedAt(), purchase.category(),
                    purchase.amount(), card.cardId(), purchase.merchantIdentified(), !candidate,
                    merchants.get(purchase.id())))
                .toList();
            // 분석 대상이 아니고 이 달에 쓴 것도 없는 카드는 리포트와 상관이 없다.
            if (!candidate && own.isEmpty()) {
                continue;
            }
            items.addAll(own);
            cards.add(new ReportCard(card.cardId(), card.cardProductId(),
                previousSpend.getOrDefault(card.cardId(), 0L), candidate, previousMonthKnown));
        }
        items.sort(Comparator.comparing(ReportTransaction::approvedAt)
            .thenComparingLong(ReportTransaction::transactionId));

        Set<Long> matchedIds = matched.stream().map(OwnedCardResponse::cardId).collect(Collectors.toSet());
        long unsupported = transactions.cardTransactionCounts(userId, month).entrySet().stream()
            .filter(entry -> !matchedIds.contains(entry.getKey()))
            .mapToLong(Map.Entry::getValue).sum();
        return new ReportInput(userId, month, items, cards, Math.toIntExact(unsupported));
    }

}
