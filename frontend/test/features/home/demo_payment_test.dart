import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/network/api_config.dart';
import 'package:frontend/core/network/token_storage.dart';
import 'package:frontend/features/home/data/demo_payment_repository.dart';
import 'package:frontend/features/home/data/spending_repository.dart';
import 'package:frontend/features/onboarding/domain/card_company.dart';
import 'package:frontend/features/onboarding/domain/owned_card.dart';
import 'package:frontend/features/onboarding/domain/transaction.dart';

/// 요청을 기록하고 성공으로 답하는 가짜 서버.
class _FakeServer implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode({
        'success': true,
        'code': 'SUCCESS',
        'message': '',
        'data': {},
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _card = OwnedCard(
  id: '12',
  name: '노리 체크',
  company: CardCompany.kb,
  maskedNumber: '1234',
  type: CardType.check,
  analysisStatus: AnalysisStatus.available,
);

final _payment = DemoPayment(
  card: _card,
  merchantName: '스타벅스',
  category: SpendingCategory.cafe,
  amount: 5800,
  expectedBenefit: 580,
  approvedAt: DateTime(2026, 11, 30, 14, 20, 5),
);

void main() {
  test('시연 결제는 POST /api/transactions/demo로 카드·가맹점·금액·업종·시각을 보낸다', () async {
    final server = _FakeServer();
    final api = ApiClient.create(
      tokens: MemoryTokenStorage(
        const AuthTokens(accessToken: 'a', refreshToken: 'r'),
      ),
      onSessionExpired: () {},
      adapter: server,
    );

    await ApiDemoPaymentRepository(api).pay(_payment);

    final request = server.requests.single;
    expect(request.method, 'POST');
    expect(request.uri.path, ApiPaths.demoPayment);
    expect(request.data, {
      'cardId': 12,
      'merchantName': '스타벅스',
      'amount': 5800,
      'category': 'CAFE',
      'approvedAt': '2026-11-30T14:20:05',
    });
  });

  test('가짜 데이터 모드에서는 시연 결제가 그달 사용 내역 맨 앞과 요약에 더해진다', () async {
    final payments = FakeDemoPayments();
    final spending = FakeSpendingRepository(
      delay: Duration.zero,
      payments: payments,
    );
    final before = await spending.fetchHistory(DateTime(2026, 11));

    await FakeDemoPaymentRepository(
      payments,
      delay: Duration.zero,
    ).pay(_payment);

    final after = await spending.fetchHistory(DateTime(2026, 11));
    expect(after.transactions.first.merchantName, '스타벅스');
    expect(after.transactions.first.benefit, 580);
    expect(after.totalAmount, before.totalAmount + 5800);
    expect(after.count, before.count + 1);
    expect(after.totalBenefit, before.totalBenefit! + 580);

    final otherMonth = await spending.fetchHistory(DateTime(2026, 10));
    expect(otherMonth.count, before.count);
  });
}
