import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_config.dart';
import '../../../core/network/api_providers.dart';
import '../../onboarding/application/onboarding_data_providers.dart';
import '../../plan/application/monthly_plan_providers.dart';
import '../data/demo_payment_repository.dart';
import '../data/spending_repository.dart';
import '../domain/spending_transaction.dart';

/// 카드 사용 내역 저장소. `USE_FAKE_API=false`면 백엔드 API를 쓴다.
final spendingRepositoryProvider = Provider<SpendingRepository>(
  (ref) => ApiConfig.useFakeApi
      ? FakeSpendingRepository(payments: ref.watch(fakeDemoPaymentsProvider))
      : ApiSpendingRepository(
          ref.watch(apiClientProvider),
          ref.watch(cardRepositoryProvider),
        ),
);

/// 이번 달 카드 사용 내역과 요약 (홈 최근 사용 내역, 거래내역 화면).
final currentMonthSpendingProvider =
    FutureProvider.autoDispose<SpendingHistory>(
      (ref) => ref
          .watch(spendingRepositoryProvider)
          .fetchHistory(ref.watch(currentMonthProvider)),
    );

/// 가짜 데이터 모드의 시연 결제 기록 (가짜 사용 내역과 시연 결제 저장소가 함께 쓴다).
final fakeDemoPaymentsProvider = Provider<FakeDemoPayments>(
  (ref) => FakeDemoPayments(),
);

/// 시연용 결제 저장소. `USE_FAKE_API=false`면 백엔드 API를 쓴다.
final demoPaymentRepositoryProvider = Provider<DemoPaymentRepository>(
  (ref) => ApiConfig.useFakeApi
      ? FakeDemoPaymentRepository(ref.watch(fakeDemoPaymentsProvider))
      : ApiDemoPaymentRepository(ref.watch(apiClientProvider)),
);

/// 시연용 결제를 거래내역에 더하고, 사용 내역과 월간 플랜을 다시 불러온다.
/// 서버는 거래가 바뀐 뒤 플랜을 따로 다시 계산하므로, 실제 API면 잠시 뒤 한 번 더 불러온다.
/// 화면을 닫아도 끝까지 하도록 [ProviderContainer]로 부른다.
Future<void> payForDemo(
  ProviderContainer container,
  DemoPayment payment,
) async {
  await container.read(demoPaymentRepositoryProvider).pay(payment);
  void refresh() {
    final month = container.read(currentMonthProvider);
    container
      ..invalidate(currentMonthSpendingProvider)
      ..invalidate(monthlyPlanProvider(month))
      ..invalidate(cardPlanDetailProvider)
      ..invalidate(categoryPlanDetailProvider);
  }

  refresh();
  if (!ApiConfig.useFakeApi) {
    unawaited(Future<void>.delayed(planRecalculationWait, refresh));
  }
}

/// 서버가 시연 결제 뒤 플랜을 다시 계산할 때까지 기다리는 시간
const planRecalculationWait = Duration(seconds: 3);
