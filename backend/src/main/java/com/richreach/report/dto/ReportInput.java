package com.richreach.report.dto;

import java.time.YearMonth;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * 한 달 리포트 계산의 입력. 거래는 승인일시가 이른 것부터이고, 같으면 거래 ID가 작은 것부터다. 계산 시간 제한은 계산을 부를 때
 * 따로 넘긴다.
 *
 * @param userId               사용자
 * @param month                리포트 달
 * @param transactions         계산할 거래. 전액 취소된 거래는 없다.
 * @param cards                분석 대상 카드와, 분석 대상은 아니지만 이 달에 거래가 있는 카드
 * @param unsupportedCardCount 카드 상품을 알 수 없어(매칭 실패, 사라진 카드) 계산에서 뺀 거래 수
 */
public record ReportInput(long userId, YearMonth month, List<ReportTransaction> transactions,
                          List<ReportCard> cards, int unsupportedCardCount) {

    public ReportInput {
        transactions = List.copyOf(transactions);
        cards = List.copyOf(cards);
        Set<Long> cardIds = new HashSet<>();
        for (ReportCard card : cards) {
            if (!cardIds.add(card.cardId())) {
                throw new IllegalArgumentException("보유카드가 중복되었습니다.");
            }
        }
        Set<Long> transactionIds = new HashSet<>();
        for (ReportTransaction transaction : transactions) {
            if (!transactionIds.add(transaction.transactionId()) || !cardIds.contains(transaction.actualCardId())) {
                throw new IllegalArgumentException("거래가 중복되었거나 실제 카드가 없습니다.");
            }
        }
    }

    /** 다시 배분할 때 쓸 수 있는 카드. */
    public List<ReportCard> candidates() {
        return cards.stream().filter(ReportCard::candidate).toList();
    }

    /** 그 달의 유효 거래 수(전액 취소 제외). 계산에서 뺀 거래도 포함한다. */
    public int validTransactionCount() {
        return transactions.size() + unsupportedCardCount;
    }

    /** 업종을 확인하지 못해 혜택을 계산하지 않는 거래 수. */
    public int unidentifiedCount() {
        return (int) transactions.stream().filter(transaction -> !transaction.merchantIdentified()).count();
    }

    /** 업종을 확인하지 못해 혜택을 계산하지 않는 거래의 순사용액 합계(원). */
    public long unidentifiedAmount() {
        return transactions.stream().filter(transaction -> !transaction.merchantIdentified())
            .mapToLong(ReportTransaction::netAmount).sum();
    }

}
