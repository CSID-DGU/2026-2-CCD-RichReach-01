import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/network/api_config.dart';
import 'package:frontend/core/network/token_storage.dart';
import 'package:frontend/features/onboarding/data/card_repository.dart';
import 'package:frontend/features/onboarding/domain/card_company.dart';
import 'package:frontend/features/onboarding/domain/owned_card.dart';
import 'package:frontend/features/onboarding/domain/transaction.dart';
import 'package:frontend/features/report/data/report_repository.dart';

/// 요청을 기록하고 경로별로 정해 둔 `data`로 답하는 가짜 서버.
class _FakeServer implements HttpClientAdapter {
  _FakeServer(this.respond);

  final Object? Function(RequestOptions options) respond;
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
        'data': respond(options),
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

class _Cards implements CardRepository {
  const _Cards(this.cards);

  final List<OwnedCard> cards;

  @override
  Future<List<OwnedCard>> fetchCards(List<CardCompany> companies) async =>
      cards;

  @override
  Future<List<OwnedCard>> saveSelection(List<String> cardIds) async => cards;
}

OwnedCard _card(String id, String name) => OwnedCard(
  id: id,
  name: name,
  company: CardCompany.shinhan,
  maskedNumber: '000$id',
  type: CardType.check,
  analysisStatus: AnalysisStatus.available,
);

ApiReportRepository _repository(_FakeServer server) => ApiReportRepository(
  ApiClient.create(
    baseUrl: 'http://test',
    tokens: MemoryTokenStorage(
      const AuthTokens(accessToken: 'access', refreshToken: 'refresh'),
    ),
    onSessionExpired: () {},
    adapter: server,
  ),
  _Cards([_card('3', '신한 Deep Dream'), _card('4', '규칙 없는 카드')]),
);

/// 백엔드 #422 `GET /api/reports?month=2026-11` 응답 예시
final _report = {
  'month': '2026-11',
  'inProgress': false,
  'aggregatedAt': '2026-12-04T10:00:00',
  'dataStatus': {
    'partial': true,
    'totalCount': 42,
    'calculatedCount': 39,
    'unsupportedCardCount': 0,
    'unidentifiedCount': 1,
    'unidentifiedAmount': 12000,
    'unidentifiedEstimatedBenefit': 180,
    'noRuleCount': 2,
    'collectionIncomplete': false,
    'collectedFrom': '2026-09-01',
  },
  'confirmedOnly': true,
  'summary': {
    'receivedBenefit': 14200,
    'expectedBenefit': null,
    'bestCard': {
      'cardId': 3,
      'spendAmount': 410000,
      'transactionCount': 20,
      'benefit': 14200,
    },
    'bestCategory': {
      'category': 'DINING',
      'spendAmount': 230000,
      'transactionCount': 14,
      'benefit': 11800,
    },
    'cards': [
      {
        'cardId': 3,
        'spendAmount': 410000,
        'transactionCount': 20,
        'benefit': 14200,
      },
      // 보유카드 목록에 없는 카드(해지 등)는 뺀다.
      {'cardId': 99, 'spendAmount': 1000, 'transactionCount': 1, 'benefit': 0},
      {
        'cardId': 4,
        'spendAmount': 90000,
        'transactionCount': 22,
        'benefit': null,
        'estimatedBenefit': 180,
      },
    ],
    'categories': [],
    'nextMonthAdjustments': [],
  },
};

void main() {
  test('달 목록과 처음 보여줄 달', () async {
    final server = _FakeServer(
      (_) => {
        'months': ['2026-12', '2026-11', '2026-10'],
        'defaultMonth': '2026-11',
      },
    );

    final months = await _repository(server).fetchMonths();

    expect(server.requests.single.uri.path, ApiPaths.reportMonths);
    expect(months.months, [
      DateTime(2026, 12),
      DateTime(2026, 11),
      DateTime(2026, 10),
    ]);
    expect(months.defaultMonth, DateTime(2026, 11));
  });

  test('거래가 없으면 달 목록이 비고 처음 달은 null', () async {
    final months = await _repository(
      _FakeServer((_) => {'months': <String>[], 'defaultMonth': null}),
    ).fetchMonths();

    expect(months.months, isEmpty);
    expect(months.defaultMonth, isNull);
  });

  test('월간 요약: 카드 ID로 보유카드를 찾고, 계산할 수 없는 혜택은 null로 둔다', () async {
    final server = _FakeServer((_) => _report);

    final report = (await _repository(server).fetchReport(DateTime(2026, 11)))!;

    final request = server.requests.single.uri;
    expect(request.path, ApiPaths.reports);
    expect(request.queryParameters['month'], '2026-11');
    expect(report.month, DateTime(2026, 11));
    expect(report.inProgress, isFalse);
    expect(report.dataStatus.hasUncalculated, isTrue);
    expect(report.dataStatus.totalCount, 42);
    expect(report.dataStatus.calculatedCount, 39);
    expect(report.dataStatus.unidentifiedCount, 1);
    expect(report.dataStatus.unidentifiedAmount, 12000);

    final s = report.summary;
    expect(s.receivedBenefit, 14200);
    expect(s.expectedBenefit, isNull);
    expect(s.achievement, isNull);
    expect(s.bestCard!.card.name, '신한 Deep Dream');
    expect(s.bestCategory!.category, SpendingCategory.dining);
    expect(s.bestCategory!.benefit, 11800);
    expect([for (final c in s.cardBenefits) c.card.id], ['3', '4']);
    expect(s.cardBenefits.last.benefit, isNull);
    // 가맹점 미확인 거래의 기본 적립 추정 (받은 혜택에는 더하지 않는다)
    expect(s.cardBenefits.last.estimatedBenefit, 180);
    expect(s.cardBenefits.first.estimatedBenefit, isNull);
    expect(report.dataStatus.unidentifiedEstimatedBenefit, 180);
    expect(s.receivedBenefit, 14200);
    expect(s.nextMonthAdjustments, isEmpty);
    expect(report.missed, isNull);
    expect(report.gap, isNull);
  });

  test('업종별 비교: 카드를 옮기지 않은 업종과 보유카드에 없는 카드를 구분한다', () async {
    final server = _FakeServer(
      (_) => {
        ..._report,
        'comparison': {
          'mode': 'POST_JOIN',
          'actualBenefit': 14200,
          'habitBenefit': 12000,
          'reallocatedBenefit': 16000,
          'additionalBenefit': 4000,
          'maximumProven': false,
          'optimizationStatus': 'FEASIBLE',
          'categories': [
            {'category': 'DINING', 'basisBenefit': 100, 'reallocatedBenefit': 2100,
              'difference': 2000, 'fromCardId': 4, 'toCardId': 3, 'otherTransitionCount': 1},
            {'category': 'CAFE', 'basisBenefit': 0, 'reallocatedBenefit': 1000,
              'difference': 1000, 'fromCardId': 99, 'toCardId': 3, 'otherTransitionCount': 0},
            {'category': 'CONVENIENCE_STORE', 'basisBenefit': 0, 'reallocatedBenefit': 500,
              'difference': 500, 'fromCardId': null, 'toCardId': null, 'otherTransitionCount': 0},
          ],
          'cardTransitions': [],
        },
      },
    );

    final changes = (await _repository(server).fetchReport(DateTime(2026, 11)))!
        .gap!
        .changes;

    expect([for (final c in changes) c.moved], [true, true, false]);
    expect(changes[0].fromCard!.id, '4');
    expect(changes[0].otherTransitionCount, 1);
    // 해지 등으로 보유카드 목록에 없는 카드는 null이지만, 카드를 옮긴 업종이다.
    expect(changes[1].fromCard, isNull);
    expect(changes[1].toCard!.id, '3');
  });

  test('놓친 혜택: 혜택 대상은 실제·재배분 카드 중 하나라도 혜택이 있는 거래, 놓친 거래 수는 서버 값', () async {
    Map<String, Object?> tx(int id, int actual, int reallocated) => {
      'transactionId': id,
      'approvedAt': '2026-11-0${id}T12:00:00',
      'merchantName': '가맹점$id',
      'category': 'DINING',
      'spendAmount': 10000,
      'actualCardId': 3,
      'reallocatedCardId': 4,
      'actualBenefit': actual,
      'reallocatedBenefit': reallocated,
      'difference': reallocated - actual,
    };
    final server = _FakeServer(
      (_) => {
        ..._report,
        'missedBenefit': {
          'amount': 900,
          'offsettingLoss': 100,
          'reasons': [
            {'reason': 'OTHER_CARD', 'amount': 1000},
          ],
          'transactions': [
            tx(1, 0, 0), // 어느 카드로도 혜택 없음
            tx(2, 100, 600), // 더 유리한 카드가 있음
            tx(3, 200, 200), // 같은 혜택
            tx(4, 300, 200), // 월 한도 재배분으로 줄어듦
            tx(5, 0, 500), // 더 유리한 카드가 있음
          ],
          'comparedTransactionCount': 5,
          'betterTransactionCount': 2,
        },
      },
    );

    final missed = (await _repository(server).fetchReport(DateTime(2026, 11)))!
        .missed!;

    expect(missed.eligibleCount, 4);
    expect(missed.missedCount, 2);
    expect(missed.total, 900);
    // 최근 거래(11월 5일)가 위로
    expect([for (final t in missed.transactions) t.missedBenefit], [500, 600 - 100]);
  });

  test('그 달 거래가 없으면 null', () async {
    final report = await _repository(_FakeServer((_) => null))
        .fetchReport(DateTime(2026, 11));

    expect(report, isNull);
  });
}
