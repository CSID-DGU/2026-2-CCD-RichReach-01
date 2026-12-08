import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/app/app_route.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/network/token_storage.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';
import 'package:frontend/features/auth/presentation/login_screen.dart';
import 'package:frontend/features/auth/presentation/new_password_screen.dart';
import 'package:frontend/features/auth/presentation/reset_password_screen.dart';
import 'package:frontend/features/onboarding/data/card_repository.dart';
import 'package:frontend/features/onboarding/data/connection_setup_repository.dart';
import 'package:frontend/features/onboarding/presentation/card_company_select_screen.dart';
import 'package:frontend/features/onboarding/presentation/card_select_screen.dart';
import 'package:frontend/features/plan/data/monthly_plan_repository.dart';
import 'package:frontend/features/plan/domain/monthly_plan.dart';
import 'package:frontend/features/onboarding/presentation/connect_complete_screen.dart';
import 'package:frontend/features/onboarding/domain/card_company.dart';
import 'package:frontend/features/onboarding/domain/owned_card.dart';
import 'package:frontend/features/plan/data/card_settings_repository.dart';
import 'package:frontend/features/plan/presentation/card_settings_screen.dart';
import 'package:frontend/features/settings/data/account_repository.dart';
import 'package:frontend/features/settings/data/connection_management_repository.dart';
import 'package:frontend/features/settings/presentation/connection_management_screen.dart';

import '../../helpers/finders.dart';
import '../../helpers/pump_app.dart';

/// 플랜 재계산 요청 수를 세는 월간 플랜 저장소.
class _RecordingPlans extends FakeMonthlyPlanRepository {
  _RecordingPlans()
    : super(
        currentMonth: testCurrentMonth,
        delay: Duration.zero,
        recalculateDelay: Duration.zero,
      );

  var recalculated = 0;

  @override
  Future<MonthlyPlan> recalculate(DateTime month, {required int budget}) {
    recalculated++;
    return super.recalculate(month, budget: budget);
  }
}

/// 연결 해제 요청을 기록하는 카드 설정 저장소.
class _RecordingSettings extends FakeCardSettingsRepository {
  _RecordingSettings() : super(delay: Duration.zero);

  final disconnected = <String>[];

  @override
  Future<void> disconnect(String connectionId) async =>
      disconnected.add(connectionId);
}

/// 로그아웃을 기록하는 계정 저장소.
class _RecordingAccount extends FakeAccountRepository {
  _RecordingAccount() : super(delay: Duration.zero, now: () => testNow);

  var logouts = 0;

  @override
  Future<void> logout() async => logouts++;
}

/// `GET /api/connections`에 정해 둔 목록으로 답하는 가짜 서버.
class _FakeServer implements HttpClientAdapter {
  _FakeServer(this.connections);

  final Object? connections;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode({
      'success': true,
      'code': 'SUCCESS',
      'message': '',
      'data': connections,
    }),
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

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

OwnedCard _card(String id, CardCompany company, String name) => OwnedCard(
  id: id,
  name: name,
  company: company,
  maskedNumber: '000$id',
  type: CardType.check,
  analysisStatus: AnalysisStatus.available,
);

Finder _button(String label) => find.widgetWithText(FilledButton, label);

Future<void> _openConnections(
  WidgetTester tester, {
  CardSettingsRepository? settings,
}) async {
  await pumpAppAt(tester, AppRoute.settings, cardSettings: settings);
  await tester.tap(findText('카드 연결 관리'));
  await tester.pumpAndSettle();
  expect(find.byType(ConnectionManagementScreen), findsOneWidget);
}

void main() {
  group('SETTINGS-02 카드 연결 관리', () {
    testWidgets('연결한 카드사·보유카드 요약과 카드사별 카드를 보여준다', (tester) async {
      await _openConnections(tester);

      expect(findText('연결된 카드사 3곳\n보유카드 3장'), findsOneWidget);
      expect(findText('마지막 동기화 오늘 14:30'), findsOneWidget);
      for (final name in ['KB국민카드', '우리카드', '신한카드']) {
        expect(findText(name), findsOneWidget, reason: name);
      }
      expect(findText('연결 중'), findsNWidgets(3));

      // 펼치면 카드가 보이고, 분석 대상 카드를 누르면 카드 정보(SETTINGS-03)가 열린다.
      expect(findText('신한 Deep Dream'), findsNothing);
      await tester.tap(findText('신한 Deep Dream 1장'));
      await tester.pumpAndSettle();
      await tester.tap(findText('신한 Deep Dream'));
      await tester.pumpAndSettle();
      expect(find.byType(CardSettingsScreen), findsOneWidget);
    });

    testWidgets('카드사 연결 해제는 확인창에서 해제를 눌러야 한다', (tester) async {
      final settings = _RecordingSettings();
      await _openConnections(tester, settings: settings);

      await tester.tap(findText('카드사 연결 해제').first);
      await tester.pumpAndSettle();
      expect(findText('KB국민카드 연결을 해제할까요?'), findsOneWidget);
      await tester.tap(findText('취소'));
      await tester.pumpAndSettle();
      expect(settings.disconnected, isEmpty);

      await tester.tap(findText('카드사 연결 해제').first);
      await tester.pumpAndSettle();
      await tester.tap(findText('해제'));
      await tester.pumpAndSettle();

      expect(settings.disconnected, ['fake-KB']);
      expect(findText('KB국민카드 연결을 해제했어요.'), findsOneWidget);
    });

    testWidgets('카드사 연결 추가는 연결과 분석할 카드 확인만 하고 카드 연결 관리로 돌아온다', (tester) async {
      final plans = _RecordingPlans();
      await pumpAppAt(
        tester,
        AppRoute.settings,
        monthlyPlan: plans,
        connectionSetup: const FakeConnectionSetupRepository(
          delay: Duration.zero,
          connected: {CardCompany.kb},
        ),
      );
      await tester.tap(findText('카드 연결 관리'));
      await tester.pumpAndSettle();

      await tester.tap(findText('+ 카드사 연결 추가'));
      await tester.pumpAndSettle();
      expect(find.byType(CardCompanySelectScreen), findsOneWidget);
      expect(findText('카드사 연결 추가'), findsOneWidget);

      // 이미 연결한 카드사(KB)는 고를 수 없다.
      await tester.tap(findText('KB국민카드'));
      await tester.pump();
      expect(findText('연결할 카드사를 선택해 주세요'), findsOneWidget);
      await tester.tap(findText('우리카드'));
      await tester.pump();
      expect(findText('선택한 카드사 1곳 연결하기'), findsOneWidget);

      // 인증 뒤 연결 진행 → 완료 화면에서 온보딩 대신 카드 연결 관리로 돌아간다.
      GoRouter.of(tester.element(find.byType(CardCompanySelectScreen)))
          .push(AppRoute.connecting.path);
      await tester.pumpAndSettle();
      expect(find.byType(ConnectCompleteScreen), findsOneWidget);
      expect(findText('연결된 카드 확인하기'), findsNothing);

      // 완료 뒤 분석할 카드 확인(ONB-04, 설정 모드) → 저장하면 카드 연결 관리로 돌아간다.
      await tester.tap(findText('분석할 카드 확인하기'));
      await tester.pumpAndSettle();
      expect(find.byType(CardSelectScreen), findsOneWidget);
      expect(findText('분석할 카드 확인'), findsOneWidget);
      expect(find.textContaining('다른 카드사 연결하기'), findsNothing);

      await tester.tap(find.textContaining('장으로 저장하기'));
      await tester.pumpAndSettle();
      // 선택이 바뀌면 서버가 플랜을 다시 계산하므로, 앱은 예산 재계산(PUT /api/plans/budget)을 부르지 않는다.
      expect(plans.recalculated, 0);
      expect(find.byType(ConnectionManagementScreen), findsOneWidget);
    });

    testWidgets('카드사 추가를 그만두고 뒤로 가면 다음 연결은 다시 온보딩 흐름이다', (tester) async {
      await _openConnections(tester);
      await tester.tap(findText('+ 카드사 연결 추가'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('뒤로가기'));
      await tester.pumpAndSettle();
      expect(find.byType(ConnectionManagementScreen), findsOneWidget);

      GoRouter.of(tester.element(find.byType(ConnectionManagementScreen)))
          .push(AppRoute.cardCompanySelect.path);
      await tester.pumpAndSettle();
      expect(findText('카드사 연결 추가'), findsNothing);
    });

    test('연결 목록과 보유카드를 카드사로 묶고, 모르는 카드사는 뺀다', () async {
      final tokens = MemoryTokenStorage(
        const AuthTokens(accessToken: 'a', refreshToken: 'r'),
      );
      final repo = ApiConnectionManagementRepository(
        ApiClient.create(
          baseUrl: 'http://test',
          tokens: tokens,
          onSessionExpired: () {},
          adapter: _FakeServer([
            {
              'connectionId': 7,
              'cardCompany': 'SHINHAN',
              'status': 'FAILED',
              'lastSyncedAt': null,
            },
            {
              'connectionId': 8,
              'cardCompany': 'NH',
              'status': 'SUCCESS',
              'lastSyncedAt': '2026-11-30T05:30:00Z',
            },
            {'connectionId': 9, 'cardCompany': 'UNKNOWN', 'status': 'SUCCESS'},
          ]),
        ),
        _Cards([
          _card('1', CardCompany.nh, 'NH 체크'),
          _card('2', CardCompany.shinhan, 'Hey Young'),
          _card('3', CardCompany.nh, 'NH 신용'),
        ]),
      );

      final connections = await repo.fetchConnections();

      // 카드사 목록 순서 (NH → 신한)
      expect(connections.map((c) => c.company), [
        CardCompany.nh,
        CardCompany.shinhan,
      ]);
      expect(connections.first.connectionId, '8');
      expect(connections.first.cards.map((c) => c.name), ['NH 체크', 'NH 신용']);
      expect(
        connections.first.lastSyncedAt,
        DateTime.utc(2026, 11, 30, 5, 30).toLocal(),
      );
      expect(connections.last.status, ConnectionStatus.failed);
      expect(connections.last.lastSyncedAt, isNull);
    });
  });

  group('SETTINGS-05 비밀번호 변경', () {
    testWidgets('로그인한 이메일을 채워 비밀번호 찾기 흐름을 열고, 바꾸면 로그아웃한다', (tester) async {
      final account = _RecordingAccount();
      await pumpAppAt(tester, AppRoute.settings, account: account);

      await tester.tap(findText('비밀번호 변경'));
      await tester.pumpAndSettle();
      expect(find.byType(ResetPasswordScreen), findsOneWidget);
      expect(findText('비밀번호 변경'), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'rich@cardroute.kr'),
        findsOneWidget,
      );

      await tester.tap(findText('확인'));
      await tester.pumpAndSettle();
      await tester.tap(_button('인증번호 보내기'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.enterText(
        find.byType(TextField),
        FakeAuthRepository.sampleCode,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.byType(NewPasswordScreen), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, '영문·숫자 포함 8자 이상'),
        'newpass12',
      );
      await tester.enterText(
        find.widgetWithText(TextField, '비밀번호를 다시 입력해 주세요'),
        'newpass12',
      );
      await tester.pump();
      await tester.tap(_button('비밀번호 변경하기'));
      await tester.pumpAndSettle();

      expect(findText(NewPasswordScreen.changedMessage), findsOneWidget);
      await tester.tap(findText('확인'));
      await tester.pumpAndSettle();

      expect(account.logouts, 1);
      expect(find.byType(LoginScreen), findsOneWidget);
    });
  });
}
