import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/onboarding/domain/card_company.dart';
import 'package:frontend/features/onboarding/domain/owned_card.dart';
import 'package:frontend/features/onboarding/domain/transaction.dart';
import 'package:frontend/features/plan/domain/plan_details.dart';
import 'package:frontend/features/recommendation/application/plan_pick.dart';
import 'package:frontend/features/recommendation/domain/recommendation.dart';
import 'package:frontend/features/recommendation/presentation/recommendation_views.dart';

OwnedCard _card(String id, String name) => OwnedCard(
  id: id,
  name: name,
  company: CardCompany.shinhan,
  maskedNumber: '000$id',
  type: CardType.check,
  analysisStatus: AnalysisStatus.available,
);

final _deepDream = _card('1', '신한 Deep Dream');
final _jeongseok = _card('2', '우리 카드의정석');
final _wesh = _card('3', 'KB My WE:SH');

/// 즉시 할인이 가장 큰 카드는 카드의정석(1,000원), Deep Dream은 500원.
CardRecommendation _recommendation({int? amount = 10000}) => CardRecommendation(
  message: '서버 문구',
  category: SpendingCategory.cafe,
  card: _jeongseok,
  expectedBenefit: 1000,
  benefitLabel: '카페 10% 혜택',
  performanceNote: '실적까지 62,000원 남음',
  reasons: const ['이번 결제로 늘어나는 예상 혜택이 가장 커요.'],
  alternatives: [
    CardComparison(card: _deepDream, expectedBenefit: 500),
    CardComparison(card: _wesh, expectedBenefit: 200),
  ],
  amount: amount,
);

CategoryCardPlan _plan(OwnedCard card, int target, int used) =>
    CategoryCardPlan(
      card: card,
      usedAmount: used,
      targetAmount: target,
      benefit: null,
    );

CategoryPlanDetail _detail(List<CategoryCardPlan> cards) => CategoryPlanDetail(
  category: SpendingCategory.cafe,
  budget: 150000,
  spentAmount: 0,
  priorityCard: cards.first,
  reasons: const [],
  alternativeCards: cards.skip(1).toList(),
);

void main() {
  test('플랜에서 그 업종 목표가 가장 많이 남은 카드를 플랜 중심 카드로 고른다', () {
    final result = withPlanPick(
      _recommendation(),
      _detail([
        _plan(_wesh, 50000, 45000), // 5,000원 남음
        _plan(_deepDream, 100000, 0), // 100,000원 남음
      ]),
    );

    final pick = result.planPick!;
    expect(pick.card, _deepDream);
    expect(pick.expectedBenefit, 500);
    expect(pick.benefitLabel, '카페 5% 혜택');
    expect(pick.planImpact, '카페 남은 목표 100,000원 → 90,000원');
    expect(pick.reasons.first, '이번 달 플랜에서 카페 목표가 100,000원 남은 카드예요.');
    expect(
      result.message,
      '현재 플랜을 기준으로 신한 Deep Dream이 가장 유리해요.\n'
      '이번 할인만 보면 우리 카드의정석이 더 커요.',
    );
    // 즉시 할인 중심 카드는 그대로
    expect(result.card, _jeongseok);
    expect(result.summary, '신한 Deep Dream을 추천했어요');
  });

  test('목표를 넘기면 초과 금액을, 비교 목록에 없으면 혜택 0원으로 보여준다', () {
    final other = _card('9', '다른 카드');
    final result = withPlanPick(
      _recommendation(amount: 30000),
      _detail([_plan(other, 30000, 10000)]),
    );

    final pick = result.planPick!;
    expect(pick.expectedBenefit, 0);
    expect(pick.benefitLabel, '카페 추가 혜택 없음');
    expect(pick.planImpact, '카페 남은 목표 20,000원 → 10,000원 초과');
    expect(pick.reasons.last, '이 결제로 카페 목표를 10,000원 넘겨요.');
  });

  test('즉시 할인 카드와 같거나, 금액·플랜·남은 목표가 없으면 한 장만 보여준다', () {
    expect(
      withPlanPick(
        _recommendation(),
        _detail([_plan(_jeongseok, 100000, 0)]),
      ).planPick,
      isNull,
    );
    expect(
      withPlanPick(
        _recommendation(amount: null),
        _detail([_plan(_deepDream, 100000, 0)]),
      ).planPick,
      isNull,
    );
    expect(withPlanPick(_recommendation(), null).planPick, isNull);
    expect(
      withPlanPick(
        _recommendation(),
        _detail([_plan(_deepDream, 100000, 100000)]),
      ).planPick,
      isNull,
    );
  });

  testWidgets('플랜 중심 카드 → 추천 이유 → 즉시 할인 중심 카드 순서로 보여준다', (tester) async {
    final result = withPlanPick(
      _recommendation(),
      _detail([_plan(_deepDream, 100000, 0)]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CardRecommendationView(
              recommendation: result,
              onOpenCard: (_) {},
            ),
          ),
        ),
      ),
    );

    final plan = tester.getTopLeft(find.text('플랜 중심 추천')).dy;
    final reasons = tester.getTopLeft(find.text('추천 이유')).dy;
    final instant = tester.getTopLeft(find.text('즉시 할인 중심')).dy;
    expect(plan < reasons && reasons < instant, isTrue);
    expect(find.text('카페 남은 목표 100,000원 → 90,000원'), findsOneWidget);
    // 플랜 중심 카드는 다른 카드 비교 목록에서 뺀다.
    expect(find.text('다른 카드와 비교'), findsOneWidget);
    expect(find.text('KB My WE:SH'), findsOneWidget);
    expect(find.text('신한 Deep Dream'), findsOneWidget);
  });
}
