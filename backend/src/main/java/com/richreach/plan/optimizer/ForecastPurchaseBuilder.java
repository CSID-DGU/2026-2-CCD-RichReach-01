package com.richreach.plan.optimizer;

import com.richreach.benefit.dto.BenefitPurchase;
import com.richreach.global.category.SpendingCategory;
import java.math.BigInteger;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.List;
import java.util.Map;

/** Turns last month's individual purchases into budget-preserving forecast units. */
public final class ForecastPurchaseBuilder {
    private ForecastPurchaseBuilder() {
    }

    private record Share(BenefitPurchase source, long base, BigInteger remainder) {
    }

    /**
     * 예상 거래와, 혜택이 같을 때 각 예상 거래를 둘 카드(원래 쓰던 카드).
     *
     * @param purchases             예상 거래
     * @param preferredCardByPurchase 예상 거래 ID → 원래 카드(보유카드 ID). 알 수 없는 거래는 없다.
     */
    public record Forecast(List<BenefitPurchase> purchases, Map<Long, Long> preferredCardByPurchase) {
    }

    public static List<BenefitPurchase> build(YearMonth targetMonth, Map<SpendingCategory, Long> budget,
                                               List<BenefitPurchase> historical, LocalDateTime earliest) {
        return build(targetMonth, budget, historical, earliest, Map.of(), null).purchases();
    }

    /**
     * 직전 달 거래로 예상 거래를 만들면서, 각 예상 거래가 어느 카드에서 나왔는지 함께 돌려준다. 거래 ID가 {@code sourceCardByPurchaseId}에
     * 있으면 그 카드가, 직전 달 거래가 없는 업종의 덩어리 거래는 {@code fallbackCardId}가 원래 카드다.
     */
    public static Forecast build(YearMonth targetMonth, Map<SpendingCategory, Long> budget,
                                 List<BenefitPurchase> historical, LocalDateTime earliest,
                                 Map<Long, Long> sourceCardByPurchaseId, Long fallbackCardId) {
        Map<Long, Long> preferred = new java.util.HashMap<>();
        Map<SpendingCategory, List<BenefitPurchase>> byCategory = new EnumMap<>(SpendingCategory.class);
        historical.stream().filter(purchase -> purchase.amount() > 0)
            .forEach(purchase -> byCategory.computeIfAbsent(purchase.category(), ignored -> new ArrayList<>())
                .add(purchase));
        List<BenefitPurchase> result = new ArrayList<>();
        long nextId = -1;
        for (SpendingCategory category : SpendingCategory.values()) {
            long amount = budget.getOrDefault(category, 0L);
            if (amount <= 0) continue;
            List<BenefitPurchase> sources = byCategory.getOrDefault(category, List.of());
            if (sources.isEmpty()) {
                if (fallbackCardId != null) preferred.put(nextId, fallbackCardId);
                result.add(new BenefitPurchase(nextId--, earliest, category, amount, false, true));
                continue;
            }
            long sourceTotal = sources.stream().mapToLong(BenefitPurchase::amount).sum();
            List<Share> shares = new ArrayList<>();
            long assigned = 0;
            for (BenefitPurchase source : sources) {
                BigInteger[] divided = BigInteger.valueOf(amount).multiply(BigInteger.valueOf(source.amount()))
                    .divideAndRemainder(BigInteger.valueOf(sourceTotal));
                long base = divided[0].longValueExact();
                assigned = Math.addExact(assigned, base);
                shares.add(new Share(source, base, divided[1]));
            }
            Map<Long, Long> extra = new java.util.HashMap<>();
            shares.stream().sorted(Comparator.comparing(Share::remainder).reversed()
                .thenComparing(share -> share.source().approvedAt())
                .thenComparingLong(share -> share.source().id()))
                .limit(amount - assigned).forEach(share -> extra.put(share.source().id(), 1L));
            for (Share share : shares) {
                long scaled = share.base() + extra.getOrDefault(share.source().id(), 0L);
                if (scaled == 0) continue;
                LocalDateTime projected = targetMonth.atDay(Math.min(share.source().approvedAt().getDayOfMonth(),
                    targetMonth.lengthOfMonth())).atTime(share.source().approvedAt().toLocalTime());
                Long sourceCard = sourceCardByPurchaseId.get(share.source().id());
                if (sourceCard != null) preferred.put(nextId, sourceCard);
                // 가맹점 이름도 이어 준다. 그래야 가맹점이 지정된 혜택을 예상 거래에 맞춰 볼 수 있다. 결제 경로는 알 수 없어서
                // 대형마트 지점명이면 BenefitPurchase가 매장 결제로 추정하고, 그 외에는 확인되지 않은 것으로 둔다.
                result.add(new BenefitPurchase(nextId--, projected.isBefore(earliest) ? earliest : projected,
                    category, scaled, share.source().merchantIdentified(), true, share.source().merchantName()));
            }
        }
        return new Forecast(List.copyOf(result), Map.copyOf(preferred));
    }
}
