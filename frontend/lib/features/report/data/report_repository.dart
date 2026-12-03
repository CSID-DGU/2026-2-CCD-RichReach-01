import '../../onboarding/data/card_repository.dart';
import '../../onboarding/domain/card_company.dart';
import '../../onboarding/domain/transaction.dart';
import '../domain/monthly_report.dart';

/// 월간 리포트 조회. 서버 API가 없어 지금은 가짜 데이터만 있다 (API 형식 제안: docs/api/report.md).
abstract interface class ReportRepository {
  /// 리포트를 볼 수 있는 달. 최근 달부터.
  Future<List<DateTime>> fetchMonths();

  /// [month]의 리포트. 그 달 거래가 없으면 null.
  Future<MonthlyReport?> fetchReport(DateTime month);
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
  Future<List<DateTime>> fetchMonths() async {
    await Future<void>.delayed(delay);
    return [
      for (var i = 1; i <= 3; i++)
        DateTime(currentMonth.year, currentMonth.month - i),
    ];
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
      missed: MissedBenefits(
        total: 6200,
        eligibleCount: 8,
        missedCount: 3,
        reasons: const [
          MissedReasonAmount(reason: MissedReason.otherCard, amount: 3500),
          MissedReasonAmount(reason: MissedReason.limitReached, amount: 1700),
          MissedReasonAmount(
            reason: MissedReason.performanceShort,
            amount: 1000,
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
      gap: BenefitGap(
        habitBenefit: 21600,
        optimalBenefit: 32400,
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
