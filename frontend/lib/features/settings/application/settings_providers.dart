import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_config.dart';
import '../../../core/network/api_providers.dart';
import '../../onboarding/application/onboarding_data_providers.dart';
import '../data/account_repository.dart';
import '../data/connection_management_repository.dart';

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
final connectedCompaniesProvider =
    FutureProvider.autoDispose<List<ConnectedCompany>>(
      (ref) =>
          ref.watch(connectionManagementRepositoryProvider).fetchConnections(),
    );
