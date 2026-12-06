package com.richreach.plan.service;

import com.richreach.card.dto.OwnedCardResponse;
import com.richreach.benefit.dto.BenefitPurchase;
import com.richreach.plan.optimizer.ForecastPurchaseBuilder;
import com.richreach.card.service.OwnedCardQueryService;
import com.richreach.plan.optimizer.PlanStrategyInput;
import com.richreach.plan.optimizer.PlanStrategyInput.CardInput;
import com.richreach.transaction.service.TransactionSummaryService;
import com.richreach.transaction.service.TransactionBenefitService;
import java.time.Duration;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * 플랜 전략에 줄 입력을 만든다. 쓸 수 있는 카드는 사용자가 분석 대상으로 고른 카드뿐이고, 카드 정보와 전월 소비는 각 도메인의
 * 서비스를 거쳐서 읽는다. (카드·거래의 엔티티와 리포지토리를 직접 읽지 않는다.)
 *
 * <p>카드의 전월 실적은 플랜 대상 월의 직전 달에 그 카드로 쓴 금액이다. 카드사가 알려주는 실적이 아니라 수집한 거래로 계산한
 * 추정값이다.
 */
@Component
@RequiredArgsConstructor
public class PlanInputAssembler {

    private final OwnedCardQueryService ownedCards;
    private final TransactionSummaryService transactions;
    private final TransactionBenefitService purchaseBenefits;

    /** 분석 대상 카드가 하나도 없으면 비어 있다. 카드와 거래 조회가 같은 시점의 데이터를 보도록 읽기 전용 트랜잭션 하나로 묶는다. */
    @Transactional(readOnly = true)
    public Optional<PlanStrategyInput> assemble(long userId, PlanBudget budget, Duration timeLimit) {
        List<OwnedCardResponse> targets = analysisTargets(userId);
        if (targets.isEmpty()) {
            return Optional.empty();
        }
        Map<Long, Long> previousSpend = transactions.cardSpend(userId, budget.month().minusMonths(1));
        List<CardInput> cards = targets.stream()
            .map(card -> new CardInput(card.cardId(), card.cardProductId(), previousSpend.getOrDefault(card.cardId(), 0L)))
            .toList();
        List<BenefitPurchase> history = new ArrayList<>();
        Map<Long, Long> sourceCardByPurchase = new HashMap<>();
        for (OwnedCardResponse card : targets) {
            List<BenefitPurchase> purchases = purchaseBenefits.cardPurchases(userId, card.cardId(),
                budget.month().minusMonths(1));
            purchases.forEach(purchase -> sourceCardByPurchase.put(purchase.id(), card.cardId()));
            history.addAll(purchases);
        }
        ForecastPurchaseBuilder.Forecast forecast = ForecastPurchaseBuilder.build(budget.month(), budget.byCategory(),
            history, budget.month().atDay(1).atStartOfDay(), sourceCardByPurchase, primaryCardId(cards));
        return Optional.of(new PlanStrategyInput(userId, budget.month(), budget.byCategory(), cards, timeLimit,
            forecast.purchases(), Map.of(), forecast.preferredCardByPurchase()));
    }

    /**
     * 직전 달 거래가 없는 업종의 예상 소비를 둘 카드. 직전 달에 가장 많이 쓴 카드이고, 같으면 번호가 작은 카드다. 직전 달에 쓴 카드가
     * 하나도 없으면 정하지 않는다(null).
     */
    static Long primaryCardId(List<CardInput> cards) {
        return cards.stream().filter(card -> card.previousMonthSpend() > 0)
            .max(java.util.Comparator.comparingLong(CardInput::previousMonthSpend)
                .thenComparing(java.util.Comparator.comparingLong(CardInput::userCardId).reversed()))
            .map(CardInput::userCardId).orElse(null);
    }

    /** 사용자가 분석 대상으로 고른 카드. 카드 상품에 매칭된 카드만 분석 대상이 될 수 있다. */
    public List<OwnedCardResponse> analysisTargets(long userId) {
        return ownedCards.list(userId).stream().filter(card -> card.selected() && card.cardProductId() != null).toList();
    }

}
