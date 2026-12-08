import '../../onboarding/domain/owned_card.dart';
import '../../onboarding/domain/budget.dart';
import '../../onboarding/domain/transaction.dart';

/// 리포트를 볼 수 있는 달과 서버가 정한 처음 보여줄 달.
class ReportMonths {
  const ReportMonths({required this.months, required this.defaultMonth});
  final List<DateTime> months;
  final DateTime? defaultMonth;
}

/// 실제 계산에 사용된 거래의 범위.
class ReportDataStatus {
  const ReportDataStatus({
    required this.totalCount,
    required this.calculatedCount,
    required this.collectionIncomplete,
    this.unidentifiedCount = 0,
    this.unidentifiedAmount = 0,
    this.unidentifiedEstimatedBenefit,
  });
  const ReportDataStatus.complete()
    : totalCount = 0,
      calculatedCount = 0,
      collectionIncomplete = false,
      unidentifiedCount = 0,
      unidentifiedAmount = 0,
      unidentifiedEstimatedBenefit = null;
  final int totalCount;
  final int calculatedCount;
  final bool collectionIncomplete;

  /// 가맹점을 확인하지 못한 거래 수와 순사용액 합계. 이 거래는 비교(REPORT-02·03)에서 빠진다.
  final int unidentifiedCount;
  final int unidentifiedAmount;

  /// 가맹점을 확인하지 못한 거래가 받았을 "전 가맹점 기본 적립"의 추정 합계.
  /// 받은 혜택에는 더하지 않는다. 적립 제외 거래가 섞여 있을 수 있어 실제보다 클 수 있다. 모르면 null.
  final int? unidentifiedEstimatedBenefit;
  bool get hasUncalculated => calculatedCount < totalCount;
}

/// 한 달 리포트 (REPORT-01~03). 금액은 모두 원 단위이고, 혜택은 카드 혜택 규칙으로 계산한 추정값이다.
class MonthlyReport {
  const MonthlyReport({
    required this.month,
    required this.summary,
    this.missed,
    this.gap,
    this.dataStatus = const ReportDataStatus.complete(),
    this.partial = false,
    this.inProgress = false,
    this.collectionIncomplete = false,
    this.collectionState = 'UNKNOWN',
    this.collectedFrom,
    this.comparisonNote,
    this.sourceSnapshotDate,
    this.nextMonthProposedBudget,
  });

  /// 리포트의 달 (1일)
  final DateTime month;
  final ReportSummary summary;
  final MissedBenefits? missed;
  final BenefitGap? gap;
  final ReportDataStatus dataStatus;
  final bool partial;
  final bool inProgress;
  final bool collectionIncomplete;
  final String collectionState;
  final DateTime? collectedFrom;
  final String? comparisonNote;
  final DateTime? sourceSnapshotDate;
  final MonthlyBudget? nextMonthProposedBudget;
}

/// REPORT-01 월간 요약.
class ReportSummary {
  const ReportSummary({
    required this.receivedBenefit,
    required this.expectedBenefit,
    required this.bestCard,
    required this.bestCategory,
    required this.cardBenefits,
    required this.nextMonthAdjustments,
  });

  /// 그 달 실제 거래로 계산한 혜택 ("11월 달 받은 혜택")
  final int? receivedBenefit;

  /// 그 달 플랜의 예상 혜택. 플랜이 없었으면 null.
  final int? expectedBenefit;

  /// 가장 잘 활용한 카드·업종. 혜택이 없었으면 null.
  final CardBenefit? bestCard;
  final CategoryBenefit? bestCategory;

  /// 카드별 받은 혜택. 혜택이 큰 카드부터.
  final List<CardBenefit> cardBenefits;

  /// 다음 달 예산에 반영할 내용 (업종별 증감). 없으면 빈 목록.
  final List<BudgetAdjustment> nextMonthAdjustments;

  /// 예상 혜택 달성률: 그 달 플랜 예상 혜택 대비 받은 혜택. 플랜이 없었거나 값을 모르면 null.
  double? get achievement => switch ((receivedBenefit, expectedBenefit)) {
    (final received?, final expected?) when expected > 0 => received / expected,
    _ => null,
  };

  /// 화면에 보여줄 예산 조정 제안. 변화가 큰 업종 [count]개를 1만 원 단위로 반올림하고, 0원이 되면 뺀다.
  List<BudgetAdjustment> topAdjustments({int count = 2}) {
    final rounded = [
      for (final a in nextMonthAdjustments)
        if ((a.amount / 10000).round() * 10000 case final amount
            when amount != 0)
          BudgetAdjustment(category: a.category, amount: amount),
    ]..sort((a, b) => b.amount.abs().compareTo(a.amount.abs()));
    return rounded.take(count).toList();
  }
}

class CardBenefit {
  const CardBenefit({
    required this.card,
    required this.benefit,
    this.spendAmount,
    this.transactionCount,
    this.estimatedBenefit,
  });

  final OwnedCard card;
  final int? benefit;
  final int? spendAmount;
  final int? transactionCount;

  /// 가맹점을 확인하지 못한 거래의 "전 가맹점 기본 적립" 추정. [benefit]에 들어 있지 않다. 모르면 null.
  final int? estimatedBenefit;
}

class CategoryBenefit {
  const CategoryBenefit({required this.category, required this.benefit});

  final SpendingCategory category;
  final int? benefit;
}

/// 다음 달 예산 조정 한 가지 (예: 쇼핑 -20,000원).
class BudgetAdjustment {
  const BudgetAdjustment({required this.category, required this.amount});

  final SpendingCategory category;

  /// 늘리면 양수, 줄이면 음수
  final int amount;
}

/// REPORT-02 놓친 혜택.
class MissedBenefits {
  const MissedBenefits({
    required this.total,
    required this.eligibleCount,
    required this.missedCount,
    required this.reasons,
    required this.transactions,
    this.offsettingLoss = 0,
  });

  /// 놓친 것으로 추정되는 혜택 합계
  final int? total;

  /// 혜택을 받을 수 있었던 거래 수와, 그중 더 유리한 카드가 있었던 거래 수
  final int eligibleCount;
  final int missedCount;

  /// 놓친 원인별 금액. 금액이 큰 원인부터.
  final List<MissedReasonAmount> reasons;

  /// 놓친 거래. 놓친 금액이 큰 거래부터.
  final List<MissedTransaction> transactions;
  final int offsettingLoss;
}

/// 놓친 원인.
enum MissedReason {
  /// 더 유리한 다른 카드로 결제하지 않음
  otherCard('OTHER_CARD', '다른 카드 사용'),

  /// 쓴 카드의 월 혜택 한도를 이미 다 씀
  limitReached('LIMIT_REACHED', '혜택 한도 소진'),

  /// 쓴 카드의 전월 실적 조건을 채우지 못함
  performanceShort('PERFORMANCE_SHORT', '실적 미충족'),
  unknown('UNKNOWN', '원인 확인 어려움');

  const MissedReason(this.code, this.label);

  final String code;
  final String label;
}

class MissedReasonAmount {
  const MissedReasonAmount({required this.reason, required this.amount});

  final MissedReason reason;
  final int amount;
}

/// 더 유리한 카드가 있었던 거래 한 건.
class MissedTransaction {
  const MissedTransaction({
    required this.merchantName,
    required this.category,
    required this.approvedAt,
    required this.usedCard,
    required this.betterCard,
    required this.missedBenefit,
    this.spendAmount,
    this.actualBenefit,
    this.reallocatedBenefit,
    this.actualBenefitByRule = const {},
    this.reallocatedBenefitByRule = const {},
  });

  final String merchantName;
  final SpendingCategory category;
  final DateTime approvedAt;

  /// 실제로 쓴 카드와 더 유리했던 카드
  final OwnedCard? usedCard;
  final OwnedCard? betterCard;

  /// 더 유리한 카드로 결제했다면 더 받았을 혜택
  final int missedBenefit;
  final int? spendAmount;
  final int? actualBenefit;
  final int? reallocatedBenefit;
  final Map<String, int> actualBenefitByRule;
  final Map<String, int> reallocatedBenefitByRule;
}

/// REPORT-03 과거 비교 (Benefit Gap): 같은 거래를 최적 플랜대로 결제했다면.
class BenefitGap {
  const BenefitGap({
    required this.habitBenefit,
    required this.optimalBenefit,
    required this.changes,
    this.actualBenefit,
    this.preJoin = false,
    this.additionalBenefit,
    this.maximumProven = false,
    this.optimizationStatus,
    this.cardBasis,
    this.improvementRate,
    this.cardTransitions = const [],
  });

  /// 실제로 쓴 카드 그대로의 혜택 ("기존 카드 사용 습관")
  final int? habitBenefit;

  /// 같은 거래 금액과 업종을 최적 플랜대로 결제했을 때의 혜택 ("최적 플랜 적용 후")
  final int? optimalBenefit;

  final int? actualBenefit;
  final bool preJoin;
  final int? additionalBenefit;
  final bool maximumProven;
  final String? optimizationStatus;
  final String? cardBasis;
  final double? improvementRate;
  final List<CardTransition> cardTransitions;

  /// 업종별 카드 변경과 늘어나는 혜택. 늘어나는 혜택이 큰 업종부터.
  final List<CategoryCardChange> changes;

  int? get gap => additionalBenefit;

  /// 비교 기준(가입 후 B, 가입 전 A) 대비 늘어나는 비율 (0 이상). 기준을 모르거나 0원이면 null.
  /// 가입 전에는 서버가 개선율을 주지 않아 (O − A) ÷ A로 계산한다.
  double? get improvement {
    if (improvementRate case final rate?) return rate / 100;
    final baseline = preJoin ? actualBenefit : habitBenefit;
    return switch ((gap, baseline)) {
      (final g?, final b?) when b > 0 => g / b,
      _ => null,
    };
  }
}

class CardTransition {
  const CardTransition({
    required this.fromCard,
    required this.toCard,
    required this.transactionCount,
    required this.spendAmount,
    required this.benefitDifference,
  });

  final OwnedCard? fromCard;
  final OwnedCard? toCard;
  final int transactionCount;
  final int spendAmount;
  final int benefitDifference;
}

/// 업종 하나에서 카드를 바꾸면 늘어나는 혜택 (예: 외식 KB → 신한 +5,800원).
class CategoryCardChange {
  const CategoryCardChange({
    required this.category,
    required this.fromCard,
    required this.toCard,
    required this.gain,
    this.otherTransitionCount = 0,
    this.moved = true,
  });

  final SpendingCategory category;

  /// 가장 많이 옮겨 간 카드 조합. 보유카드 목록에 없는 카드(해지 등)면 null.
  final OwnedCard? fromCard;
  final OwnedCard? toCard;
  final int gain;
  final int otherTransitionCount;

  /// 이 업종에서 카드를 옮긴 거래가 있는지. 없으면 같은 카드 안에서 한도 배분만 바뀐 것이다.
  final bool moved;
}
