import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app/app_route.dart';
import 'package:frontend/app/provider_retry.dart';
import 'package:frontend/app/router.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/features/auth/application/auth_providers.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';
import 'package:frontend/features/auth/data/signup_repository.dart';
import 'package:frontend/features/home/application/home_providers.dart';
import 'package:frontend/features/auth/data/start_route_resolver.dart';
import 'package:frontend/features/home/application/planned_expense_providers.dart';
import 'package:frontend/features/plan/data/card_settings_repository.dart';
import 'package:frontend/features/home/data/planned_expense_repository.dart';
import 'package:frontend/features/home/data/demo_payment_repository.dart';
import 'package:frontend/features/home/data/spending_repository.dart';
import 'package:frontend/features/onboarding/application/budget_plan_providers.dart';
import 'package:frontend/features/onboarding/application/card_connection_providers.dart';
import 'package:frontend/features/onboarding/application/onboarding_data_providers.dart';
import 'package:frontend/features/onboarding/data/card_repository.dart';
import 'package:frontend/features/onboarding/data/budget_repository.dart';
import 'package:frontend/features/onboarding/data/month_draft_repository.dart';
import 'package:frontend/features/settings/application/settings_providers.dart';
import 'package:frontend/features/settings/data/account_repository.dart';
import 'package:frontend/features/settings/data/connection_management_repository.dart';
import 'package:frontend/features/settings/data/notification_settings_repository.dart';
import 'package:frontend/features/settings/data/profile_repository.dart';
import 'package:frontend/features/onboarding/data/card_connection_repository.dart';
import 'package:frontend/features/onboarding/data/connection_setup_repository.dart';
import 'package:frontend/features/onboarding/data/plan_repository.dart';
import 'package:frontend/features/onboarding/data/transaction_repository.dart';
import 'package:frontend/features/plan/application/monthly_plan_providers.dart';
import 'package:frontend/features/plan/data/monthly_plan_repository.dart';
import 'package:frontend/features/recommendation/application/recommendation_providers.dart';
import 'package:frontend/features/report/application/report_providers.dart';
import 'package:frontend/features/report/data/report_repository.dart';
import 'package:frontend/features/recommendation/data/chat_history_store.dart';
import 'package:frontend/features/recommendation/data/recommendation_repository.dart';

/// 테스트에서는 카드 연결을 기다리지 않고 바로 끝내는 가짜 저장소를 쓴다.
const instantCardConnection = FakeCardConnectionRepository(
  stepDelay: Duration.zero,
);

/// 테스트의 "이번 달". 월간 플랜 가짜 저장소는 이 달에만 플랜을 돌려준다.
final testCurrentMonth = DateTime(2026, 10);

/// 테스트의 "지금" (대화 기록 날짜 등).
final testNow = DateTime(2026, 10, 20, 14, 0);

/// 와이어프레임 크기(414×896) 화면에서 [initial] 경로로 앱을 띄운다.
Future<void> pumpAppAt(
  WidgetTester tester,
  AppRoute initial, {
  AuthRepository auth = const FakeAuthRepository(delay: Duration.zero),
  SpendingRepository? spending,
  FakeDemoPayments? demoPayments,
  CardConnectionRepository connection = instantCardConnection,
  ConnectionSetupRepository connectionSetup =
      const FakeConnectionSetupRepository(delay: Duration.zero),
  CardRepository cards = const FakeCardRepository(delay: Duration.zero),
  TransactionRepository? transactions,
  BudgetRepository? budget,
  MonthDraftRepository monthDraft = const FakeMonthDraftRepository(),
  PlanRepository plan = const FakePlanRepository(stepDelay: Duration.zero),
  MonthlyPlanRepository? monthlyPlan,
  RecommendationRepository? recommendation,
  ChatHistoryStore? chatHistory,
  StartRouteResolver startRoute = const FakeStartRouteResolver(),
  CardSettingsRepository? cardSettings,
  AccountRepository? account,
  DeviceNotifications? deviceNotifications,
  ReportRepository? report,
  ConnectionManagementRepository? connections,

  /// false면 화면이 멈출 때까지 기다리지 않는다 (계속 도는 로딩 표시가 있는 화면).
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(414, 896);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final payments = demoPayments ?? FakeDemoPayments();
  await tester.pumpWidget(
    ProviderScope(
      retry: noProviderRetry,
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        startRouteResolverProvider.overrideWithValue(startRoute),
        accountRepositoryProvider.overrideWithValue(
          account ??
              FakeAccountRepository(delay: Duration.zero, now: () => testNow),
        ),
        profileRepositoryProvider.overrideWith(
          (ref) => FakeProfileRepository(delay: Duration.zero),
        ),
        notificationSettingsRepositoryProvider.overrideWith(
          (ref) => FakeNotificationSettingsRepository(delay: Duration.zero),
        ),
        deviceNotificationsProvider.overrideWithValue(
          deviceNotifications ?? FakeDeviceNotifications(),
        ),
        connectionManagementRepositoryProvider.overrideWithValue(
          connections ??
              FakeConnectionManagementRepository(
                delay: Duration.zero,
                now: () => testNow,
              ),
        ),
        cardSettingsRepositoryProvider.overrideWithValue(
          cardSettings ?? FakeCardSettingsRepository(delay: Duration.zero),
        ),
        signupRepositoryProvider.overrideWithValue(
          const FakeSignupRepository(delay: Duration.zero),
        ),
        cardConnectionRepositoryProvider.overrideWithValue(connection),
        connectionSetupRepositoryProvider.overrideWithValue(connectionSetup),
        cardRepositoryProvider.overrideWithValue(cards),
        transactionRepositoryProvider.overrideWithValue(
          transactions ?? FakeTransactionRepository(delay: Duration.zero),
        ),
        budgetRepositoryProvider.overrideWithValue(
          budget ?? FakeBudgetRepository(delay: Duration.zero),
        ),
        monthDraftRepositoryProvider.overrideWithValue(monthDraft),
        planRepositoryProvider.overrideWithValue(plan),
        currentMonthProvider.overrideWithValue(testCurrentMonth),
        spendingRepositoryProvider.overrideWithValue(
          spending ??
              FakeSpendingRepository(delay: Duration.zero, payments: payments),
        ),
        demoPaymentRepositoryProvider.overrideWithValue(
          FakeDemoPaymentRepository(payments, delay: Duration.zero),
        ),
        plannedExpenseRepositoryProvider.overrideWith(
          (ref) => FakePlannedExpenseRepository(delay: Duration.zero),
        ),
        reportRepositoryProvider.overrideWithValue(
          report ??
              FakeReportRepository(
                currentMonth: testCurrentMonth,
                delay: Duration.zero,
              ),
        ),
        recommendationClockProvider.overrideWithValue(() => testNow),
        settingsClockProvider.overrideWithValue(() => testNow),
        chatHistoryStoreProvider.overrideWith(
          (ref) => chatHistory ?? MemoryChatHistoryStore(),
        ),
        recommendationRepositoryProvider.overrideWithValue(
          recommendation ??
              FakeRecommendationRepository(
                delay: Duration.zero,
                now: () => testNow,
              ),
        ),
        monthlyPlanRepositoryProvider.overrideWithValue(
          monthlyPlan ??
              FakeMonthlyPlanRepository(
                currentMonth: testCurrentMonth,
                delay: Duration.zero,
                recalculateDelay: Duration.zero,
              ),
        ),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: createRouter(initialLocation: initial.path),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump();
  }
}
