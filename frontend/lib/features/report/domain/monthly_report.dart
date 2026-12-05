import '../../onboarding/domain/owned_card.dart';
import '../../onboarding/domain/transaction.dart';

/// 리포트를 볼 수 있는 달과 처음 보여줄 달.
class ReportMonths {
  const ReportMonths({required this.months, required this.defaultMonth});

  /// 거래가 있는 달 (1일). 최근 달부터이고 이번 달도 들어 있다.
  final List<DateTime> months;

  /// 처음 보여줄 달. 가장 최근의 지난달이고, 없으면 이번 달. 거래가 없으면 null.
  final DateTime? defaultMonth;
}

/// 한 달 리포트 (REPORT-01~03). 금액은 모두 원 단위이고, 혜택은 카드 혜택 규칙으로 계산한 추정값이다.
/// 혜택이 null이면 "계산할 수 없음"이고 0원과 다르다.
class MonthlyReport {
  const MonthlyReport({
    required this.month,
    required this.summary,
    this.inProgress = false,
    this.dataStatus = const ReportDataStatus.complete(),
    this.missed,
    this.gap,
  });

  /// 리포트의 달 (1일)
  final DateTime month;

  /// 아직 끝나지 않은 달(이번 달)인지
  final bool inProgress;

  /// 계산에 쓴 거래의 범위
  final ReportDataStatus dataStatus;
  final ReportSummary summary;

  /// 놓친 혜택·과거 비교. 서버가 아직 계산하지 않으면 null.
  final MissedBenefits? missed;
  final BenefitGap? gap;
}

/// 리포트 계산에 쓴 거래의 범위.
class ReportDataStatus {
  const ReportDataStatus({
    required this.totalCount,
    required this.calculatedCount,
    required this.collectionIncomplete,
  });

  /// 모든 거래를 계산한 상태
  const ReportDataStatus.complete()
    : totalCount = 0,
      calculatedCount = 0,
      collectionIncomplete = false;

  /// 그 달의 유효 거래 수(전액 취소 제외)와, 그중 혜택을 계산한 거래 수
  final int totalCount;
  final int calculatedCount;

  /// 카드사에서 가져온 내역이 그 달 전체를 채우지 못했는지
  final bool collectionIncomplete;

  /// 계산하지 못한 거래가 있는지 (혜택 규칙이 없는 카드, 업종을 모르는 거래 등)
  bool get hasUncalculated => calculatedCount < totalCount;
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

  /// 그 달 실제로 쓴 카드 기준의 혜택 ("11월 달 받은 혜택"). 계산한 거래가 없으면 null.
  final int? receivedBenefit;

  /// 같은 소비를 플랜대로 나눴을 때의 예상 혜택. 모르면 null.
  final int? expectedBenefit;

  /// 가장 잘 활용한 카드·업종. 혜택이 없었으면 null.
  final CardBenefit? bestCard;
  final CategoryBenefit? bestCategory;

  /// 카드별 받은 혜택. 혜택이 큰 카드부터, 계산할 수 없는 카드는 뒤.
  final List<CardBenefit> cardBenefits;

  /// 다음 달 예산에 반영할 내용 (업종별 증감). 없으면 빈 목록.
  final List<BudgetAdjustment> nextMonthAdjustments;

  /// 예상 혜택 대비 받은 혜택 (0 이상). 예상 혜택을 모르면 null.
  double? get achievement => switch ((receivedBenefit, expectedBenefit)) {
    (final received?, final expected?) when expected > 0 => received / expected,
    _ => null,
  };
}

class CardBenefit {
  const CardBenefit({required this.card, required this.benefit});

  final OwnedCard card;

  /// 계산할 수 있는 혜택 규칙이 없는 카드면 null
  final int? benefit;
}

class CategoryBenefit {
  const CategoryBenefit({required this.category, required this.benefit});

  final SpendingCategory category;

  /// 계산한 거래가 없는 업종이면 null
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
  });

  /// 놓친 것으로 추정되는 혜택 합계
  final int total;

  /// 혜택을 받을 수 있었던 거래 수와, 그중 더 유리한 카드가 있었던 거래 수
  final int eligibleCount;
  final int missedCount;

  /// 놓친 원인별 금액. 금액이 큰 원인부터.
  final List<MissedReasonAmount> reasons;

  /// 놓친 거래. 놓친 금액이 큰 거래부터.
  final List<MissedTransaction> transactions;
}

/// 놓친 원인.
enum MissedReason {
  /// 더 유리한 다른 카드로 결제하지 않음
  otherCard('OTHER_CARD', '다른 카드 사용'),

  /// 쓴 카드의 월 혜택 한도를 이미 다 씀
  limitReached('LIMIT_REACHED', '혜택 한도 소진'),

  /// 쓴 카드의 전월 실적 조건을 채우지 못함
  performanceShort('PERFORMANCE_SHORT', '실적 미충족');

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
  });

  final String merchantName;
  final SpendingCategory category;
  final DateTime approvedAt;

  /// 실제로 쓴 카드와 더 유리했던 카드
  final OwnedCard usedCard;
  final OwnedCard betterCard;

  /// 더 유리한 카드로 결제했다면 더 받았을 혜택
  final int missedBenefit;
}

/// 최적 배분 계산 결과.
enum GapSolution {
  /// 최적해를 확인함 ("최대 예상 추가 혜택", "최적 배분 시")
  optimal,

  /// 실행 가능한 해만 있음 ("예상 추가 혜택", "재배분 시")
  feasible,

  /// 재배분 계산에 실패함 (비교 금액을 보여주지 않는다)
  failed,
}

/// REPORT-03 과거 비교 (Benefit Gap): 같은 달의 같은 거래를 다른 방식으로 결제했다면.
///
/// - 가입 후 리포트: 기존 사용 방식(B) · 실제 사용 카드 기준(A) · 최적 배분 시(O) 3칸, 차액은 O − B
/// - 가입 전 리포트(가입한 달보다 이전 달): 실제 사용 카드 기준(A) · 최적 배분 시(O) 2칸, 차액은 O − A.
///   개선율은 보여주지 않는다. 같은 O − A를 놓친 혜택(REPORT-02)도 쓴다.
///
/// 세 값 모두 카드 혜택 규칙으로 계산한 예상 혜택이고, 계산할 수 없으면 null이다.
class BenefitGap {
  const BenefitGap({
    required this.afterSignup,
    required this.habitBenefit,
    required this.actualBenefit,
    required this.optimalBenefit,
    required this.changes,
    this.solution = GapSolution.optimal,
  });

  /// 가입한 달 이후의 리포트인지 (기존 사용 방식과 비교한다)
  final bool afterSignup;

  /// B: 가입 전 카드 사용 방식대로 결제했을 때의 혜택. 가입 전 리포트는 null.
  final int? habitBenefit;

  /// A: 실제로 쓴 카드 기준의 혜택
  final int? actualBenefit;

  /// O: 최적(또는 실행 가능한) 배분의 혜택
  final int? optimalBenefit;
  final GapSolution solution;

  /// 업종별 카드 변경과 늘어나는 혜택 (업종의 O − 비교 기준). 늘어나는 혜택이 큰 업종부터.
  final List<CategoryCardChange> changes;

  /// 재배분 결과가 있는지. 없으면 비교 카드의 금액·그래프·업종별 예시를 숨긴다.
  bool get calculated =>
      solution != GapSolution.failed && optimalBenefit != null;

  /// 비교 기준: 가입 후는 B, 가입 전은 A. 계산할 수 없으면 null.
  int? get baseline => afterSignup ? habitBenefit : actualBenefit;

  /// 최적 배분이 비교 기준보다 작은 비정상 값 (비교할 수 없음으로 보여준다)
  bool get invalid => switch ((optimalBenefit, baseline)) {
    (final o?, final b?) => o < b,
    _ => false,
  };

  /// O − 비교 기준. 비교할 수 없으면 null.
  int? get gap => switch ((optimalBenefit, baseline)) {
    (final o?, final b?) when o >= b => o - b,
    _ => null,
  };

  /// 예상 개선율 (O − B) ÷ B. 가입 후 리포트에만 있고, B가 없거나 0원이면 null. 1을 넘을 수 있다.
  double? get improvement => switch ((gap, baseline)) {
    (final g?, final b?) when afterSignup && b > 0 => g / b,
    _ => null,
  };
}

/// 업종 하나의 카드 배분이 바뀌는 모양.
enum CardChangeKind {
  /// 한 카드에서 다른 카드로 (예: KB → 신한)
  switchCard,

  /// 같은 카드 안에서 한도 배분만 바뀜
  sameCard,

  /// 여러 카드로 배분이 바뀜
  multipleCards,
}

/// 업종 하나에서 카드를 바꾸면 늘어나는 혜택 (예: 음식·배달 KB → 신한 +5,800원).
class CategoryCardChange {
  const CategoryCardChange({
    required this.category,
    required this.gain,
    this.kind = CardChangeKind.switchCard,
    this.fromCard,
    this.toCard,
    this.otherCombinations = 0,
  });

  final SpendingCategory category;
  final CardChangeKind kind;

  /// 가장 많이 옮겨 간 카드 조합 ([CardChangeKind.switchCard]일 때)
  final OwnedCard? fromCard;
  final OwnedCard? toCard;

  /// 그 밖의 카드 조합 수 ("외 1개 조합")
  final int otherCombinations;

  /// 늘어나는 혜택. 줄어드는 업종은 음수.
  final int gain;
}
