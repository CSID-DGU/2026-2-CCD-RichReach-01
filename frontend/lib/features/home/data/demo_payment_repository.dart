import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../onboarding/domain/owned_card.dart';
import '../../onboarding/domain/transaction.dart';
import '../domain/spending_transaction.dart';

/// 시연용 결제 한 건. 카드 추천 결과에서 "이 카드로 결제하기"를 누르면 만든다.
class DemoPayment {
  const DemoPayment({
    required this.card,
    required this.merchantName,
    required this.category,
    required this.amount,
    required this.expectedBenefit,
    required this.approvedAt,
  });

  final OwnedCard card;

  /// 가맹점 이름 (예: "스타벅스"). 질문에서 찾지 못하면 업종 이름.
  final String merchantName;
  final SpendingCategory category;

  /// 원 단위 결제 금액
  final int amount;

  /// 원 단위 추천 화면의 예상 혜택 (가짜 데이터에서 거래별 혜택으로 쓴다)
  final int expectedBenefit;
  final DateTime approvedAt;
}

/// 시연용 결제를 거래내역에 더한다.
abstract interface class DemoPaymentRepository {
  Future<void> pay(DemoPayment payment);
}

/// `POST /api/transactions/demo` (백엔드에 요청한 시연용 API).
/// 서버가 동기화와 같은 방식으로 거래를 저장하고 이번 달 플랜을 다시 계산한다.
class ApiDemoPaymentRepository implements DemoPaymentRepository {
  const ApiDemoPaymentRepository(this._api);

  final ApiClient _api;

  @override
  Future<void> pay(DemoPayment payment) => _api.post(
    ApiPaths.demoPayment,
    body: {
      'cardId': int.tryParse(payment.card.id) ?? payment.card.id,
      'merchantName': payment.merchantName,
      'amount': payment.amount,
      'category': payment.category.code,
      'approvedAt': _localIso(payment.approvedAt),
    },
    parse: (_) {},
  );

  /// 서버 `LocalDateTime` 형식 (예: `2026-11-30T14:20:00`)
  static String _localIso(DateTime at) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${at.year}-${two(at.month)}-${two(at.day)}'
        'T${two(at.hour)}:${two(at.minute)}:${two(at.second)}';
  }
}

/// 가짜 데이터 모드의 시연 결제 기록. 가짜 사용 내역([FakeSpendingRepository])이 함께 읽는다.
class FakeDemoPayments {
  final _payments = <SpendingTransaction>[];

  /// 최근 결제부터
  List<SpendingTransaction> inMonth(DateTime month) => [
    for (final p in _payments.reversed)
      if (p.approvedAt.year == month.year && p.approvedAt.month == month.month)
        p,
  ];

  void add(DemoPayment payment) => _payments.add(
    SpendingTransaction(
      card: payment.card,
      merchantName: payment.merchantName,
      category: payment.category,
      amount: payment.amount,
      benefit: payment.expectedBenefit,
      approvedAt: payment.approvedAt,
    ),
  );
}

class FakeDemoPaymentRepository implements DemoPaymentRepository {
  const FakeDemoPaymentRepository(
    this._payments, {
    this.delay = const Duration(milliseconds: 400),
  });

  final FakeDemoPayments _payments;
  final Duration delay;

  @override
  Future<void> pay(DemoPayment payment) async {
    await Future<void>.delayed(delay);
    _payments.add(payment);
  }
}
