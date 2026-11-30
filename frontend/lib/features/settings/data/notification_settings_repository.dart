import 'package:flutter/services.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';

/// 알림 종류 (SETTINGS-06).
enum NotificationKind {
  planChange('플랜 변경 알림', '거래 반영 후 플랜이 달라질 때'),
  benefitAchieved('혜택 달성률 알림', '목표 구간을 달성할 때'),
  limitNearing('혜택 한도 임박', '월 한도의 80%를 넘을 때'),
  syncFailed('거래 동기화 실패', '카드사 연결 확인이 필요할 때');

  const NotificationKind(this.title, this.description);

  final String title;
  final String description;
}

/// 알림 설정 저장. 설정만 저장하고, 푸시 발송은 아직 없다.
abstract interface class NotificationSettingsRepository {
  /// 알림 종류별 켜짐. 저장한 적 없으면 모두 켜짐.
  Future<Map<NotificationKind, bool>> fetch();

  Future<void> save(Map<NotificationKind, bool> settings);
}

/// 백엔드 #390: `GET`·`PUT /api/users/me/notification-settings`.
/// 항목 이름은 [NotificationKind]의 이름과 같다 (`planChange`, `benefitAchieved`, `limitNearing`, `syncFailed`).
class ApiNotificationSettingsRepository
    implements NotificationSettingsRepository {
  const ApiNotificationSettingsRepository(this._api);

  final ApiClient _api;

  @override
  Future<Map<NotificationKind, bool>> fetch() =>
      _api.get(ApiPaths.notificationSettings, parse: _settingsOf);

  @override
  Future<void> save(Map<NotificationKind, bool> settings) => _api.put(
    ApiPaths.notificationSettings,
    // 서버는 네 항목을 모두 받아야 한다. 빠진 항목은 켜짐으로 보낸다.
    body: {
      for (final kind in NotificationKind.values)
        kind.name: settings[kind] ?? true,
    },
    parse: (_) {},
  );

  static Map<NotificationKind, bool> _settingsOf(Object? data) {
    final json = data as Map;
    return {
      for (final kind in NotificationKind.values)
        kind: json[kind.name] != false,
    };
  }
}

/// 가짜 구현. 이 객체 안에서만 유지된다.
class FakeNotificationSettingsRepository
    implements NotificationSettingsRepository {
  FakeNotificationSettingsRepository({
    this.delay = const Duration(milliseconds: 200),
  });

  final Duration delay;
  Map<NotificationKind, bool> _settings = {
    for (final kind in NotificationKind.values) kind: true,
  };

  @override
  Future<Map<NotificationKind, bool>> fetch() async {
    await Future<void>.delayed(delay);
    return {..._settings};
  }

  @override
  Future<void> save(Map<NotificationKind, bool> settings) async {
    await Future<void>.delayed(delay);
    _settings = {...settings};
  }
}

/// 기기의 앱 알림 권한. Android만 플랫폼 채널로 확인하고 설정 화면을 연다.
abstract interface class DeviceNotifications {
  /// 알림을 받을 수 있는지. 확인할 수 없으면(iOS, 오류) null.
  Future<bool?> areEnabled();

  /// 기기의 앱 알림 설정 화면을 연다. 열지 못하면 false.
  Future<bool> openSettings();
}

/// `android/app/src/main/kotlin/.../MainActivity.kt`의 `cardroute/notifications` 채널.
class PlatformDeviceNotifications implements DeviceNotifications {
  const PlatformDeviceNotifications();

  static const _channel = MethodChannel('cardroute/notifications');

  @override
  Future<bool?> areEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('areEnabled');
    } on Exception {
      return null;
    }
  }

  @override
  Future<bool> openSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openSettings') ?? false;
    } on Exception {
      return false;
    }
  }
}

/// 가짜 구현 (테스트·가짜 데이터 모드)
class FakeDeviceNotifications implements DeviceNotifications {
  FakeDeviceNotifications({this.enabled = true});

  final bool? enabled;
  var opened = 0;

  @override
  Future<bool?> areEnabled() async => enabled;

  @override
  Future<bool> openSettings() async {
    opened++;
    return true;
  }
}
