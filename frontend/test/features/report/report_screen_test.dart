import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app/app_route.dart';
import 'package:frontend/features/onboarding/presentation/budget_screen.dart';
import 'package:frontend/features/plan/data/monthly_plan_repository.dart';
import 'package:frontend/features/plan/domain/monthly_plan.dart';
import 'package:frontend/features/report/domain/monthly_report.dart';
import 'package:frontend/features/report/presentation/report_screen.dart';

import '../../helpers/finders.dart';
import '../../helpers/pump_app.dart';

/// 이번 달 플랜이 없는 저장소.
class _NoPlan extends FakeMonthlyPlanRepository {
  _NoPlan()
    : super(
        currentMonth: testCurrentMonth,
        delay: Duration.zero,
        recalculateDelay: Duration.zero,
      );

  @override
  Future<MonthlyPlan?> fetchPlan(DateTime month) async => null;
}

void main() {
  testWidgets('REPORT-01 월간 요약: 지난달 받은 혜택·달성률·카드별 혜택', (tester) async {
    await pumpAppAt(tester, AppRoute.report);

    expect(find.byType(ReportScreen), findsOneWidget);
    // 테스트의 이번 달은 10월이라 가장 최근 리포트는 9월이다.
    expect(findText('9월 리포트'), findsOneWidget);
    expect(findText('9월 달 받은 혜택'), findsOneWidget);
    expect(findText('29,800원'), findsOneWidget);
    expect(find.bySemanticsLabel('예상 혜택 달성률 92%'), findsOneWidget);
    expect(findText('카드별 혜택'), findsOneWidget);
    expect(findText('쇼핑 예산 -20,000원 · 교통 예산 +15,000원'), findsOneWidget);
    // 이번 달 플랜이 있으면 보러 간다.
    expect(findText('10월 플랜 보기'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('이번 달 플랜이 없으면 "N월 플랜 만들기"로 예산 화면을 연다', (tester) async {
    await pumpAppAt(tester, AppRoute.report, monthlyPlan: _NoPlan());

    await tester.scrollUntilVisible(findText('10월 플랜 만들기'), 200);
    await tester.tap(findText('10월 플랜 만들기'));
    await tester.pumpAndSettle();
    expect(find.byType(BudgetScreen), findsOneWidget);
  });

  testWidgets('REPORT-02 놓친 혜택과 REPORT-03 과거 비교 탭', (tester) async {
    await pumpAppAt(tester, AppRoute.report);

    await tester.tap(findText('놓친 혜택'));
    await tester.pumpAndSettle();
    expect(findText('6,200원'), findsWidgets);
    expect(findText('혜택 대상 8건 중 3건에서 더 유리한 카드가 있었어요.'), findsOneWidget);
    for (final reason in MissedReason.values) {
      expect(findText(reason.label), findsOneWidget);
    }
    expect(findText('아웃백'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(findText('과거 비교'));
    await tester.pumpAndSettle();
    expect(findText('+10,800원'), findsOneWidget);
    expect(find.bySemanticsLabel('혜택 개선율 50%'), findsOneWidget);
    expect(findText('KB → 신한'), findsOneWidget);
    expect(findText('시뮬레이션 기준'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('달 칩을 눌러 다른 달 리포트를 본다', (tester) async {
    await pumpAppAt(tester, AppRoute.report);

    await tester.tap(findText('9월'));
    await tester.pumpAndSettle();
    await tester.tap(findText('2026년 8월'));
    await tester.pumpAndSettle();

    expect(findText('8월 리포트'), findsOneWidget);
  });

  test('달성률과 개선율', () {
    const summary = ReportSummary(
      receivedBenefit: 29800,
      expectedBenefit: 32400,
      bestCard: null,
      bestCategory: null,
      cardBenefits: [],
      nextMonthAdjustments: [],
    );
    expect(summary.achievement, closeTo(0.92, 0.01));
    const gap = BenefitGap(
      habitBenefit: 21600,
      optimalBenefit: 32400,
      changes: [],
    );
    expect(gap.gap, 10800);
    expect(gap.improvement, 0.5);
    const none = BenefitGap(habitBenefit: 0, optimalBenefit: 100, changes: []);
    expect(none.improvement, isNull);
  });
}
