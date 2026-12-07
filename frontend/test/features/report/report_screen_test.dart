import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app/app_route.dart';
import 'package:frontend/core/assets/app_assets.dart';
import 'package:frontend/core/widgets/word_wrap_text.dart';
import 'package:frontend/features/onboarding/domain/card_company.dart';
import 'package:frontend/features/onboarding/domain/owned_card.dart';
import 'package:frontend/features/onboarding/domain/transaction.dart';
import 'package:frontend/features/onboarding/presentation/budget_screen.dart';
import 'package:frontend/features/report/data/report_repository.dart';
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

/// 거래가 전부 가맹점 미확인인 카드가 있는 리포트. [incomplete]면 거래를 일부만 수집한 달.
class _EstimatedBenefit extends FakeReportRepository {
  _EstimatedBenefit({this.incomplete = false})
    : super(currentMonth: testCurrentMonth, delay: Duration.zero);

  final bool incomplete;

  @override
  Future<MonthlyReport?> fetchReport(DateTime month) async {
    final report = (await super.fetchReport(month))!;
    final s = report.summary;
    final last = s.cardBenefits.last;
    return MonthlyReport(
      month: report.month,
      collectionIncomplete: incomplete,
      dataStatus: const ReportDataStatus(
        totalCount: 10,
        calculatedCount: 8,
        collectionIncomplete: false,
        unidentifiedCount: 2,
        unidentifiedAmount: 90000,
        unidentifiedEstimatedBenefit: 1350,
      ),
      summary: ReportSummary(
        receivedBenefit: s.receivedBenefit,
        expectedBenefit: s.expectedBenefit,
        bestCard: s.bestCard,
        bestCategory: s.bestCategory,
        cardBenefits: [
          ...s.cardBenefits.take(s.cardBenefits.length - 1),
          CardBenefit(card: last.card, benefit: null, estimatedBenefit: 1350),
        ],
        nextMonthAdjustments: s.nextMonthAdjustments,
      ),
      missed: report.missed,
      gap: report.gap,
    );
  }
}

/// 그 달 플랜이 없어 예상 혜택을 모르는 리포트.
class _NoExpectedBenefit extends FakeReportRepository {
  _NoExpectedBenefit()
    : super(currentMonth: testCurrentMonth, delay: Duration.zero);

  @override
  Future<MonthlyReport?> fetchReport(DateTime month) async {
    final report = (await super.fetchReport(month))!;
    final s = report.summary;
    return MonthlyReport(
      month: report.month,
      summary: ReportSummary(
        receivedBenefit: s.receivedBenefit,
        expectedBenefit: null,
        bestCard: s.bestCard,
        bestCategory: s.bestCategory,
        cardBenefits: s.cardBenefits,
        nextMonthAdjustments: s.nextMonthAdjustments,
      ),
      missed: report.missed,
      gap: report.gap,
    );
  }
}

class _PreJoinReport extends FakeReportRepository {
  _PreJoinReport()
    : super(currentMonth: testCurrentMonth, delay: Duration.zero);

  @override
  Future<MonthlyReport?> fetchReport(DateTime month) async {
    final report = (await super.fetchReport(month))!;
    return MonthlyReport(
      month: report.month,
      summary: report.summary,
      missed: report.missed,
      gap: const BenefitGap(
        preJoin: true,
        actualBenefit: 29800,
        habitBenefit: null,
        optimalBenefit: 32400,
        additionalBenefit: 2600,
        maximumProven: true,
        cardBasis: 'CURRENT_CONNECTED_CARDS',
        changes: [],
      ),
    );
  }
}

class _PartialReport extends FakeReportRepository {
  _PartialReport()
    : super(currentMonth: testCurrentMonth, delay: Duration.zero);

  @override
  Future<MonthlyReport?> fetchReport(DateTime month) async {
    final report = (await super.fetchReport(month))!;
    return MonthlyReport(
      month: report.month,
      summary: report.summary,
      missed: report.missed,
      gap: report.gap,
      dataStatus: const ReportDataStatus(
        totalCount: 42,
        calculatedCount: 39,
        collectionIncomplete: false,
        unidentifiedCount: 3,
        unidentifiedAmount: 52000,
      ),
    );
  }
}

/// 업종별 변화에 줄어드는 업종, 카드를 옮기지 않은 업종, 해지된 카드가 섞인 리포트.
class _MixedChanges extends FakeReportRepository {
  _MixedChanges() : super(currentMonth: testCurrentMonth, delay: Duration.zero);

  @override
  Future<MonthlyReport?> fetchReport(DateTime month) async {
    final report = (await super.fetchReport(month))!;
    final g = report.gap!;
    final shinhan = g.changes.first.toCard;
    final kb = g.changes.first.fromCard;
    return MonthlyReport(
      month: report.month,
      summary: report.summary,
      gap: BenefitGap(
        habitBenefit: g.habitBenefit,
        actualBenefit: g.actualBenefit,
        optimalBenefit: g.optimalBenefit,
        additionalBenefit: g.additionalBenefit,
        maximumProven: true,
        changes: [
          CategoryCardChange(
            category: SpendingCategory.shopping,
            fromCard: kb,
            toCard: shinhan,
            gain: -700,
          ),
          const CategoryCardChange(
            category: SpendingCategory.convenienceStore,
            fromCard: null,
            toCard: null,
            gain: 1200,
            moved: false,
          ),
          CategoryCardChange(
            category: SpendingCategory.dining,
            fromCard: kb,
            toCard: shinhan,
            otherTransitionCount: 1,
            gain: 3000,
          ),
          // 옮긴 카드가 보유카드 목록에 없다 (해지 등)
          const CategoryCardChange(
            category: SpendingCategory.cafe,
            fromCard: null,
            toCard: null,
            gain: 2000,
          ),
          const CategoryCardChange(
            category: SpendingCategory.transport,
            fromCard: null,
            toCard: null,
            gain: 0,
            moved: false,
          ),
        ],
      ),
    );
  }
}

class _InProgressReport extends FakeReportRepository {
  _InProgressReport()
    : super(currentMonth: testCurrentMonth, delay: Duration.zero);

  @override
  Future<MonthlyReport?> fetchReport(DateTime month) async {
    final report = (await super.fetchReport(month))!;
    return MonthlyReport(
      month: report.month,
      summary: report.summary,
      inProgress: true,
    );
  }
}

void main() {
  testWidgets('진행 중인 달은 제목을 한 줄로 두고 계산 범위 안내로 알린다', (tester) async {
    await pumpAppAt(tester, AppRoute.report, report: _InProgressReport());

    expect(findText('2026년 9월 리포트'), findsOneWidget);
    expect(find.textContaining('집계 중'), findsNothing);
    expect(findText('9월은 아직 진행 중이라 오늘까지의 거래로 계산했어요.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('어떻게 달라지나요?: 늘어나는 업종만 큰 순, 카드 정보가 없으면 카드 배분 변경', (tester) async {
    await pumpAppAt(tester, AppRoute.report, report: _MixedChanges());
    await tester.tap(findText('과거 비교'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(findText('어떻게 달라지나요?'), 200);

    final dining = tester.getTopLeft(findText('+3,000원')).dy;
    final cafe = tester.getTopLeft(findText('+2,000원')).dy;
    final store = tester.getTopLeft(findText('+1,200원')).dy;
    expect(dining < cafe && cafe < store, isTrue);
    expect(findText('KB → 신한 외 1개 조합'), findsOneWidget);
    expect(findText('카드 배분 변경'), findsOneWidget);
    expect(findText('같은 카드 · 한도 배분 조정'), findsOneWidget);
    // 줄어들거나 그대로인 업종은 보이지 않는다.
    expect(find.textContaining('700원'), findsNothing);
    expect(findText(SpendingCategory.shopping.label), findsNothing);
    expect(findText(SpendingCategory.transport.label), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('계산 범위 안내는 요약 위에 앱 말투로 보여준다', (tester) async {
    await pumpAppAt(tester, AppRoute.report, report: _PartialReport());

    expect(findText('거래 42건 중 39건의 혜택을 계산했어요.'), findsOneWidget);
    expect(findText('혜택 금액 기준'), findsNothing);
    // 가맹점 미확인 거래 안내는 비교 탭(놓친 혜택·과거 비교)에만 보인다.
    const unidentified = '가맹점을 확인하지 못한 3건(52,000원)은 비교에서 제외했어요.';
    expect(findText(unidentified), findsNothing);
    await tester.tap(findText('놓친 혜택'));
    await tester.pumpAndSettle();
    expect(findText(unidentified), findsOneWidget);
    await tester.tap(findText('과거 비교'));
    await tester.pumpAndSettle();
    expect(findText(unidentified), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('가입 전 리포트도 Benefit Gap 카드(A/O 두 칸, O − A, 개선율)를 보여준다', (
    tester,
  ) async {
    await pumpAppAt(tester, AppRoute.report, report: _PreJoinReport());
    await tester.tap(findText('과거 비교'));
    await tester.pumpAndSettle();
    expect(findText('Benefit Gap'), findsOneWidget);
    expect(findText('기존 방식 대비 최대 예상 추가 혜택'), findsOneWidget);
    expect(findText('기존 사용 방식'), findsNothing);
    expect(findText('실제 사용 카드 기준'), findsOneWidget);
    expect(findText('최적 배분 시'), findsOneWidget);
    expect(findText('+2,600원'), findsOneWidget);
    // 서버가 개선율을 주지 않아도 (O − A) ÷ A = 2,600 ÷ 29,800 ≈ 9%
    expect(find.bySemanticsLabel('예상 개선율 9%'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is WordWrapText && w.data.endsWith('2,600원 더 받을 수 있었어요.'),
      ),
      findsOneWidget,
    );
    // 시뮬레이션 기준은 Figma 세 줄 그대로 (카드 기준·자료 기준일 줄 없음)
    await tester.scrollUntilVisible(findText('시뮬레이션 기준'), 200);
    expect(
      findText(
        '• 실제 과거 거래금액과 업종을 그대로 사용\n'
        '• 실적·월 한도와 정량화 가능한 혜택만 반영\n'
        '• 마일리지·라운지·바우처는 계산에서 제외',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('현재 연결된 카드 기준'), findsNothing);
    await tester.tap(findText('놓친 혜택'));
    await tester.pumpAndSettle();
    expect(findText('2,600원'), findsWidgets);
  });

  testWidgets('REPORT-01 월간 요약: 지난달 받은 혜택·달성률·카드별 혜택', (tester) async {
    await pumpAppAt(tester, AppRoute.report);

    expect(find.byType(ReportScreen), findsOneWidget);
    // 테스트의 이번 달은 10월이라 가장 최근 리포트는 9월이다.
    expect(findText('2026년 9월 리포트'), findsOneWidget);
    expect(findText('9월 달 받은 혜택'), findsOneWidget);
    expect(findText('29,800원'), findsOneWidget);
    expect(find.bySemanticsLabel('예상 혜택 달성률 92%'), findsOneWidget);
    expect(findText('카드별 혜택'), findsOneWidget);
    expect(findText('다음 달에 반영할 내용'), findsOneWidget);
    expect(findText('쇼핑 예산 -20,000원 · 교통 예산 +10,000원'), findsOneWidget);
    // 다음 달(이번 달) 플랜이 이미 있으면 플랜 버튼을 두지 않는다.
    expect(find.textContaining('플랜 만들기'), findsNothing);
    expect(find.textContaining('플랜 보기'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('거래가 전부 가맹점 미확인인 카드는 계산 불가 대신 기본 적립 추정을 보여준다', (tester) async {
    await pumpAppAt(tester, AppRoute.report, report: _EstimatedBenefit());

    expect(findText('약 1,350원'), findsOneWidget);
    expect(findText('계산 불가'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is WordWrapText && w.data.contains('기본 적립을 적용해 추정한 금액'),
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is Text && (w.data ?? '').contains('기본 적립은 약 1,350원으로 추정돼요'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('거래를 일부만 수집한 달은 기본 적립 추정을 보여주지 않는다', (tester) async {
    await pumpAppAt(
      tester,
      AppRoute.report,
      report: _EstimatedBenefit(incomplete: true),
    );

    expect(findText('계산 불가'), findsOneWidget);
    expect(find.textContaining('추정'), findsNothing);
  });

  testWidgets('그 달 플랜이 없어 달성률을 모르면 도넛 대신 카드 그림을 보여준다', (tester) async {
    await pumpAppAt(tester, AppRoute.report, report: _NoExpectedBenefit());

    expect(findText('9월 달 받은 혜택'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('예상 혜택 달성률')), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == AppAssets.firstPlanGeneration,
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('이번 달 플랜이 없으면 "N월 플랜 만들기"로 예산 화면을 연다', (tester) async {
    await pumpAppAt(tester, AppRoute.report, monthlyPlan: _NoPlan());

    await tester.scrollUntilVisible(findText('10월 플랜 만들기'), 200);
    await tester.tap(findText('10월 플랜 만들기'));
    await tester.pumpAndSettle();
    expect(find.byType(BudgetScreen), findsOneWidget);
    // 리포트 예산 제안 카드는 디자인이 나올 때까지 숨긴다.
    expect(findText('리포트의 다음 달 예산 제안'), findsNothing);
  });

  testWidgets('REPORT-02 놓친 혜택과 REPORT-03 과거 비교 탭', (tester) async {
    await pumpAppAt(tester, AppRoute.report);

    await tester.tap(findText('놓친 혜택'));
    await tester.pumpAndSettle();
    expect(findText('2,600원'), findsWidgets);
    expect(findText('혜택 대상 8건 중 3건에서 더 유리한 카드가 있었어요.'), findsOneWidget);
    for (final reason in [
      MissedReason.otherCard,
      MissedReason.limitReached,
      MissedReason.performanceShort,
    ]) {
      expect(findText(reason.label), findsOneWidget);
    }
    expect(findText('아웃백'), findsOneWidget);
    // 디자인이 없는 거래 상세 시트는 열지 않는다.
    await tester.tap(findText('아웃백'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(findText('과거 비교'));
    await tester.pumpAndSettle();
    expect(findText('Benefit Gap'), findsOneWidget);
    expect(findText('+10,800원'), findsOneWidget);
    expect(find.bySemanticsLabel('예상 개선율 50%'), findsOneWidget);
    expect(findText('달성'), findsNothing);
    expect(findText('카드 전환 상세'), findsNothing);
    expect(findText('KB → 신한'), findsOneWidget);
    expect(findText('시뮬레이션 기준'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('놓친 거래의 카드 이름이 길어도 날짜와 재배분 안내는 보인다', (tester) async {
    await pumpAppAt(tester, AppRoute.report, report: _LongCardNames());
    await tester.tap(findText('놓친 혜택'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(findText('아웃백'), 200);

    expect(findText('9월 17일'), findsOneWidget);
    expect(findText(' 같은 카드 재배분'), findsOneWidget);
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

    expect(findText('2026년 8월 리포트'), findsOneWidget);
    expect(find.textContaining('플랜 만들기'), findsNothing);
  });

  testWidgets('달 칩을 눌러 다른 달 리포트를 본다', (tester) async {
    await pumpAppAt(tester, AppRoute.report);

    await tester.tap(findText('9월'));
    await tester.pumpAndSettle();
    await tester.tap(findText('2026년 8월'));
    await tester.pumpAndSettle();

    expect(findText('2026년 8월 리포트'), findsOneWidget);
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
      additionalBenefit: 10800,
      changes: [],
    );
    expect(gap.gap, 10800);
    expect(gap.improvement, 0.5);
    const preJoin = BenefitGap(
      preJoin: true,
      actualBenefit: 20000,
      habitBenefit: null,
      optimalBenefit: 30000,
      additionalBenefit: 10000,
      changes: [],
    );
    expect(preJoin.improvement, 0.5);
    // 달성률은 플랜 예상 혜택 기준이라 재배분 계산 상태와 상관없이 보여 주고, 플랜이 없으면 숨긴다.
    const withPlan = ReportSummary(
      receivedBenefit: 15000,
      expectedBenefit: 20000,
      bestCard: null,
      bestCategory: null,
      cardBenefits: [],
      nextMonthAdjustments: [],
    );
    expect(withPlan.achievement, 0.75);
    const noPlan = ReportSummary(
      receivedBenefit: 15000,
      expectedBenefit: null,
      bestCard: null,
      bestCategory: null,
      cardBenefits: [],
      nextMonthAdjustments: [
        BudgetAdjustment(category: SpendingCategory.dining, amount: 4000),
        BudgetAdjustment(category: SpendingCategory.cafe, amount: -26000),
        BudgetAdjustment(category: SpendingCategory.shopping, amount: 12000),
        BudgetAdjustment(category: SpendingCategory.transport, amount: 9000),
      ],
    );
    expect(noPlan.achievement, isNull);
    // 예산 조정 제안은 1만 원 단위로 반올림해 변화가 큰 2개만 보여 준다.
    expect(noPlan.topAdjustments().map((a) => (a.category, a.amount)), [
      (SpendingCategory.cafe, -30000),
      (SpendingCategory.shopping, 10000),
    ]);
    const none = BenefitGap(habitBenefit: 0, optimalBenefit: 100, changes: []);
    expect(none.improvement, isNull);
  });
}
