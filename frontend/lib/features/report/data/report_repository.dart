import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../onboarding/data/card_repository.dart';
import '../../onboarding/domain/card_company.dart';
import '../../onboarding/domain/budget.dart';
import '../../onboarding/domain/owned_card.dart';
import '../../onboarding/domain/transaction.dart';
import '../domain/monthly_report.dart';

/// 월간 리포트 조회.
abstract interface class ReportRepository {
  /// 리포트를 볼 수 있는 달. 최근 달부터.
  Future<ReportMonths> fetchMonths();

  /// [month]의 리포트. 그 달 거래가 없으면 null.
  Future<MonthlyReport?> fetchReport(DateTime month);
}

class ApiReportRepository implements ReportRepository {
  const ApiReportRepository(this._api, this._cards);

  final ApiClient _api;
  final CardRepository _cards;

  @override
  Future<ReportMonths> fetchMonths() => _api.get(
    ApiPaths.reportMonths,
    parse: (data) {
      final json = Map<String, dynamic>.from(data as Map);
      return ReportMonths(
        months: [
          for (final value in json['months'] as List? ?? const [])
            DateTime.parse('$value-01'),
        ],
        defaultMonth: json['defaultMonth'] == null
            ? null
            : DateTime.parse("${json['defaultMonth']}-01"),
      );
    },
  );

  @override
  Future<MonthlyReport?> fetchReport(DateTime month) async {
    final data = await _api.get(
      ApiPaths.reports,
      query: {
        'month': '${month.year}-${month.month.toString().padLeft(2, '0')}',
      },
      parse: (value) => value,
    );
    if (data == null) return null;
    final json = Map<String, dynamic>.from(data as Map);
    final summary = Map<String, dynamic>.from(json['summary'] as Map);
    final comparison = json['comparison'] is Map
        ? Map<String, dynamic>.from(json['comparison'] as Map)
        : null;
    final missed = json['missedBenefit'] is Map
        ? Map<String, dynamic>.from(json['missedBenefit'] as Map)
        : null;
    final status = Map<String, dynamic>.from(
      json['dataStatus'] as Map? ?? const {},
    );
    final cards = {
      for (final card in await _cards.fetchCards(CardCompany.values))
        card.id: card,
    };
    OwnedCard? cardById(Object? id) => cards['$id'];
    SpendingCategory category(Object? code) =>
        SpendingCategory.values.firstWhere(
          (item) => item.code == code,
          orElse: () => SpendingCategory.etc,
        );
    CardBenefit? cardBenefit(Object? value) {
      if (value == null) return null;
      final item = Map<String, dynamic>.from(value as Map);
      final card = cardById(item['cardId']);
      return card == null
          ? null
          : CardBenefit(
              card: card,
              benefit: item['benefit'] as int?,
              spendAmount: item['spendAmount'] as int?,
              transactionCount: item['transactionCount'] as int?,
              estimatedBenefit: item['estimatedBenefit'] as int?,
            );
    }

    CategoryBenefit? categoryBenefit(Object? value) {
      if (value == null) return null;
      final item = Map<String, dynamic>.from(value as Map);
      return CategoryBenefit(
        category: category(item['category']),
        benefit: item['benefit'] as int?,
      );
    }

    final transactions = [
      for (final raw in missed?['transactions'] as List? ?? const [])
        Map<String, dynamic>.from(raw as Map),
    ];
    final increases =
        transactions.where((tx) => (tx['difference'] as int) > 0).toList()
          // 최근 거래가 위로, 같은 시각이면 놓친 금액이 큰 거래가 위로.
          ..sort((a, b) {
            final byTime = (b['approvedAt'] as String).compareTo(
              a['approvedAt'] as String,
            );
            if (byTime != 0) return byTime;
            final byBenefit = (b['difference'] as int).compareTo(
              a['difference'] as int,
            );
            if (byBenefit != 0) return byBenefit;
            return (a['transactionId'] as int).compareTo(
              b['transactionId'] as int,
            );
          });
    return MonthlyReport(
      month: DateTime.parse('${json['month']}-01'),
      inProgress: json['inProgress'] as bool? ?? false,
      collectionIncomplete: status['collectionIncomplete'] as bool? ?? false,
      collectionState: status['collectionState'] as String? ?? 'UNKNOWN',
      partial: status['partial'] as bool? ?? false,
      dataStatus: ReportDataStatus(
        totalCount: status['totalCount'] as int? ?? 0,
        calculatedCount: status['calculatedCount'] as int? ?? 0,
        collectionIncomplete: status['collectionIncomplete'] == true,
        unidentifiedCount: status['unidentifiedCount'] as int? ?? 0,
        unidentifiedAmount: status['unidentifiedAmount'] as int? ?? 0,
        unidentifiedEstimatedBenefit:
            status['unidentifiedEstimatedBenefit'] as int?,
      ),
      collectedFrom: status['collectedFrom'] == null
          ? null
          : DateTime.parse(status['collectedFrom'] as String),
      comparisonNote: comparison?['note'] as String?,
      sourceSnapshotDate: json['sourceSnapshotDate'] == null
          ? null
          : DateTime.parse(json['sourceSnapshotDate'] as String),
      nextMonthProposedBudget: switch (summary['nextMonthProposedBudget']) {
        final Map proposed => MonthlyBudget(
          month: DateTime(month.year, month.month + 1),
          total: proposed['total'] as int,
          byCategory: {
            for (final c in SpendingCategory.values) c: 0,
            for (final raw in proposed['byCategory'] as List)
              category((raw as Map)['category']): raw['amount'] as int,
          },
        ),
        _ => null,
      },
      summary: ReportSummary(
        receivedBenefit: summary['receivedBenefit'] as int?,
        expectedBenefit: summary['expectedBenefit'] as int?,
        bestCard: cardBenefit(summary['bestCard']),
        bestCategory: categoryBenefit(summary['bestCategory']),
        cardBenefits: (summary['cards'] as List? ?? const [])
            .map(cardBenefit)
            .whereType<CardBenefit>()
            .toList(),
        nextMonthAdjustments: [
          for (final value
              in summary['nextMonthAdjustments'] as List? ?? const [])
            BudgetAdjustment(
              category: category((value as Map)['category']),
              amount: value['amount'] as int,
            ),
        ],
      ),
      missed: missed == null
          ? null
          : MissedBenefits(
              total: missed['amount'] as int?,
              offsettingLoss: missed['offsettingLoss'] as int? ?? 0,
              // 혜택 대상: 실제 카드나 재배분 카드 중 하나라도 혜택이 있는 거래.
              // (서버가 "어느 보유카드로든 혜택이 있는 거래 수"를 주면 그 값으로 바꾼다)
              eligibleCount: transactions
                  .where(
                    (tx) =>
                        (tx['actualBenefit'] as int? ?? 0) > 0 ||
                        (tx['reallocatedBenefit'] as int? ?? 0) > 0,
                  )
                  .length,
              missedCount:
                  missed['betterTransactionCount'] as int? ?? increases.length,
              reasons: [
                for (final raw in missed['reasons'] as List? ?? const [])
                  if (MissedReason.values
                          .where(
                            (reason) => reason.code == (raw as Map)['reason'],
                          )
                          .firstOrNull
                      case final reason?)
                    MissedReasonAmount(
                      reason: reason,
                      amount: raw['amount'] as int,
                    ),
              ],
              transactions: [
                for (final tx in increases)
                  MissedTransaction(
                    merchantName:
                        tx['merchantName'] as String? ??
                        category(tx['category']).label,
                    category: category(tx['category']),
                    approvedAt: DateTime.parse(tx['approvedAt'] as String),
                    usedCard: cardById(tx['actualCardId']),
                    betterCard: cardById(tx['reallocatedCardId']),
                    missedBenefit: tx['difference'] as int,
                    spendAmount: tx['spendAmount'] as int?,
                    actualBenefit: tx['actualBenefit'] as int?,
                    reallocatedBenefit: tx['reallocatedBenefit'] as int?,
                    actualBenefitByRule: {
                      for (final entry
                          in (tx['actualBenefitByRule'] as Map? ?? {}).entries)
                        '${entry.key}': entry.value as int,
                    },
                    reallocatedBenefitByRule: {
                      for (final entry
                          in (tx['reallocatedBenefitByRule'] as Map? ?? {})
                              .entries)
                        '${entry.key}': entry.value as int,
                    },
                  ),
              ],
            ),
      gap: comparison == null
          ? null
          : BenefitGap(
              preJoin: comparison['mode'] == 'PRE_JOIN',
              actualBenefit: comparison['actualBenefit'] as int?,
              habitBenefit: comparison['habitBenefit'] as int?,
              optimalBenefit: comparison['reallocatedBenefit'] as int?,
              additionalBenefit: comparison['additionalBenefit'] as int?,
              maximumProven: comparison['maximumProven'] as bool? ?? false,
              optimizationStatus: comparison['optimizationStatus'] as String?,
              cardBasis: comparison['cardBasis'] as String?,
              improvementRate: (comparison['improvementRate'] as num?)
                  ?.toDouble(),
              cardTransitions: [
                for (final raw
                    in comparison['cardTransitions'] as List? ?? const [])
                  CardTransition(
                    fromCard: cardById((raw as Map)['fromCardId']),
                    toCard: cardById(raw['toCardId']),
                    transactionCount: raw['transactionCount'] as int,
                    spendAmount: raw['spendAmount'] as int,
                    benefitDifference: raw['benefitDifference'] as int,
                  ),
              ],
              changes: [
                for (final raw in comparison['categories'] as List? ?? const [])
                  if ((raw as Map)['difference'] != 0)
                    CategoryCardChange(
                      category: category(raw['category']),
                      fromCard: cardById(raw['fromCardId']),
                      toCard: cardById(raw['toCardId']),
                      gain: raw['difference'] as int,
                      otherTransitionCount:
                          raw['otherTransitionCount'] as int? ?? 0,
                      // 서버는 카드를 옮긴 거래가 없으면 두 카드 ID를 null로 준다.
                      moved:
                          raw['fromCardId'] != null && raw['toCardId'] != null,
                    ),
              ],
            ),
    );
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
          BudgetAdjustment(category: SpendingCategory.transport, amount: 13000),
          BudgetAdjustment(category: SpendingCategory.cafe, amount: 4000),
        ],
      ),
      missed: MissedBenefits(
        total: 2600,
        eligibleCount: 8,
        missedCount: 3,
        reasons: const [
          MissedReasonAmount(reason: MissedReason.otherCard, amount: 1760),
          MissedReasonAmount(reason: MissedReason.limitReached, amount: 420),
          MissedReasonAmount(
            reason: MissedReason.performanceShort,
            amount: 420,
          ),
        ],
        transactions: [
          MissedTransaction(
            merchantName: '아웃백',
            category: SpendingCategory.dining,
            approvedAt: DateTime(m.year, m.month, 17, 19, 30),
            usedCard: shinhan,
            betterCard: kb,
            missedBenefit: 1760,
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
      gap: BenefitGap(
        habitBenefit: 21600,
        optimalBenefit: 32400,
        actualBenefit: 29800,
        additionalBenefit: 10800,
        maximumProven: true,
        changes: [
          CategoryCardChange(
            category: SpendingCategory.dining,
            fromCard: kb,
            toCard: shinhan,
            gain: 5800,
          ),
          CategoryCardChange(
            category: SpendingCategory.shopping,
            fromCard: woori,
            toCard: kb,
            gain: 2900,
          ),
          CategoryCardChange(
            category: SpendingCategory.convenienceStore,
            fromCard: shinhan,
            toCard: kb,
            gain: 2100,
          ),
        ],
      ),
    );
  }
}
