import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app/app_route.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/network/api_config.dart';
import 'package:frontend/core/network/api_exception.dart';
import 'package:frontend/core/network/token_storage.dart';
import 'package:frontend/features/auth/presentation/login_screen.dart';
import 'package:frontend/features/onboarding/data/card_connection_repository.dart';
import 'package:frontend/features/onboarding/domain/card_company.dart';
import 'package:frontend/features/onboarding/domain/card_connection.dart';
import 'package:frontend/features/settings/data/account_repository.dart';
import 'package:frontend/features/settings/presentation/settings_screen.dart';
import 'package:frontend/features/settings/presentation/withdraw_screen.dart';

import '../../helpers/finders.dart';
import '../../helpers/pump_app.dart';

/// 로그아웃·탈퇴 요청을 기록하는 계정 저장소.
class _RecordingAccount extends FakeAccountRepository {
  _RecordingAccount({this.failWithdraw = false})
    : super(delay: Duration.zero, now: () => testNow);

  final bool failWithdraw;
  var logouts = 0;
  var withdrawals = 0;

  @override
  Future<void> logout() async => logouts++;

  @override
  Future<void> withdraw() async {
    if (failWithdraw) {
      throw const ApiException(
        ApiErrorKind.server,
        code: 'CONN-007',
        message: '카드 동기화가 진행 중입니다. 잠시 후 다시 시도해 주세요.',
      );
    }
    withdrawals++;
  }
}

/// 요청을 기록하고 정해 둔 `data`로 답하는 가짜 서버.
class _FakeServer implements HttpClientAdapter {
  _FakeServer(this.data);

  final Object? data;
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
        'data': data,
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

(ApiAccountRepository, MemoryTokenStorage) _api(_FakeServer server) {
  final tokens = MemoryTokenStorage(
    const AuthTokens(accessToken: 'access', refreshToken: 'refresh'),
    'me@example.com',
  );
  return (
    ApiAccountRepository(
      ApiClient.create(
        baseUrl: 'http://test',
        tokens: tokens,
        onSessionExpired: () {},
        adapter: server,
      ),
      tokens,
    ),
    tokens,
  );
}

void main() {
  group('SETTINGS-01 설정 홈', () {
    testWidgets('로그인한 이메일, 연결한 카드사·카드 수, 마지막 동기화를 보여준다', (tester) async {
      await pumpAppAt(tester, AppRoute.settings);

      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(findText('rich@cardroute.kr'), findsOneWidget);
      expect(findText('3개 카드사 · 5개 카드'), findsOneWidget);
      expect(findText('오늘 14:30 업데이트'), findsOneWidget);
      for (final menu in ['내 정보', '비밀번호 변경', '알림 설정', '로그아웃', '회원 탈퇴']) {
        expect(findText(menu), findsOneWidget, reason: menu);
      }
    });

    test('동기화 시각 문구', () {
      AccountSummary at(DateTime? time) => AccountSummary(
        email: null,
        companyCount: 1,
        cardCount: 1,
        lastSyncedAt: time,
      );
      final now = DateTime(2026, 11, 30, 18);

      expect(
        SettingsScreen.syncDescription(at(DateTime(2026, 11, 30, 9, 5)), now),
        '오늘 09:05 업데이트',
      );
      expect(
        SettingsScreen.syncDescription(at(DateTime(2026, 11, 28, 14, 30)), now),
        '11월 28일 14:30 업데이트',
      );
      expect(SettingsScreen.syncDescription(at(null), now), '아직 동기화하지 않았어요');
    });
  });

  group('거래내역 지금 동기화', () {
    testWidgets('누르면 연결한 카드사의 거래를 불러오고 결과를 안내한다', (tester) async {
      final connection = _RecordingConnection();
      await pumpAppAt(tester, AppRoute.settings, connection: connection);

      await tester.tap(findText('지금 동기화'));
      await tester.pumpAndSettle();

      expect(connection.synced, [
        [CardCompany.kb, CardCompany.woori, CardCompany.shinhan],
      ]);
      expect(findText('거래내역을 새로 불러왔어요.'), findsOneWidget);
    });

    testWidgets('일부 카드사가 실패하면 그 카드사를 알려준다', (tester) async {
      await pumpAppAt(
        tester,
        AppRoute.settings,
        connection: const FakeCardConnectionRepository(
          stepDelay: Duration.zero,
          failingCompanies: {CardCompany.woori},
        ),
      );

      await tester.tap(findText('지금 동기화'));
      await tester.pumpAndSettle();

      expect(find.textContaining('우리카드 거래를 불러오지 못했어요.'), findsOneWidget);
    });

    testWidgets('서버가 이미 동기화 중이면 잠시 뒤 확인하라고 안내한다', (tester) async {
      await pumpAppAt(
        tester,
        AppRoute.settings,
        connection: const _BusyConnection(),
      );

      await tester.tap(findText('지금 동기화'));
      await tester.pumpAndSettle();

      expect(findText('이미 거래내역을 불러오고 있어요. 잠시 후 다시 확인해 주세요.'), findsOneWidget);
    });
  });

  group('SETTINGS-07 로그아웃', () {
    testWidgets('팝업에서 로그아웃을 누르면 로그아웃하고 로그인 화면으로 간다', (tester) async {
      final account = _RecordingAccount();
      await pumpAppAt(tester, AppRoute.settings, account: account);

      await tester.tap(findText('로그아웃'));
      await tester.pumpAndSettle();
      expect(findText('로그아웃 할까요?'), findsOneWidget);

      // 닫으면 로그아웃하지 않는다.
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(account.logouts, 0);

      await tester.tap(findText('로그아웃'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '로그아웃'));
      await tester.pumpAndSettle();

      expect(account.logouts, 1);
      expect(find.byType(LoginScreen), findsOneWidget);
    });
  });

  group('SETTINGS-08 회원 탈퇴', () {
    Future<void> openWithdraw(
      WidgetTester tester,
      _RecordingAccount account,
    ) async {
      await pumpAppAt(tester, AppRoute.settings, account: account);
      await tester.tap(findText('회원 탈퇴'));
      await tester.pumpAndSettle();
      expect(find.byType(WithdrawScreen), findsOneWidget);
    }

    testWidgets('안내 확인을 켜야 탈퇴할 수 있고, 탈퇴하면 로그인 화면으로 간다', (tester) async {
      final account = _RecordingAccount();
      await openWithdraw(tester, account);

      expect(findText('탈퇴하면 복구할 수 없어요'), findsOneWidget);
      expect(findText('예산·추천·예정지출'), findsOneWidget);

      // 확인 전에는 눌러도 탈퇴하지 않는다.
      await tester.tap(findText('회원 탈퇴').last);
      await tester.pumpAndSettle();
      expect(account.withdrawals, 0);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(findText('회원 탈퇴').last);
      await tester.pumpAndSettle();

      expect(account.withdrawals, 1);
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('탈퇴하지 못하면 서버 안내를 보여주고 화면에 남는다', (tester) async {
      final account = _RecordingAccount(failWithdraw: true);
      await openWithdraw(tester, account);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(findText('회원 탈퇴').last);
      await tester.pumpAndSettle();

      expect(findText('카드 동기화가 진행 중입니다. 잠시 후 다시 시도해 주세요.'), findsOneWidget);
      expect(find.byType(WithdrawScreen), findsOneWidget);
    });

    testWidgets('취소하기를 누르면 설정 홈으로 돌아간다', (tester) async {
      await openWithdraw(tester, _RecordingAccount());

      await tester.tap(findText('취소하기'));
      await tester.pumpAndSettle();

      expect(find.byType(SettingsScreen), findsOneWidget);
    });
  });

  group('계정 API', () {
    test('연결 목록으로 카드사·카드 수와 가장 최근 동기화 시각을 만든다', () async {
      final server = _FakeServer([
        {
          'connectionId': 1,
          'cardCount': 3,
          'lastSyncedAt': '2026-11-28T05:30:00Z',
        },
        {
          'connectionId': 2,
          'cardCount': 2,
          'lastSyncedAt': '2026-11-30T05:30:00Z',
        },
        {'connectionId': 3, 'cardCount': 0, 'lastSyncedAt': null},
      ]);

      final summary = await _api(server).$1.fetchSummary();

      expect(server.requests.single.uri.path, ApiPaths.connections);
      expect(summary.email, 'me@example.com');
      expect((summary.companyCount, summary.cardCount), (3, 5));
      expect(summary.lastSyncedAt, DateTime.utc(2026, 11, 30, 5, 30).toLocal());
    });

    test('로그아웃은 refresh 토큰을 폐기하고 기기의 로그인 정보를 지운다', () async {
      final server = _FakeServer(null);
      final (repo, tokens) = _api(server);

      await repo.logout();

      expect(server.requests.single.uri.path, ApiPaths.logout);
      expect(server.requests.single.data, {'refreshToken': 'refresh'});
      expect(await tokens.read(), isNull);
      expect(await tokens.readEmail(), isNull);
    });

    test('회원 탈퇴는 동의 값을 보내고 기기의 로그인 정보를 지운다', () async {
      final server = _FakeServer(null);
      final (repo, tokens) = _api(server);

      await repo.withdraw();

      final request = server.requests.single;
      expect((request.method, request.uri.path), ('DELETE', ApiPaths.userMe));
      expect(request.data, {'agreed': true});
      expect(await tokens.read(), isNull);
    });
  });
}

/// 동기화한 카드사를 기록하는 카드 연결 저장소.
class _RecordingConnection extends FakeCardConnectionRepository {
  _RecordingConnection() : super(stepDelay: Duration.zero);

  final synced = <List<CardCompany>>[];

  @override
  Stream<ConnectionProgress> connect(
    List<CardCompany> companies, {
    Map<CardCompany, int> connectionIds = const {},
  }) {
    synced.add(companies);
    return super.connect(companies, connectionIds: connectionIds);
  }
}

/// 서버가 이미 동기화 중(409 CONN-007)이라고 답하는 카드 연결 저장소.
class _BusyConnection extends FakeCardConnectionRepository {
  const _BusyConnection() : super(stepDelay: Duration.zero);

  @override
  Stream<ConnectionProgress> connect(
    List<CardCompany> companies, {
    Map<CardCompany, int> connectionIds = const {},
  }) => Stream.error(
    const ApiException(ApiErrorKind.server, code: 'CONN-007', statusCode: 409),
  );
}
