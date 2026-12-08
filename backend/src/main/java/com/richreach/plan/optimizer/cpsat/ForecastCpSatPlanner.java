package com.richreach.plan.optimizer.cpsat;

import com.google.ortools.Loader;
import com.google.ortools.sat.BoolVar;
import com.google.ortools.sat.CpModel;
import com.google.ortools.sat.CpSolver;
import com.google.ortools.sat.CpSolverStatus;
import com.google.ortools.sat.IntVar;
import com.google.ortools.sat.LinearArgument;
import com.google.ortools.sat.LinearExpr;
import com.richreach.benefit.config.BenefitProperties;
import com.richreach.benefit.dto.BenefitPurchase;
import com.richreach.benefit.dto.BenefitResult;
import com.richreach.benefit.service.BenefitCalculator;
import com.richreach.benefit.service.PurchaseRuleMatcher;
import com.richreach.card.dto.CalculationRule;
import com.richreach.card.service.BenefitRuleQueryService;
import com.richreach.global.category.SpendingCategory;
import com.richreach.plan.entity.SolverStatus;
import com.richreach.plan.optimizer.PlanStrategyInput;
import com.richreach.plan.optimizer.PlanStrategyInput.CardInput;
import com.richreach.plan.optimizer.PlanStrategyResult;
import com.richreach.plan.optimizer.PlanStrategyResult.Allocation;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.function.Consumer;

/** Assigns forecast purchase units without splitting a payment across cards. */
final class ForecastCpSatPlanner {

    /** 솔버가 내부에서 더하고 비교하는 여유를 두기 위해, 목적함수 상한은 long 최댓값의 1/4 안에서만 쓴다. */
    private static final long OBJECTIVE_LIMIT = Long.MAX_VALUE / 4;

    private ForecastCpSatPlanner() {
    }

    /**
     * 혜택 합계에 (예상 거래 금액 합 + 1)을 곱하고 원래 카드에 둔 금액을 더한 목적함수의 상한이 long 범위 안에 드는지.
     *
     * @param rewardBound   보상 변수 상한의 합
     * @param totalForecast 예상 거래 금액 합
     */
    static boolean preferenceFits(long rewardBound, long totalForecast) {
        try {
            long scaled = Math.multiplyExact(rewardBound, Math.addExact(totalForecast, 1));
            return Math.addExact(scaled, totalForecast) <= OBJECTIVE_LIMIT;
        } catch (ArithmeticException e) {
            return false;
        }
    }

    static PlanStrategyResult run(PlanStrategyInput input, Map<Long, Map<SpendingCategory, Long>> committed,
                                  Set<Long> futureEligible, BenefitRuleQueryService ruleQuery,
                                  BenefitCalculator calculator, BenefitProperties properties) {
        return run(input, committed, futureEligible, ruleQuery, calculator, properties, null, ignored -> {});
    }

    static PlanStrategyResult run(PlanStrategyInput input, Map<Long, Map<SpendingCategory, Long>> committed,
                                  Set<Long> futureEligible, BenefitRuleQueryService ruleQuery,
                                  BenefitCalculator calculator, BenefitProperties properties,
                                  Map<Long, List<CalculationRule>> preloadedRules,
                                  Consumer<Map<Long, Long>> onAssignments) {
        long started = System.nanoTime();
        List<CardInput> cards = input.cards().stream().sorted(Comparator.comparingLong(CardInput::userCardId)).toList();
        if (cards.isEmpty() || futureEligible == null || futureEligible.isEmpty()) {
            return PlanStrategyResult.failure(null, elapsed(started), "배분할 보유카드가 없습니다.");
        }
        Map<SpendingCategory, Long> actualTotals = new EnumMap<>(SpendingCategory.class);
        for (CardInput card : cards) {
            Map<SpendingCategory, Long> fixed = committed.getOrDefault(card.userCardId(), Map.of());
            Map<SpendingCategory, Long> fromPurchases = new EnumMap<>(SpendingCategory.class);
            input.approvedPurchasesByCard().getOrDefault(card.userCardId(), List.of()).stream()
                .filter(purchase -> purchase.amount() > 0).forEach(purchase ->
                    fromPurchases.merge(purchase.category(), purchase.amount(), Math::addExact));
            if (!fixed.equals(fromPurchases)) {
                return PlanStrategyResult.failure(null, elapsed(started), "확정 거래와 카드별 소비 합계가 다릅니다.");
            }
            fixed.forEach((category, amount) -> actualTotals.merge(category, amount, Math::addExact));
        }
        Map<SpendingCategory, Long> forecastTotals = new EnumMap<>(SpendingCategory.class);
        input.forecastPurchases().forEach(purchase ->
            forecastTotals.merge(purchase.category(), purchase.amount(), Math::addExact));
        for (SpendingCategory category : SpendingCategory.values()) {
            if (actualTotals.getOrDefault(category, 0L) + forecastTotals.getOrDefault(category, 0L)
                != input.budgetByCategory().getOrDefault(category, 0L)) {
                return PlanStrategyResult.failure(null, elapsed(started), "예상 거래와 확정 예산이 다릅니다.");
            }
        }

        try {
            Loader.loadNativeLibraries();
            CpModel model = new CpModel();
            Map<Long, Map<Long, BoolVar>> assignments = new HashMap<>();
            List<CardInput> eligible = cards.stream().filter(card -> futureEligible.contains(card.userCardId())).toList();
            for (BenefitPurchase purchase : input.forecastPurchases()) {
                Map<Long, BoolVar> byCard = new HashMap<>();
                for (CardInput card : eligible) {
                    byCard.put(card.userCardId(), model.newBoolVar("purchase_" + purchase.id() + "_" + card.userCardId()));
                }
                model.addEquality(LinearExpr.sum(byCard.values().toArray(IntVar[]::new)), 1);
                assignments.put(purchase.id(), byCard);
            }

            boolean readyOnly = properties.ruleSelection() == BenefitProperties.RuleSelection.READY_ONLY;
            List<IntVar> rewards = new ArrayList<>();
            Set<String> notes = new LinkedHashSet<>();
            notes.add("예상 거래의 금액은 지난 소비를 확정 예산에 맞춰 조정한 값입니다.");
            for (CardInput card : eligible) {
                List<CalculationRule> allRules = preloadedRules == null
                    ? ruleQuery.findForCalculation(card.cardProductId())
                    : preloadedRules.get(card.cardProductId());
                Map<String, Long> usedByRule = new HashMap<>();
                (preloadedRules == null
                    ? calculator.calculatePurchases(card.cardProductId(), input.approvedPurchasesByCard()
                        .getOrDefault(card.userCardId(), List.of()), card.previousMonthSpend())
                    : calculator.calculatePurchases(card.cardProductId(), input.approvedPurchasesByCard()
                        .getOrDefault(card.userCardId(), List.of()), card.previousMonthSpend(), allRules)).values()
                    .forEach(result -> result.benefitByRule().forEach((id, amount) ->
                        usedByRule.merge(id, amount, Math::addExact)));
                Map<String, Long> usedByGroup = new HashMap<>();
                for (CalculationRule rule : allRules) {
                    if (rule.capGroupId() != null) {
                        usedByGroup.merge(rule.capGroupId(), usedByRule.getOrDefault(String.valueOf(rule.id()), 0L),
                            Math::addExact);
                    }
                }
                Map<String, List<IntVar>> groups = new HashMap<>();
                Map<String, Long> groupMaxima = new HashMap<>();
                Map<String, Long> groupCaps = new HashMap<>();
                // PREFER_HIGHER: 거래마다 기본 규칙 대신 이 우대 규칙을 쓸지 고른다. 쓰면 그 거래의 기본 규칙 혜택은 빠진다.
                // 목적함수가 합계를 최대로 만들어서, 우대 혜택이 더 크거나 우대 규칙의 한도가 남았을 때만 고른다.
                Map<Long, Map<Long, BoolVar>> preferred = new HashMap<>();
                for (CalculationRule rule : allRules) {
                    if (!"PREFER_HIGHER".equals(rule.ruleMode()) || (readyOnly && !rule.ruleEngineReady())
                        || !supported(rule, card.previousMonthSpend())) continue;
                    for (BenefitPurchase purchase : input.forecastPurchases()) {
                        if (benefitValue(rule, purchase) == 0) continue;
                        preferred.computeIfAbsent(purchase.id(), ignored -> new HashMap<>()).put(rule.id(),
                            model.newBoolVar("prefer_" + purchase.id() + "_" + card.userCardId() + "_" + rule.id()));
                    }
                }
                for (Map.Entry<Long, Map<Long, BoolVar>> entry : preferred.entrySet()) {
                    // 한 거래에는 우대 규칙을 하나만 쓰고, 그 카드에 배정된 거래에만 쓴다.
                    model.addLessOrEqual(LinearExpr.sum(entry.getValue().values().toArray(IntVar[]::new)),
                        assignments.get(entry.getKey()).get(card.userCardId()));
                }
                for (CalculationRule rule : allRules) {
                    if (readyOnly && !rule.ruleEngineReady()) continue;
                    if (!supported(rule, card.previousMonthSpend())) {
                        notes.add("건별 금액으로 확정할 수 없는 혜택은 월간 최적화에서 제외했습니다.");
                        continue;
                    }
                    boolean prefer = "PREFER_HIGHER".equals(rule.ruleMode());
                    boolean base = rule.ruleMode() == null || "BASE".equals(rule.ruleMode());
                    List<LinearArgument> terms = new ArrayList<>();
                    long maximum = 0;
                    for (BenefitPurchase purchase : input.forecastPurchases()) {
                        long value = benefitValue(rule, purchase);
                        if (value == 0) continue;
                        Map<Long, BoolVar> choices = preferred.getOrDefault(purchase.id(), Map.of());
                        if (prefer) {
                            terms.add(LinearExpr.term(choices.get(rule.id()), value));
                        } else {
                            terms.add(LinearExpr.term(assignments.get(purchase.id()).get(card.userCardId()), value));
                            if (base) {
                                // 우대 규칙을 쓰는 거래에서는 기본 규칙 혜택을 뺀다.
                                for (BoolVar choice : choices.values()) {
                                    terms.add(LinearExpr.term(choice, -value));
                                }
                            }
                        }
                        maximum = Math.addExact(maximum, value);
                    }
                    if (terms.isEmpty()) continue;
                    IntVar raw = model.newIntVar(0, maximum,
                        "raw_" + card.userCardId() + "_" + rule.id());
                    model.addEquality(raw, LinearExpr.sum(terms.toArray(LinearArgument[]::new)));
                    IntVar reward = raw;
                    if (rule.monthlyLimit() != null) {
                        long remaining = Math.max(0, rule.monthlyLimit()
                            - usedByRule.getOrDefault(String.valueOf(rule.id()), 0L));
                        reward = model.newIntVar(0, Math.min(maximum, remaining),
                            "rule_cap_" + card.userCardId() + "_" + rule.id());
                        model.addMinEquality(reward, new LinearArgument[] {raw, model.newConstant(remaining)});
                        maximum = Math.min(maximum, remaining);
                    }
                    String group = rule.capGroupId();
                    if (group == null || group.isBlank()) {
                        rewards.add(reward);
                    } else {
                        groups.computeIfAbsent(group, ignored -> new ArrayList<>()).add(reward);
                        groupMaxima.merge(group, maximum, Math::addExact);
                        if (rule.sharedMonthlyLimit() != null) {
                            groupCaps.merge(group, rule.sharedMonthlyLimit(), Math::min);
                        }
                    }
                }
                for (Map.Entry<String, List<IntVar>> group : groups.entrySet()) {
                    long maximum = groupMaxima.get(group.getKey());
                    IntVar raw = model.newIntVar(0, maximum,
                        "shared_raw_" + card.userCardId() + "_" + group.getKey());
                    model.addEquality(raw, LinearExpr.sum(group.getValue().toArray(IntVar[]::new)));
                    Long cap = groupCaps.get(group.getKey());
                    if (cap == null) {
                        rewards.add(raw);
                    } else {
                        long remaining = Math.max(0, cap - usedByGroup.getOrDefault(group.getKey(), 0L));
                        IntVar limited = model.newIntVar(0, Math.min(maximum, remaining),
                            "shared_cap_" + card.userCardId() + "_" + group.getKey());
                        model.addMinEquality(limited, new LinearArgument[] {raw, model.newConstant(remaining)});
                        rewards.add(limited);
                    }
                }
            }
            // 혜택 합계가 먼저이고, 혜택이 같은 배분 중에서만 예상 거래를 원래 쓰던 카드에 두는 쪽을 고른다.
            // 혜택에 곱하는 값(scale)이 "원래 카드에 둔 금액"의 최댓값보다 크므로, 혜택이 1원이라도 더 큰 배분이 항상 먼저다.
            long totalForecast = input.forecastPurchases().stream().mapToLong(BenefitPurchase::amount).sum();
            List<LinearArgument> objective = new ArrayList<>();
            List<Long> weights = new ArrayList<>();
            // 목적함수의 상한은 (보상 변수 상한의 합 x 배율 + 원래 카드에 둔 금액)이다. 이 값이 long 범위를 넘을 수 있으면
            // 솔버가 모델을 거부하므로, 그럴 때는 보조 기준 없이 혜택만 최대화한다.
            long rewardBound = 0;
            boolean boundKnown = true;
            try {
                for (IntVar reward : rewards) {
                    rewardBound = Math.addExact(rewardBound, reward.getDomain().max());
                }
            } catch (ArithmeticException e) {
                boundKnown = false;
            }
            boolean prefer = !input.preferredCardByForecast().isEmpty() && totalForecast > 0
                && boundKnown && preferenceFits(rewardBound, totalForecast);
            long scale = prefer ? totalForecast + 1 : 1;
            for (IntVar reward : rewards) {
                objective.add(reward);
                weights.add(scale);
            }
            if (prefer) {
                for (BenefitPurchase purchase : input.forecastPurchases()) {
                    Long preferredCard = input.preferredCardByForecast().get(purchase.id());
                    BoolVar onPreferred = preferredCard == null ? null
                        : assignments.get(purchase.id()).get(preferredCard);
                    if (onPreferred != null && purchase.amount() > 0) {
                        objective.add(onPreferred);
                        weights.add(purchase.amount());
                    }
                }
            }
            model.maximize(objective.isEmpty() ? model.newConstant(0)
                : LinearExpr.weightedSum(objective.toArray(LinearArgument[]::new),
                    weights.stream().mapToLong(Long::longValue).toArray()));
            double remaining = input.timeLimit().toNanos() / 1_000_000_000.0
                - (System.nanoTime() - started) / 1_000_000_000.0;
            if (remaining <= 0) {
                return PlanStrategyResult.failure(null, elapsed(started), "계산 시간 제한을 넘었습니다.");
            }
            CpSolver solver = new CpSolver();
            solver.getParameters().setMaxTimeInSeconds(remaining);
            solver.getParameters().setNumSearchWorkers(1);
            solver.getParameters().setRandomSeed(1);
            CpSolverStatus status = solver.solve(model);
            if (status != CpSolverStatus.OPTIMAL && status != CpSolverStatus.FEASIBLE) {
                return PlanStrategyResult.failure(status == CpSolverStatus.INFEASIBLE ? SolverStatus.INFEASIBLE : null,
                    elapsed(started), "시간 안에 카드 배분 결과를 찾지 못했습니다: " + status);
            }

            List<Allocation> allocations = new ArrayList<>();
            boolean confirmedOnly = readyOnly;
            for (CardInput card : cards) {
                List<BenefitPurchase> assigned = new ArrayList<>(input.approvedPurchasesByCard()
                    .getOrDefault(card.userCardId(), List.of()));
                for (BenefitPurchase purchase : input.forecastPurchases()) {
                    BoolVar chosen = assignments.get(purchase.id()).get(card.userCardId());
                    if (chosen != null && solver.value(chosen) == 1) assigned.add(purchase);
                }
                Map<SpendingCategory, Long> spend = new EnumMap<>(SpendingCategory.class);
                assigned.forEach(purchase -> spend.merge(purchase.category(), purchase.amount(), Math::addExact));
                if (spend.isEmpty()) continue;
                Map<SpendingCategory, Long> benefit = new EnumMap<>(SpendingCategory.class);
                (preloadedRules == null
                    ? calculator.calculatePurchases(card.cardProductId(), assigned, card.previousMonthSpend())
                    : calculator.calculatePurchases(card.cardProductId(), assigned, card.previousMonthSpend(),
                        preloadedRules.get(card.cardProductId()))).values()
                    .forEach(value -> {
                        value.benefitByCategory().forEach((category, amount) ->
                            benefit.merge(category, amount, Math::addExact));
                        notes.addAll(value.notes());
                    });
                for (Map.Entry<SpendingCategory, Long> entry : spend.entrySet()) {
                    allocations.add(new Allocation(card.userCardId(), entry.getKey(), entry.getValue(),
                        benefit.getOrDefault(entry.getKey(), 0L)));
                }
            }
            notes.add("최적성 상태는 건별 금액·비율·월 한도·공유 한도로 만든 모델에만 적용됩니다.");
            PlanStrategyResult result = PlanStrategyResult.success(allocations,
                status == CpSolverStatus.OPTIMAL ? SolverStatus.OPTIMAL : SolverStatus.FEASIBLE,
                elapsed(started), confirmedOnly, new ArrayList<>(notes));
            if (!result.violations(input).isEmpty()) {
                return PlanStrategyResult.failure(null, elapsed(started), "배분 결과가 확정 예산과 맞지 않습니다.");
            }
            Map<Long, Long> selectedCards = new HashMap<>();
            for (BenefitPurchase purchase : input.forecastPurchases()) {
                for (Map.Entry<Long, BoolVar> option : assignments.get(purchase.id()).entrySet()) {
                    if (solver.value(option.getValue()) == 1) {
                        selectedCards.put(purchase.id(), option.getKey());
                        break;
                    }
                }
            }
            onAssignments.accept(Map.copyOf(selectedCards));
            return result;
        } catch (ArithmeticException | IllegalArgumentException e) {
            return PlanStrategyResult.failure(null, elapsed(started), "혜택 수치로 모델을 만들 수 없습니다.");
        } catch (LinkageError e) {
            return PlanStrategyResult.failure(null, elapsed(started), "CP-SAT 실행 라이브러리를 불러오지 못했습니다.");
        }
    }

    /** 이 거래 한 건에 규칙을 적용했을 때의 혜택(원). 적용 대상이 아니거나 0원이면 0이다. */
    private static long benefitValue(CalculationRule rule, BenefitPurchase purchase) {
        if (!purchase.merchantIdentified() || purchase.category() == SpendingCategory.ETC || purchase.amount() == 0
            || (!rule.allMerchants() && !rule.categories().contains(purchase.category()))
            || (rule.perTransactionMinKrw() != null && purchase.amount() < rule.perTransactionMinKrw())
            // 결제 경로(오프라인 직접결제 등)와 해외 전용 조건은 최종 계산과 같은 기준으로 맞춘다.
            || !PurchaseRuleMatcher.matches(rule, purchase)) {
            return 0;
        }
        long value = rule.fixedAmount() != null ? rule.fixedAmount()
            : BigDecimal.valueOf(purchase.amount()).multiply(rule.ratePercent())
                .divide(BigDecimal.valueOf(100), 0, RoundingMode.FLOOR).longValueExact();
        return rule.perTransactionMaxKrw() == null ? value : Math.min(value, rule.perTransactionMaxKrw());
    }

    private static boolean supported(CalculationRule rule, long previousMonthSpend) {
        String mode = rule.ruleMode();
        boolean percentage = rule.fixedAmount() == null && rule.ratePercent() != null
            && rule.ratePercent().signum() >= 0;
        boolean fixed = rule.ratePercent() == null && rule.fixedAmount() != null
            && rule.fixedAmount() >= 0 && "PER_TRANSACTION".equals(rule.amountBasis());
        // 가맹점이 지정된 규칙도 쓴다. 예상 거래에 가맹점 이름이 있어서 benefitValue가 이름이 맞는 거래만 계산한다.
        return rule.id() != null && (percentage || fixed)
            && !"MILE".equals(rule.rewardUnit())
            && rule.dailyLimit() == null && rule.dailyCountLimit() == null
            && rule.monthlyCountLimit() == null && rule.annualCountLimit() == null
            && rule.eligibleSpendMonthlyLimit() == null
            && !("REPLACES_BASE".equals(mode) || "ANNUAL_BONUS".equals(mode))
            && (rule.previousMonthMinKrw() == null || previousMonthSpend >= rule.previousMonthMinKrw())
            && (rule.previousMonthMaxExclusiveKrw() == null
                || previousMonthSpend < rule.previousMonthMaxExclusiveKrw());
    }

    private static int elapsed(long started) {
        return (int) Math.min(Integer.MAX_VALUE, (System.nanoTime() - started) / 1_000_000);
    }
}
