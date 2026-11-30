import '../../../core/formatters/korean_particle.dart';
import '../../../core/formatters/money_formatter.dart';
import '../../plan/domain/plan_details.dart';
import '../data/api_recommendation_repository.dart';
import '../domain/recommendation.dart';

/// 가짜 데이터 모드에서 카드 추천에 플랜 중심 카드를 붙인다 (RECOMMEND-02).
///
/// 실제 API는 서버가 `planRecommendation`으로 플랜 중심 카드를 준다(백엔드 #379). 가짜 저장소에는 그 값이 없어
/// 앱이 이번 달 월간 플랜의 업종 상세(PLAN-03)에서 **그 업종 목표가 가장 많이 남은 카드**를 고른다 (서버와 같은 기준).
/// - 예상 혜택: 서버 비교 목록(`alternatives`)의 그 카드 값, 없으면 0원. 혜택률은 혜택 ÷ 결제 금액.
/// - 즉시 할인 카드와 같거나, 결제 금액·플랜·남은 목표가 없으면 붙이지 않는다 (카드 한 장만 보여준다).
CardRecommendation withPlanPick(
  CardRecommendation recommendation,
  CategoryPlanDetail? plan,
) {
  final amount = recommendation.amount;
  if (amount == null || amount <= 0 || plan == null) return recommendation;

  final candidates = [
    ?plan.priorityCard,
    ...plan.alternativeCards,
  ].where((c) => c.card.selected && c.targetAmount - c.usedAmount > 0).toList();
  if (candidates.isEmpty) return recommendation;
  final pick = candidates.reduce(
    (a, b) =>
        b.targetAmount - b.usedAmount > a.targetAmount - a.usedAmount ? b : a,
  );
  if (pick.card.id == recommendation.card.id) return recommendation;

  final label = recommendation.category.label;
  final benefit =
      recommendation.alternatives
          .where((c) => c.card.id == pick.card.id)
          .firstOrNull
          ?.expectedBenefit ??
      0;
  final remaining = pick.targetAmount - pick.usedAmount;
  final after = remaining - amount;
  final best = recommendation.card.name;
  final planName = pick.card.name;

  return recommendation.withPlanPick(
    PlanPick(
      card: pick.card,
      expectedBenefit: benefit,
      benefitLabel: benefit > 0
          ? '$label ${ApiRecommendationRepository.percentLabel(benefit / amount * 100)} 혜택'
          : '$label 추가 혜택 없음',
      planImpact: after >= 0
          ? '$label 남은 목표 ${formatWon(remaining)} → ${formatWon(after)}'
          : '$label 남은 목표 ${formatWon(remaining)} → ${formatWon(-after)} 초과',
      reasons: [
        '이번 달 플랜에서 $label 목표가 ${formatWon(remaining)} 남은 카드예요.',
        after >= 0
            ? '이 카드로 결제해도 플랜 목표 안에서 쓸 수 있어요.'
            : '이 결제로 $label 목표를 ${formatWon(-after)} 넘겨요.',
      ],
    ),
    message: benefit >= recommendation.expectedBenefit
        ? '현재 플랜을 기준으로 $planName${subjectParticle(planName)} 가장 유리해요.'
        : '현재 플랜을 기준으로 $planName${subjectParticle(planName)} 가장 유리해요.\n'
              '이번 할인만 보면 $best${subjectParticle(best)} 더 커요.',
  );
}
