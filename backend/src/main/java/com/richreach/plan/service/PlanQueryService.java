package com.richreach.plan.service;

import com.richreach.card.dto.OwnedCardResponse;
import com.richreach.card.service.OwnedCardQueryService;
import com.richreach.global.category.SpendingCategory;
import com.richreach.global.exception.BusinessException;
import com.richreach.global.exception.ErrorCode;
import com.richreach.plan.dto.PlanCategoriesResponse;
import com.richreach.plan.dto.PlanCreateRequest;
import com.richreach.plan.dto.PlanCreateRequest.CategoryBudget;
import com.richreach.plan.dto.PlanCategoriesResponse.CardAmount;
import com.richreach.plan.dto.PlanCategoriesResponse.CategoryPlan;
import com.richreach.plan.dto.PlanResponse;
import com.richreach.plan.dto.PlanResponse.CardTarget;
import com.richreach.plan.entity.MonthlyPlan;
import com.richreach.plan.config.PlanProperties;
import com.richreach.plan.entity.PlanCardAllocation;
import com.richreach.plan.entity.PlanJob;
import com.richreach.plan.entity.PlanStrategy;
import com.richreach.plan.entity.SpendingProfileItem;
import com.richreach.plan.repository.MonthlyPlanRepository;
import com.richreach.plan.repository.PlanCardAllocationRepository;
import com.richreach.plan.repository.PlanJobRepository;
import com.richreach.plan.repository.SpendingProfileItemRepository;
import com.richreach.transaction.service.TransactionSummaryService;
import java.time.Clock;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.OptionalLong;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 저장된 월간 플랜을 조회한다. 읽기만 하고 아무것도 바꾸지 않는다.
 *
 * <p>한 달에는 전략마다 플랜이 저장되어 있다. 사용자에게는 {@link PlanPrimarySelector}의 우선순위(CP_SAT, GREEDY,
 * EVEN_SPLIT, HABIT)로 고른 한 개만 보여 준다. 같은 전략의 플랜이 여럿이면 가장 최신 version을 쓴다. 카드 이름은 카드 서비스를
 * 거쳐서 읽는다. (카드의 엔티티와 리포지토리를 직접 읽지 않는다.) 금액은 소비 정보라서 로그에 남기지 않는다.
 *
 * <p>{@code baselineBenefit}은 HABIT(지금처럼 쓸 때) 플랜의 예상 혜택이다. HABIT 플랜이 없으면 비교할 기준이 없으므로
 * {@code baselineBenefit}과 {@code additionalBenefit}은 모두 {@code null}이다. (0으로 내리면 "추가 혜택 전부"로 보인다.)
 *
 * <p>다른 사용자의 플랜은 없는 플랜과 똑같이 {@code PLAN-001}이다. 존재 여부를 알려주지 않기 위해서다.
 */
@Service
@RequiredArgsConstructor
public class PlanQueryService {

    private final MonthlyPlanRepository plans;
    private final PlanCardAllocationRepository allocations;
    private final OwnedCardQueryService ownedCards;
    private final TransactionSummaryService transactions;
    private final PlanJobRepository jobs;
    private final SpendingProfileItemRepository profileItems;
    private final PlanProperties properties;
    private final Clock clock;

    /** 그 달에 보여줄 플랜. 월 형식이 틀리면 {@code COMMON-400}, 플랜이 없으면 {@code PLAN-001}이다. */
    @Transactional(readOnly = true)
    public PlanResponse getMonthlyPlan(long userId, String month) {
        String planMonth = PlanBudget.parseMonth(month).toString();
        Map<PlanStrategy, MonthlyPlan> latest = latestByStrategy(plans.findByUserIdAndPlanMonth(userId, planMonth));
        PlanStrategy primary = PlanPrimarySelector.select(latest.keySet())
            .orElseThrow(() -> new BusinessException(ErrorCode.PLAN_NOT_FOUND));
        MonthlyPlan plan = latest.get(primary);

        MonthlyPlan habit = latest.get(PlanStrategy.HABIT);
        Long baseline = habit == null ? null : habit.getExpectedBenefit();

        Map<Long, String> cardNames = cardNames(userId);
        Map<Long, Long> targetByCard = new LinkedHashMap<>();
        for (PlanCardAllocation allocation : allocations.findByPlanId(plan.getId())) {
            targetByCard.merge(allocation.getUserCardId(), allocation.getTargetAmount(), Long::sum);
        }
        List<CardTarget> cardTargets = targetByCard.entrySet().stream()
            .sorted(Map.Entry.<Long, Long>comparingByValue().reversed().thenComparing(Map.Entry.comparingByKey()))
            .map(entry -> new CardTarget(entry.getKey(), cardNames.get(entry.getKey()), entry.getValue())).toList();

        return new PlanResponse(plan.getId(), plan.getPlanMonth(), plan.getExpectedBenefit(), baseline,
            additionalBenefit(plan.getExpectedBenefit(), baseline), cardTargets,
            recalculationJobId(userId, planMonth), plan.effectiveRecommendationPreference(),
            confirmedBudget(plan.getProfileId()));
    }

    /**
     * 그 달에 보여줄 플랜에서 보유카드 한 장이 한 업종에 쓰기로 한 목표 금액(원). 월간 플랜의 카드별·업종별 목표(PLAN-02·03)와 같은
     * 값이다. 그 달의 플랜이 없으면 비어 있다. 플랜은 있는데 그 카드와 업종에 배분이 없으면 0이다. (플랜이 그 카드로 그 업종에 쓰지
     * 않기로 했다는 뜻이다) 읽기만 하고, 결제 후 플랜 변화를 안내하는 추천이 쓴다.
     */
    @Transactional(readOnly = true)
    public OptionalLong findCardCategoryTarget(long userId, YearMonth month, long userCardId,
                                               SpendingCategory category) {
        Map<PlanStrategy, MonthlyPlan> latest = latestByStrategy(plans.findByUserIdAndPlanMonth(userId,
            month.toString()));
        Optional<PlanStrategy> primary = PlanPrimarySelector.select(latest.keySet());
        if (primary.isEmpty()) {
            return OptionalLong.empty();
        }
        long target = allocations.findByPlanId(latest.get(primary.get()).getId()).stream()
            .filter(allocation -> allocation.getUserCardId().equals(userCardId) && allocation.getCategory() == category)
            .mapToLong(PlanCardAllocation::getTargetAmount).sum();
        return OptionalLong.of(target);
    }

    /**
     * 그 달에 보여줄 플랜의 예상 혜택(원). {@link #getMonthlyPlan}의 {@code expectedBenefit}과 같은 플랜(가장 최신 version)을 본다.
     * 그 달의 플랜이 없으면 비어 있다. 읽기만 하며 플랜을 만들거나 바꾸지 않는다. 리포트가 쓴다.
     */
    @Transactional(readOnly = true)
    public OptionalLong findExpectedBenefit(long userId, YearMonth month) {
        Map<PlanStrategy, MonthlyPlan> latest = latestByStrategy(plans.findByUserIdAndPlanMonth(userId,
            month.toString()));
        return PlanPrimarySelector.select(latest.keySet())
            .map(primary -> OptionalLong.of(latest.get(primary).getExpectedBenefit()))
            .orElseGet(OptionalLong::empty);
    }

    /**
     * 그 달에 보여줄 플랜에서 한 업종에 배분한 카드별 목표 금액(원). {@link #findCardCategoryTarget}과 같은 플랜을 본다. 플랜이
     * 없거나 그 업종의 배분이 없으면 비어 있다. 플랜 중심 카드 추천이 쓴다.
     */
    @Transactional(readOnly = true)
    public Map<Long, Long> findCategoryTargets(long userId, YearMonth month, SpendingCategory category) {
        Map<PlanStrategy, MonthlyPlan> latest = latestByStrategy(plans.findByUserIdAndPlanMonth(userId,
            month.toString()));
        Optional<PlanStrategy> primary = PlanPrimarySelector.select(latest.keySet());
        if (primary.isEmpty()) {
            return Map.of();
        }
        Map<Long, Long> targets = new LinkedHashMap<>();
        for (PlanCardAllocation allocation : allocations.findByPlanId(latest.get(primary.get()).getId())) {
            if (allocation.getCategory() == category) {
                targets.merge(allocation.getUserCardId(), allocation.getTargetAmount(), Long::sum);
            }
        }
        return targets;
    }

    /**
     * 그 달에 사용자가 확정한 예산(예정지출을 얹기 전). 그 달의 플랜이 없으면 비어 있다. 월 전환에서 이번 달 초안의 출발점(지난달 확정 예산)으로
     * 쓴다. 보여줄 플랜({@link PlanPrimarySelector})의 소비 프로필을 읽으므로 {@link #getMonthlyPlan}의 {@code confirmedBudget}과
     * 같은 값이다.
     */
    @Transactional(readOnly = true)
    public Optional<PlanCreateRequest.Budget> findConfirmedBudget(long userId, YearMonth month) {
        Map<PlanStrategy, MonthlyPlan> latest = latestByStrategy(plans.findByUserIdAndPlanMonth(userId,
            month.toString()));
        return PlanPrimarySelector.select(latest.keySet()).map(latest::get)
            .map(plan -> confirmedBudget(plan.getProfileId()));
    }

    /** 플랜의 소비 프로필은 예정지출을 얹기 전 확정 예산이다. 카드 목표액에서 역산하면 중복 반영된다. */
    private PlanCreateRequest.Budget confirmedBudget(long profileId) {
        Map<SpendingCategory, Long> amounts = new EnumMap<>(SpendingCategory.class);
        for (SpendingProfileItem item : profileItems.findByProfileId(profileId)) {
            amounts.put(item.getCategory(), item.getExpectedAmount());
        }
        List<CategoryBudget> categories = new ArrayList<>();
        long total = 0;
        for (SpendingCategory category : SpendingCategory.values()) {
            long amount = amounts.getOrDefault(category, 0L);
            categories.add(new CategoryBudget(category.name(), amount));
            total = Math.addExact(total, amount);
        }
        return new PlanCreateRequest.Budget(total, categories);
    }

    /** 플랜의 업종별 사용계획. 없거나 다른 사용자의 플랜이면 {@code PLAN-001}이다. */
    @Transactional(readOnly = true)
    public PlanCategoriesResponse getCategories(long userId, long planId) {
        MonthlyPlan plan = plans.findById(planId).filter(found -> found.getUserId().equals(userId))
            .orElseThrow(() -> new BusinessException(ErrorCode.PLAN_NOT_FOUND));

        Map<Long, String> cardNames = cardNames(userId);
        // 이번 달 사용 금액은 플랜의 월 기준이고, 카드와 업종별로 취소·환불을 뺀 값이다.
        Map<Long, Map<SpendingCategory, Long>> spent = transactions.cardCategorySpend(userId,
            YearMonth.parse(plan.getPlanMonth()));
        Map<SpendingCategory, List<PlanCardAllocation>> byCategory = new EnumMap<>(SpendingCategory.class);
        for (PlanCardAllocation allocation : allocations.findByPlanId(plan.getId())) {
            byCategory.computeIfAbsent(allocation.getCategory(), category -> new ArrayList<>()).add(allocation);
        }
        List<CategoryPlan> categories = byCategory.entrySet().stream().map(entry -> {
            List<CardAmount> cards = entry.getValue().stream()
                .sorted(Comparator.comparingLong(PlanCardAllocation::getTargetAmount).reversed()
                    .thenComparing(PlanCardAllocation::getUserCardId))
                .map(a -> new CardAmount(a.getUserCardId(), cardNames.get(a.getUserCardId()), a.getTargetAmount(),
                    spent.getOrDefault(a.getUserCardId(), Map.of()).getOrDefault(a.getCategory(), 0L),
                    a.getExpectedBenefit())).toList();
            return new CategoryPlan(entry.getKey(), cards.stream().mapToLong(CardAmount::targetAmount).sum(),
                cards.stream().mapToLong(CardAmount::spentAmount).sum(),
                cards.stream().mapToLong(CardAmount::expectedBenefit).sum(), cards);
        }).toList();
        return new PlanCategoriesResponse(plan.getId(), plan.getPlanMonth(), categories);
    }

    /** 그 달 플랜을 다시 계산하는 중인 작업의 ID. 진행 중인 것이 없거나 멈춘 것으로 보이는 작업이면 null이다. */
    private String recalculationJobId(long userId, String planMonth) {
        LocalDateTime now = LocalDateTime.now(clock);
        return jobs.findFirstByUserIdAndJobTypeAndPlanMonthAndStatusOrderByIdDesc(userId, PlanJob.TYPE_RECALCULATE,
            planMonth, PlanJob.STATUS_IN_PROGRESS).filter(job -> !job.isTimedOut(properties.timeout(), now))
            .map(PlanJob::getJobId).orElse(null);
    }

    /**
     * 플랜의 업종 하나의 사용계획(PLAN-03). 플랜에 그 업종의 배분이 없으면 오류가 아니라 목표와 혜택이 0이고 카드가 없는 빈
     * 응답이다. 업종 코드가 11개 업종이 아니면 {@code COMMON-400}, 없거나 다른 사용자의 플랜이면 {@code PLAN-001}이다.
     */
    @Transactional(readOnly = true)
    public PlanCategoriesResponse.CategoryPlan getCategory(long userId, long planId, String categoryCode) {
        SpendingCategory category = SpendingCategory.fromCode(categoryCode).orElseThrow(() -> new BusinessException(
            ErrorCode.INVALID_INPUT_VALUE, "지원하지 않는 업종입니다."));
        return getCategories(userId, planId).categories().stream().filter(plan -> plan.category() == category)
            .findFirst().orElseGet(() -> new PlanCategoriesResponse.CategoryPlan(category, 0, 0, 0, List.of()));
    }

    /** 추가 혜택. 비교할 기준(기존 예상)이 없으면 null이다. */
    static Long additionalBenefit(long expectedBenefit, Long baselineBenefit) {
        return baselineBenefit == null ? null : expectedBenefit - baselineBenefit;
    }

    /** 전략마다 가장 최신 version의 플랜만 남긴다. */
    static Map<PlanStrategy, MonthlyPlan> latestByStrategy(List<MonthlyPlan> found) {
        Map<PlanStrategy, MonthlyPlan> latest = new EnumMap<>(PlanStrategy.class);
        for (MonthlyPlan plan : found) {
            latest.merge(plan.getStrategy(), plan, (a, b) -> a.getVersion() >= b.getVersion() ? a : b);
        }
        return latest;
    }

    private Map<Long, String> cardNames(long userId) {
        Map<Long, String> names = new LinkedHashMap<>();
        for (OwnedCardResponse card : ownedCards.list(userId)) {
            names.put(card.cardId(), card.cardName());
        }
        return names;
    }

}
