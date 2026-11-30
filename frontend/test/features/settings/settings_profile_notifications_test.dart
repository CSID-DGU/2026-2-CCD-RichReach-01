import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/network/api_config.dart';
import 'package:frontend/app/app_route.dart';
import 'package:frontend/core/network/token_storage.dart';
import 'package:frontend/features/auth/presentation/reset_password_screen.dart';
import 'package:frontend/features/settings/data/notification_settings_repository.dart';
import 'package:frontend/features/settings/data/profile_repository.dart';
import 'package:frontend/features/settings/presentation/notification_settings_screen.dart';
import 'package:frontend/features/settings/presentation/profile_screen.dart';

import '../../helpers/finders.dart';
import '../../helpers/pump_app.dart';

Finder _button(String label) => find.widgetWithText(FilledButton, label);

void main() {
  group('SETTINGS-04 내 정보', () {
    testWidgets('이름·이메일·가린 휴대폰 번호를 보여주고, 이름을 고쳐 저장한다', (tester) async {
      await pumpAppAt(tester, AppRoute.settings);
      // 설정 홈 프로필에도 이름이 보인다.
      expect(findText('김리치'), findsOneWidget);

      await tester.tap(findText('내 정보'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(findText('rich@cardroute.kr'), findsNWidgets(2));
      expect(findText('010-12**-56**'), findsOneWidget);

      FilledButton save() => tester.widget<FilledButton>(_button('변경사항 저장'));
      expect(save().onPressed, isNull);

      await tester.tap(findText('수정'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '박리치');
      await tester.pump();
      await tester.tap(findText('확인'));
      await tester.pumpAndSettle();
      expect(findText('박리치'), findsNWidgets(2));

      await tester.tap(_button('변경사항 저장'));
      await tester.pumpAndSettle();
      expect(findText('내 정보를 저장했어요.'), findsOneWidget);
      expect(save().onPressed, isNull);

      await tester.tap(find.byTooltip('뒤로가기'));
      await tester.pumpAndSettle();
      expect(findText('박리치'), findsOneWidget);
    });

    testWidgets('비밀번호 변경을 누르면 비밀번호 변경 흐름을 연다', (tester) async {
      await pumpAppAt(tester, AppRoute.profile);

      await tester.tap(findText('변경'));
      await tester.pumpAndSettle();

      expect(find.byType(ResetPasswordScreen), findsOneWidget);
      expect(findText('비밀번호 변경'), findsOneWidget);
    });

    test('휴대폰 번호 가리기', () {
      expect(Profile.maskPhone('01012345678'), '010-12**-56**');
      expect(Profile.maskPhone('0101234567'), '010-12*-45**');
      expect(Profile.maskPhone(null), isNull);
    });

    test('GET /api/users/me로 불러오고, 이름은 PATCH로 바꾼다', () async {
      final server = _FakeServer(
        (_) => _ok({
          'name': '김리치',
          'email': 'me@example.com',
          'phoneNumber': '010-1234-5678',
        }),
      );
      final repo = ApiProfileRepository(_api(server));

      final profile = await repo.fetch();
      expect(
        (profile.name, profile.email, profile.phoneNumber),
        ('김리치', 'me@example.com', '01012345678'),
      );
      expect(server.requests.single.method, 'GET');
      expect(server.requests.single.uri.path, ApiPaths.userMe);

      await repo.saveName(' 박리치 ');
      expect(server.requests.last.method, 'PATCH');
      expect(server.requests.last.data, {'name': '박리치'});
    });

    test('서버에 없는 값은 null', () async {
      final repo = ApiProfileRepository(
        _api(_FakeServer((_) => _ok({'name': ' ', 'email': 'me@example.com'}))),
      );
      final profile = await repo.fetch();
      expect((profile.name, profile.phoneNumber), (null, null));
    });
  });

  group('SETTINGS-06 알림 설정', () {
    testWidgets('스위치를 바꿔 저장하고, 기기 알림 권한과 설정 열기를 보여준다', (tester) async {
      final device = FakeDeviceNotifications(enabled: false);
      await pumpAppAt(tester, AppRoute.settings, deviceNotifications: device);
      await tester.tap(findText('알림 설정'));
      await tester.pumpAndSettle();
      expect(find.byType(NotificationSettingsScreen), findsOneWidget);

      for (final kind in NotificationKind.values) {
        expect(findText(kind.title), findsOneWidget, reason: kind.title);
      }
      expect(findText('현재 꺼져 있어요 · 알림을 받으려면 기기 설정에서 허용해 주세요.'), findsOneWidget);

      FilledButton save() => tester.widget<FilledButton>(_button('변경사항 저장하기'));
      expect(save().onPressed, isNull);

      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(save().onPressed, isNotNull);
      await tester.tap(_button('변경사항 저장하기'));
      await tester.pumpAndSettle();
      expect(findText('알림 설정을 저장했어요.'), findsOneWidget);
      expect(save().onPressed, isNull);

      await tester.tap(findText('기기 설정 열기 ›'));
      await tester.pumpAndSettle();
      expect(device.opened, 1);
    });

    test('GET으로 불러오고 PUT으로 네 항목을 모두 저장한다', () async {
      final server = _FakeServer(
        (o) => _ok(
          o.method == 'GET'
              ? {
                  'planChange': true,
                  'benefitAchieved': false,
                  'limitNearing': true,
                  'syncFailed': true,
                }
              : o.data,
        ),
      );
      final repo = ApiNotificationSettingsRepository(_api(server));

      final settings = await repo.fetch();
      expect(settings[NotificationKind.benefitAchieved], isFalse);
      expect(settings[NotificationKind.planChange], isTrue);
      expect(server.requests.single.uri.path, ApiPaths.notificationSettings);

      await repo.save({NotificationKind.limitNearing: false});
      expect(server.requests.last.method, 'PUT');
      expect(server.requests.last.data, {
        'planChange': true,
        'benefitAchieved': true,
        'limitNearing': false,
        'syncFailed': true,
      });
    });
  });
}

/// 요청을 기록하고 응답하는 가짜 서버.
class _FakeServer implements HttpClientAdapter {
  _FakeServer(this.respond);

  final (int, Map<String, Object?>) Function(RequestOptions options) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final (status, body) = respond(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

(int, Map<String, Object?>) _ok(Object? data) =>
    (200, {'success': true, 'code': 'SUCCESS', 'message': '', 'data': data});

ApiClient _api(_FakeServer server) => ApiClient.create(
  baseUrl: 'http://test',
  tokens: MemoryTokenStorage(
    const AuthTokens(accessToken: 'access', refreshToken: 'refresh'),
  ),
  onSessionExpired: () {},
  adapter: server,
);
