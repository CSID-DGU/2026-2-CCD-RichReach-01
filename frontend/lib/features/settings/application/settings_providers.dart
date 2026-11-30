import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_config.dart';
import '../../../core/network/api_providers.dart';
import '../../onboarding/application/onboarding_data_providers.dart';
import '../data/account_repository.dart';
import '../data/connection_management_repository.dart';
import '../data/notification_settings_repository.dart';
import '../data/profile_repository.dart';

/// 계정 저장소 (설정). `USE_FAKE_API=false`면 백엔드 API를 쓴다.
final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => ApiConfig.useFakeApi
      ? FakeAccountRepository()
      : ApiAccountRepository(
          ref.watch(apiClientProvider),
          ref.watch(tokenStorageProvider),
        ),
);

/// 지금 시각. 동기화 시각을 "오늘"로 줄여 쓸지 정한다. 테스트에서 날짜를 고정할 때 바꿔 끼운다.
final settingsClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// 설정 홈의 계정 요약. 화면을 열 때마다 새로 불러온다.
final accountSummaryProvider = FutureProvider.autoDispose<AccountSummary>(
  (ref) => ref.watch(accountRepositoryProvider).fetchSummary(),
);

/// 카드 연결 관리 저장소 (SETTINGS-02). `USE_FAKE_API=false`면 백엔드 API를 쓴다.
final connectionManagementRepositoryProvider =
    Provider<ConnectionManagementRepository>(
      (ref) => ApiConfig.useFakeApi
          ? FakeConnectionManagementRepository()
          : ApiConnectionManagementRepository(
              ref.watch(apiClientProvider),
              ref.watch(cardRepositoryProvider),
            ),
    );

/// 연결한 카드사와 카드사별 보유카드. 화면을 열 때마다 새로 불러온다.
final connectionListProvider =
    FutureProvider.autoDispose<List<ConnectedCompany>>(
      (ref) =>
          ref.watch(connectionManagementRepositoryProvider).fetchConnections(),
    );

/// 내 정보 저장소 (SETTINGS-04). 서버 API가 없어 실제 모드에서는 기기에 둔 값을 쓴다.
final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ApiConfig.useFakeApi
      ? FakeProfileRepository()
      : LocalProfileRepository(ref.watch(tokenStorageProvider)),
);

/// 내 정보. 화면을 열 때마다 새로 불러온다.
final profileProvider = FutureProvider.autoDispose<Profile>(
  (ref) => ref.watch(profileRepositoryProvider).fetch(),
);

/// 알림 설정 저장소 (SETTINGS-06). 서버 API가 없어 실제 모드에서는 기기에 둔다.
final notificationSettingsRepositoryProvider =
    Provider<NotificationSettingsRepository>(
      (ref) => ApiConfig.useFakeApi
          ? FakeNotificationSettingsRepository()
          : LocalNotificationSettingsRepository(
              ref.watch(tokenStorageProvider),
            ),
    );

/// 기기의 앱 알림 권한 (Android 플랫폼 채널)
final deviceNotificationsProvider = Provider<DeviceNotifications>(
  (ref) => const PlatformDeviceNotifications(),
);
