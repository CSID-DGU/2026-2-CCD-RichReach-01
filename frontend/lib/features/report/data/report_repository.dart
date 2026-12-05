import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../onboarding/data/card_repository.dart';
import '../../onboarding/domain/card_company.dart';
import '../../onboarding/domain/owned_card.dart';
import '../../onboarding/domain/transaction.dart';
import '../domain/monthly_report.dart';

/// 월간 리포트 조회 (docs/api/report.md).
abstract interface class ReportRepository {
  /// 리포트를 볼 수 있는 달(최근 달부터)과 처음 보여줄 달.
  Future<ReportMonths> fetchMonths();

  /// [month]의 리포트. 그 달 거래가 없으면 null.
  Future<MonthlyReport?> fetchReport(DateTime month);
}

/// 백엔드 API로 월간 리포트를 읽는다 (백엔드 #422).
/// - 달 목록: `GET /api/reports/months`
/// - 리포트: `GET /api/reports?month=`. 지금은 월간 요약만 있고 `missed`, `gap`은 응답에 없다.
/// - 카드 이름·이미지: `GET /api/cards`에서 `cardId`로 찾는다. 목록에 없는 카드(해지 등)는 뺀다.
class ApiReportRepository implements ReportRepository {
  const ApiReportRepository(this._api, this._cards);

  final ApiClient _api;
  final CardRepository _cards;

  @override
  Future<ReportMonths> fetchMonths() => _api.get(
    ApiPaths.reportMonths,
    parse: (data) {
      final json = data as Map;
      return ReportMonths(
        months: [
          for (final code in json['months'] as List? ?? const [])
            ?_parseMonth(code),
        ],
        defaultMonth: _parseMonth(json['defaultMonth']),
      );
    },
  );

  @override
  Future<MonthlyReport?> fetchReport(DateTime month) async {
    final (json, cards) = await (
      _api.get(
        ApiPaths.reports,
        query: {'month': _monthCode(month)},
        parse: (data) => data as Map?,
      ),
      _cards.fetchCards(const []),
    ).wait;
    if (json == null) return null;
    final cardsById = {for (final card in cards) card.id: card};

    CardBenefit? card(Object? item) => switch (item) {
      final Map c => switch (cardsById['${c['cardId']}']) {
        final owned? => CardBenefit(card: owned, benefit: c['benefit'] as int?),
        null => null,
      },
      _ => null,
    };
    CategoryBenefit? category(Object? item) => switch (item) {
      final Map c => switch (_categories[c['category']]) {
        final category? => CategoryBenefit(
          category: category,
          benefit: c['benefit'] as int?,
        ),
        null => null,
      },
      _ => null,
    };

    final summary = json['summary'] as Map;
    final status = json['dataStatus'] as Map? ?? const {};
    return MonthlyReport(
      month: DateTime(month.year, month.month),
      inProgress: json['inProgress'] == true,
      dataStatus: ReportDataStatus(
        totalCount: status['totalCount'] as int? ?? 0,
        calculatedCount: status['calculatedCount'] as int? ?? 0,
        collectionIncomplete: status['collectionIncomplete'] == true,
      ),
      summary: ReportSummary(
        receivedBenefit: summary['receivedBenefit'] as int?,
        expectedBenefit: summary['expectedBenefit'] as int?,
        bestCard: card(summary['bestCard']),
        bestCategory: category(summary['bestCategory']),
        cardBenefits: [
          for (final item in summary['cards'] as List? ?? const []) ?card(item),
        ],
        nextMonthAdjustments: [
          for (final item
              in summary['nextMonthAdjustments'] as List? ?? const [])
            if (_categories[(item as Map)['category']] case final category?)
              BudgetAdjustment(
                category: category,
                amount: item['amount'] as int,
              ),
        ],
      ),
      // 놓친 혜택(missed)과 과거 비교(gap)는 서버가 아직 주지 않는다.
    );
  }

  static final _categories = {
    for (final c in SpendingCategory.values) c.code: c,
  };

  static String _monthCode(DateTime month) =>
      '${month.year}-${month.month.toString().padLeft(2, '0')}';

  /// `2026-11` → 2026년 11월 1일. 형식이 다르면 null.
  static DateTime? _parseMonth(Object? code) {
    if (code is! String) return null;
    final parts = code.split('-');
    if (parts.length != 2) return null;
    final [year, month] = parts.map(int.tryParse).toList();
    return year == null || month == null ? null : DateTime(year, month);
  }
}

/// 가짜 데이터 (Figma REPORT-01~03 예시 값). [currentMonth] 이전 3개월을 보여준다.
class FakeReportRepository implements ReportRepository {
  const FakeReportRepository({
    required this.currentMonth,
    this.delay = const Duration(milliseconds: 300),
  });

  final DateTime currentMonth;
  final Duration delay;

  @override
  Future<ReportMonths> fetchMonths() async {
    await Future<void>.delayed(delay);
    final months = [
      for (var i = 1; i <= 3; i++)
        DateTime(currentMonth.year, currentMonth.month - i),
    ];
    return ReportMonths(months: months, defaultMonth: months.first);
  }

  @override
  Future<MonthlyReport?> fetchReport(DateTime month) async {
    await Future<void>.delayed(delay);
    final m = DateTime(month.year, month.month);
    final [shinhan, kb, woori] = FakeCardRepository.sampleCards(const [
      CardCompany.shinhan,
      CardCompany.kb,
      CardCompany.woori,
    ]);
    return MonthlyReport(
      month: m,
      summary: ReportSummary(
        receivedBenefit: 29800,
        expectedBenefit: 32400,
        bestCard: CardBenefit(card: shinhan, benefit: 14200),
        bestCategory: const CategoryBenefit(
          category: SpendingCategory.dining,
          benefit: 11800,
        ),
        cardBenefits: [
          CardBenefit(card: shinhan, benefit: 14200),
          CardBenefit(card: kb, benefit: 9400),
          CardBenefit(card: woori, benefit: 6200),
        ],
        nextMonthAdjustments: const [
          BudgetAdjustment(category: SpendingCategory.shopping, amount: -20000),
          BudgetAdjustment(category: SpendingCategory.transport, amount: 15000),
        ],
      ),
      // 놓친 혜택 합계는 과거 비교의 O − A(32,400원 − 29,800원)와 같다.
      missed: MissedBenefits(
        total: 2600,
        eligibleCount: 8,
        missedCount: 3,
        reasons: const [
          MissedReasonAmount(reason: MissedReason.otherCard, amount: 1400),
          MissedReasonAmount(reason: MissedReason.limitReached, amount: 700),
          MissedReasonAmount(
            reason: MissedReason.performanceShort,
            amount: 500,
          ),
        ],
        transactions: [
          MissedTransaction(
            merchantName: '아웃백',
            category: SpendingCategory.dining,
            approvedAt: DateTime(m.year, m.month, 17, 19, 30),
            usedCard: shinhan,
            betterCard: kb,
            missedBenefit: 700,
          ),
          MissedTransaction(
            merchantName: 'GS25',
            category: SpendingCategory.convenienceStore,
            approvedAt: DateTime(m.year, m.month, 15, 12, 42),
            usedCard: kb,
            betterCard: shinhan,
            missedBenefit: 420,
          ),
          MissedTransaction(
            merchantName: 'GS25',
            category: SpendingCategory.convenienceStore,
            approvedAt: DateTime(m.year, m.month, 15, 8, 10),
            usedCard: kb,
            betterCard: shinhan,
            missedBenefit: 420,
          ),
        ],
      ),
      gap: _fakeGap(m, shinhan: shinhan, kb: kb, woori: woori),
    );
  }

  /// 가장 최근 달은 가입한 달(3칸 비교), 그 전 달은 가입 전(2칸 비교)으로 둔다.
  /// 업종별 차액의 합은 가입 후 O − B(10,800원), 가입 전 O − A(2,600원)와 같다.
  BenefitGap _fakeGap(
    DateTime month, {
    required OwnedCard shinhan,
    required OwnedCard kb,
    required OwnedCard woori,
  }) {
    final afterSignup = !month.isBefore(
      DateTime(currentMonth.year, currentMonth.month - 1),
    );
    return BenefitGap(
      afterSignup: afterSignup,
      habitBenefit: afterSignup ? 21600 : null,
      actualBenefit: 29800,
      optimalBenefit: 32400,
      changes: [
        CategoryCardChange(
          category: SpendingCategory.dining,
          fromCard: kb,
          toCard: shinhan,
          gain: afterSignup ? 5800 : 1400,
        ),
        CategoryCardChange(
          category: SpendingCategory.shopping,
          fromCard: woori,
          toCard: kb,
          otherCombinations: 1,
          gain: afterSignup ? 2900 : 700,
        ),
        CategoryCardChange(
          category: SpendingCategory.convenienceStore,
          kind: CardChangeKind.sameCard,
          gain: afterSignup ? 2100 : 500,
        ),
      ],
    );
  }
}
