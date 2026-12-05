import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app/app_route.dart';
import 'package:frontend/features/onboarding/domain/card_company.dart';
import 'package:frontend/features/onboarding/domain/owned_card.dart';
import 'package:frontend/features/onboarding/domain/transaction.dart';
import 'package:frontend/features/onboarding/presentation/budget_screen.dart';
import 'package:frontend/features/report/data/report_repository.dart';
import 'package:frontend/features/plan/data/monthly_plan_repository.dart';
import 'package:frontend/features/plan/domain/monthly_plan.dart';
import 'package:frontend/features/report/domain/monthly_report.dart';
import 'package:frontend/features/report/presentation/report_screen.dart';
import 'package:frontend/features/settings/data/connection_management_repository.dart';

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

/// 카드 이름이 아주 긴 놓친 거래를 돌려주는 저장소.
class _LongCardNames extends FakeReportRepository {
  _LongCardNames()
    : super(currentMonth: testCurrentMonth, delay: Duration.zero);

  static const _long = OwnedCard(
    id: 'LONG-1',
    name: '전남청년 문화복지카드(체크) 아주 아주 긴 카드 이름',
    company: CardCompany.nh,
    maskedNumber: '0001',
    type: CardType.check,
    analysisStatus: AnalysisStatus.available,
  );

  @override
  Future<MonthlyReport?> fetchReport(DateTime month) async {
    final report = (await super.fetchReport(month))!;
    final m = report.missed!;
    return MonthlyReport(
      month: report.month,
      summary: report.summary,
      gap: report.gap,
      missed: MissedBenefits(
        total: m.total,
        eligibleCount: m.eligibleCount,
        missedCount: m.missedCount,
        reasons: m.reasons,
        transactions: [
          MissedTransaction(
            merchantName: '아웃백',
            category: SpendingCategory.dining,
            approvedAt: DateTime(2026, 9, 17, 19, 30),
            usedCard: _long,
            betterCard: _long,
            missedBenefit: 700,
          ),
        ],
      ),
    );
  }
}

/// 서버처럼 이번 달 진행 중 리포트, 계산하지 못한 혜택, 놓친 혜택·과거 비교 없음을 돌려주는 저장소.
class _ServerLike extends FakeReportRepository {
  _ServerLike() : super(currentMonth: testCurrentMonth, delay: Duration.zero);

  static const _card = OwnedCard(
    id: 'NO-RULE',
    name: '규칙 없는 카드',
    company: CardCompany.nh,
    maskedNumber: '0001',
    type: CardType.check,
    analysisStatus: AnalysisStatus.available,
  );

  @override
  Future<ReportMonths> fetchMonths() async => ReportMonths(
    months: [testCurrentMonth, DateTime(2026, 9)],
    defaultMonth: testCurrentMonth,
  );

  @override
  Future<MonthlyReport?> fetchReport(DateTime month) async => MonthlyReport(
    month: month,
    inProgress: true,
    dataStatus: const ReportDataStatus(
      totalCount: 42,
      calculatedCount: 39,
      collectionIncomplete: false,
    ),
    summary: const ReportSummary(
      receivedBenefit: null,
      expectedBenefit: null,
      bestCard: null,
      bestCategory: null,
      cardBenefits: [CardBenefit(card: _card, benefit: null)],
      nextMonthAdjustments: [],
    ),
  );
}

/// 과거 비교만 [gap]으로 바꾼 저장소.
class _WithGap extends FakeReportRepository {
  _WithGap(this.gap)
    : super(currentMonth: testCurrentMonth, delay: Duration.zero);

  final BenefitGap gap;

  @override
  Future<MonthlyReport?> fetchReport(DateTime month) async {
    final report = (await super.fetchReport(month))!;
    return MonthlyReport(
      month: report.month,
      summary: report.summary,
      missed: report.missed,
      gap: gap,
    );
  }
}

/// 리포트를 볼 수 있는 달이 없는 저장소.
class _NoMonths extends FakeReportRepository {
  _NoMonths() : super(currentMonth: testCurrentMonth, delay: Duration.zero);

  @override
  Future<ReportMonths> fetchMonths() async =>
      const ReportMonths(months: [], defaultMonth: null);
}

/// 카드사 하나가 [status]인 연결 목록.
class _Connections implements ConnectionManagementRepository {
  const _Connections(this.status);

  final ConnectionStatus status;

  @override
  Future<List<ConnectedCompany>> fetchConnections() async => [
    ConnectedCompany(
      connectionId: 'c-1',
      company: CardCompany.kb,
      status: status,
      lastSyncedAt: null,
      cards: const [],
    ),
  ];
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
    // 다음 달(이번 달) 플랜이 이미 있으면 버튼을 숨긴다.
    expect(find.textContaining('플랜 만들기'), findsNothing);
    expect(find.textContaining('플랜 보기'), findsNothing);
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
    // 놓친 혜택은 과거 비교의 O − A와 같은 금액
    expect(findText('2,600원'), findsOneWidget);
    expect(findText('혜택 대상 8건 중 3건에서 더 유리한 카드가 있었어요.'), findsOneWidget);
    for (final reason in MissedReason.values) {
      expect(findText(reason.label), findsOneWidget);
    }
    expect(findText('아웃백'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(findText('과거 비교'));
    await tester.pumpAndSettle();
    expect(findText('+10,800원'), findsOneWidget);
    expect(find.bySemanticsLabel('예상 개선율 50%'), findsOneWidget);
    expect(findText('KB → 신한'), findsOneWidget);
    expect(findText('시뮬레이션 기준'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('REPORT-03: 가입 후 리포트는 3칸, 가입 전 리포트는 2칸과 안내 문장', (tester) async {
    await pumpAppAt(tester, AppRoute.report);
    await tester.tap(findText('과거 비교'));
    await tester.pumpAndSettle();

    // 9월(가입한 달): 기존 사용 방식 · 실제 사용 카드 기준 · 최적 배분 시, 안내 문장 없음
    expect(findText('기존 방식 대비 최대 예상 추가 혜택'), findsOneWidget);
    for (final label in ['기존 사용 방식', '실제 사용 카드 기준', '최적 배분 시']) {
      expect(findText(label), findsOneWidget);
    }
    expect(findText('29,800원'), findsOneWidget);
    expect(find.textContaining('더 받을 수 있었어요'), findsNothing);
    expect(findText('우리 → KB 외 1개 조합'), findsOneWidget);
    expect(findText('같은 카드 · 한도 배분 조정'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 8월(가입 전): 실제 사용 카드 기준 · 최적 배분 시, 안내 문장
    await tester.tap(findText('9월'));
    await tester.pumpAndSettle();
    await tester.tap(findText('2026년 8월'));
    await tester.pumpAndSettle();
    // 가입 전에도 Figma와 같은 Benefit Gap 카드 (제목·서브 안내·예상 개선율)
    expect(findText('Benefit Gap'), findsOneWidget);
    expect(findText('기존 방식 대비 최대 예상 추가 혜택'), findsOneWidget);
    expect(findText('+2,600원'), findsOneWidget);
    expect(findText('기존 사용 방식'), findsNothing);
    expect(findText('실제 사용 카드 기준'), findsOneWidget);
    expect(findText('최적 배분 시'), findsOneWidget);
    expect(
      findText('8월에 같은 소비를 카드루트 추천 방식으로 결제했다면, 혜택을 최대 2,600원 더 받을 수 있었어요.'),
      findsOneWidget,
    );
    // 2,600 ÷ 29,800 ≈ 9%
    expect(find.bySemanticsLabel('예상 개선율 9%'), findsOneWidget);
    // 시뮬레이션 기준은 가입 전후 모두 Figma 문구 그대로
    expect(find.textContaining('실제 과거 거래금액과 업종을 그대로 사용'), findsOneWidget);
    expect(find.textContaining('현재 연결된 카드 기준'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  Future<void> openGap(WidgetTester tester, BenefitGap gap) async {
    await pumpAppAt(tester, AppRoute.report, report: _WithGap(gap));
    await tester.tap(findText('과거 비교'));
    await tester.pumpAndSettle();
  }

  testWidgets('REPORT-03: 최적해 0원과 부분해 0원은 상태 문구', (tester) async {
    await openGap(
      tester,
      const BenefitGap(
        afterSignup: false,
        habitBenefit: null,
        actualBenefit: 29800,
        optimalBenefit: 29800,
        changes: [],
      ),
    );
    expect(findText('0원'), findsOneWidget);
    expect(findText('계산 범위에서 더 받을 수 있는 혜택이 없었어요.'), findsOneWidget);

    await openGap(
      tester,
      const BenefitGap(
        afterSignup: false,
        habitBenefit: null,
        actualBenefit: 29800,
        optimalBenefit: 29800,
        solution: GapSolution.feasible,
        changes: [],
      ),
    );
    expect(findText('기존 방식 대비 예상 추가 혜택'), findsOneWidget);
    expect(findText('추가 혜택을 확인하지 못했어요.'), findsOneWidget);
    expect(findText('재배분 시'), findsOneWidget);
  });

  testWidgets('REPORT-03: 재배분 결과가 없으면 비교 금액을 숨긴다', (tester) async {
    await openGap(
      tester,
      const BenefitGap(
        afterSignup: false,
        habitBenefit: null,
        actualBenefit: 29800,
        optimalBenefit: null,
        solution: GapSolution.failed,
        changes: [],
      ),
    );
    expect(findText('같은 소비에서 받을 수 있는 추가 혜택을\n아직 계산하지 못했어요.'), findsOneWidget);
    expect(findText('Benefit Gap'), findsNothing);
  });

  group('볼 수 있는 리포트 달이 없을 때', () {
    Future<void> pumpEmpty(WidgetTester tester, ConnectionStatus status) =>
        pumpAppAt(
          tester,
          AppRoute.report,
          report: _NoMonths(),
          connections: _Connections(status),
          settle: status != ConnectionStatus.syncing,
        );

    testWidgets('첫 동기화 중이면 불러오는 중 안내', (tester) async {
      await pumpEmpty(tester, ConnectionStatus.syncing);
      expect(findText('지난달 거래를 불러오고 있어요'), findsOneWidget);
      // 다시 확인하는 타이머가 끝나게 둔다.
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('동기화에 실패하면 다시 불러오기', (tester) async {
      await pumpEmpty(tester, ConnectionStatus.failed);
      expect(findText('지난달 거래를 모두 불러오지 못했어요'), findsOneWidget);
      expect(findText('다시 불러오기'), findsOneWidget);
    });

    testWidgets('동기화를 마쳤는데 거래가 없으면 빈 상태', (tester) async {
      await pumpEmpty(tester, ConnectionStatus.connected);
      expect(findText('연결한 카드에서 지난달 거래를 찾지 못했어요'), findsOneWidget);
    });
  });

  testWidgets('놓친 거래의 카드 이름이 길어도 날짜와 "사용했을 시"는 보인다', (tester) async {
    await pumpAppAt(tester, AppRoute.report, report: _LongCardNames());
    await tester.tap(findText('놓친 혜택'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(findText('아웃백'), 200);

    expect(findText('9월 17일'), findsOneWidget);
    expect(findText(' 사용했을 시'), findsOneWidget);
    final names = tester.widgetList<Text>(
      findText('전남청년 문화복지카드(체크) 아주 아주 긴 카드 이름'),
    );
    expect(names, hasLength(2));
    expect(names.every((t) => t.overflow == TextOverflow.ellipsis), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('다음 달이 이미 지난 달이면 플랜이 없어도 버튼을 숨긴다', (tester) async {
    await pumpAppAt(tester, AppRoute.report, monthlyPlan: _NoPlan());
    await tester.tap(findText('9월'));
    await tester.pumpAndSettle();
    await tester.tap(findText('2026년 8월'));
    await tester.pumpAndSettle();

    expect(findText('8월 리포트'), findsOneWidget);
    expect(find.textContaining('플랜 만들기'), findsNothing);
  });

  testWidgets('달 칩을 눌러 다른 달 리포트를 본다', (tester) async {
    await pumpAppAt(tester, AppRoute.report);

    await tester.tap(findText('9월'));
    await tester.pumpAndSettle();
    await tester.tap(findText('2026년 8월'));
    await tester.pumpAndSettle();

    expect(findText('8월 리포트'), findsOneWidget);
  });

  testWidgets('서버 리포트: 처음 달, 계산 범위 안내, 계산할 수 없는 혜택, 준비 중 탭', (tester) async {
    await pumpAppAt(tester, AppRoute.report, report: _ServerLike());

    // 처음 보여줄 달은 서버가 정한 달(이번 달)
    expect(findText('10월 리포트'), findsOneWidget);
    expect(
      findText(
        '10월은 아직 진행 중이라 오늘까지의 거래로 계산했어요.\n'
        '거래 42건 중 39건의 혜택을 계산했어요.',
      ),
      findsOneWidget,
    );
    expect(findText('계산할 수 없어요'), findsOneWidget);
    expect(findText('계산 불가'), findsOneWidget);
    // 예상 혜택을 모르면 예상 혜택과 달성률 도넛을 숨긴다.
    expect(find.textContaining('예상 혜택'), findsNothing);
    // 진행 중인 달의 다음 달은 이번 달이 아니라 플랜 버튼이 없다.
    expect(find.textContaining('플랜 만들기'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(findText('놓친 혜택'));
    await tester.pumpAndSettle();
    expect(findText('놓친 혜택 분석은 준비 중이에요.'), findsOneWidget);
    await tester.tap(findText('과거 비교'));
    await tester.pumpAndSettle();
    expect(findText('같은 소비에서 받을 수 있는 추가 혜택을\n아직 계산하지 못했어요.'), findsOneWidget);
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
    // 가입 후: O − B
    const after = BenefitGap(
      afterSignup: true,
      habitBenefit: 21600,
      actualBenefit: 29800,
      optimalBenefit: 32400,
      changes: [],
    );
    expect(after.gap, 10800);
    expect(after.improvement, 0.5);
    // 가입 전: O − A
    const before = BenefitGap(
      afterSignup: false,
      habitBenefit: null,
      actualBenefit: 21600,
      optimalBenefit: 32400,
      changes: [],
    );
    expect(before.gap, 10800);
    expect(before.improvement, 0.5);
    // 가입 후인데 B를 계산할 수 없으면 차액·개선율이 없다.
    const noHabit = BenefitGap(
      afterSignup: true,
      habitBenefit: null,
      actualBenefit: 29800,
      optimalBenefit: 32400,
      changes: [],
    );
    expect(noHabit.gap, isNull);
    expect(noHabit.improvement, isNull);
    // 기준이 0원이면 개선율은 없다. 최적이 기준보다 작으면 비정상.
    const zero = BenefitGap(
      afterSignup: false,
      habitBenefit: null,
      actualBenefit: 0,
      optimalBenefit: 100,
      changes: [],
    );
    expect(zero.gap, 100);
    expect(zero.improvement, isNull);
    const broken = BenefitGap(
      afterSignup: false,
      habitBenefit: null,
      actualBenefit: 500,
      optimalBenefit: 100,
      changes: [],
    );
    expect(broken.invalid, isTrue);
    expect(broken.gap, isNull);
    const unknown = ReportSummary(
      receivedBenefit: null,
      expectedBenefit: 32400,
      bestCard: null,
      bestCategory: null,
      cardBenefits: [],
      nextMonthAdjustments: [],
    );
    expect(unknown.achievement, isNull);
  });
}
