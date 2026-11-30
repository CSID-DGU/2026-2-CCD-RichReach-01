import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/demo/app_clock.dart';
import '../../../core/network/api_config.dart';
import '../../../core/network/api_providers.dart';
import '../../onboarding/application/onboarding_data_providers.dart';
import '../../onboarding/domain/transaction.dart';
import '../data/benefit_meta_repository.dart';
import '../data/card_settings_repository.dart';
import '../data/monthly_plan_repository.dart';
import '../domain/monthly_plan.dart';
import '../domain/plan_details.dart';

/// 이번 달 (일은 1일). 시연 모드면 시연 자료의 달이다.
final currentMonthProvider = Provider<DateTime>((ref) {
  final now = appNow();
  return DateTime(now.year, now.month);
});

/// 카드 정보·연결 관리 저장소 (SETTINGS-03). `USE_FAKE_API=false`면 백엔드 API를 쓴다.
final cardSettingsRepositoryProvider = Provider<CardSettingsRepository>(
  (ref) => ApiConfig.useFakeApi
      ? FakeCardSettingsRepository()
      : ApiCardSettingsRepository(ref.watch(apiClientProvider)),
);

/// 월간 플랜 저장소. `USE_FAKE_API=false`면 백엔드 API를 쓴다.
final monthlyPlanRepositoryProvider = Provider<MonthlyPlanRepository>(
  (ref) => ApiConfig.useFakeApi
      ? FakeMonthlyPlanRepository(currentMonth: ref.watch(currentMonthProvider))
      : ApiMonthlyPlanRepository(
          ref.watch(apiClientProvider),
          ref.watch(cardRepositoryProvider),
        ),
);

/// 월간 플랜 화면에서 보고 있는 달. 이번 달에서 시작하고, 이번 달 뒤로는 넘어가지 않는다.
final selectedPlanMonthProvider = NotifierProvider<SelectedPlanMonth, DateTime>(
  SelectedPlanMonth.new,
);

class SelectedPlanMonth extends Notifier<DateTime> {
  @override
  DateTime build() => ref.watch(currentMonthProvider);

  bool get canGoNext => state.isBefore(ref.read(currentMonthProvider));

  void previous() => state = DateTime(state.year, state.month - 1);

  void next() {
    if (canGoNext) state = DateTime(state.year, state.month + 1);
  }
}

/// 달별 플랜. 그 달에 만든 플랜이 없으면 null.
/// 홈과 월간 플랜 탭이 같은 달을 보면 같은 상태를 함께 쓴다 (한쪽에서 바꾸면 다른 쪽에도 반영).
final monthlyPlanProvider =
    AsyncNotifierProvider.family<MonthlyPlanNotifier, MonthlyPlan?, DateTime>(
      MonthlyPlanNotifier.new,
    );

class MonthlyPlanNotifier extends AsyncNotifier<MonthlyPlan?> {
  MonthlyPlanNotifier(this.month);

  final DateTime month;

  MonthlyPlanRepository get _repository =>
      ref.read(monthlyPlanRepositoryProvider);

  @override
  Future<MonthlyPlan?> build() async {
    final repository = ref.watch(monthlyPlanRepositoryProvider);
    final plan = await repository.fetchPlan(month);
    // 서버가 새 거래·예정지출을 반영해 다시 계산하는 중이면, 끝난 뒤 새 플랜을 불러온다.
    if (plan?.recalculationJobId case final jobId?) {
      unawaited(
        repository.waitForRecalculation(jobId).then((_) {
          if (ref.mounted) ref.invalidateSelf();
        }),
      );
    }
    return plan;
  }

  /// 소비예산을 [budget]으로 바꿔 플랜을 다시 계산하고, 바뀐 플랜을 돌려준다.
  /// 계산하는 동안에도 지금 플랜을 그대로 보여준다.
  Future<MonthlyPlan> recalculate(int budget) async {
    final plan = await _repository.recalculate(month, budget: budget);
    state = AsyncData(plan);
    return plan;
  }

  /// 최근 플랜 변경을 확인 처리해 안내 띠를 없앤다.
  Future<void> confirmChange() async {
    final plan = state.value;
    if (plan == null || plan.change == null) return;
    await _repository.confirmChange(plan.month);
    state = AsyncData(plan.withoutChange());
  }
}

/// 보고 있는 달의 카드별 플랜 상세 (PLAN-02). 카드가 없으면 null.
/// 월간 플랜이 바뀌면(재계산·확인) 다시 불러온다.
final cardPlanDetailProvider = FutureProvider.autoDispose
    .family<CardPlanDetail?, String>((ref, cardId) async {
      final month = ref.watch(selectedPlanMonthProvider);
      await ref.watch(monthlyPlanProvider(month).future);
      return ref
          .watch(monthlyPlanRepositoryProvider)
          .fetchCardPlan(month, cardId);
    });

/// 보고 있는 달의 업종별 플랜 상세 (PLAN-03). 플랜이 없으면 null.
final categoryPlanDetailProvider = FutureProvider.autoDispose
    .family<CategoryPlanDetail?, SpendingCategory>((ref, category) async {
      final month = ref.watch(selectedPlanMonthProvider);
      await ref.watch(monthlyPlanProvider(month).future);
      return ref
          .watch(monthlyPlanRepositoryProvider)
          .fetchCategoryPlan(month, category);
    });

/// 분석 대상 카드 선택을 바꾼 뒤 이번 달 플랜을 같은 예산으로 다시 계산한다.
/// 서버는 선택 변경(`PUT /api/cards/selection`)만으로는 플랜을 다시 계산하지 않아서다.
/// 이번 달 플랜이 없거나 다시 계산하지 못하면(예: 분석 대상 카드가 하나도 없음) 조용히 넘어간다.
/// 화면이 닫혀도 끝까지 하도록 [ProviderContainer]로 부른다.
Future<void> recalculatePlanAfterSelection(ProviderContainer container) async {
  try {
    final month = container.read(currentMonthProvider);
    final plan = await container.read(monthlyPlanProvider(month).future);
    if (plan == null) return;
    await container
        .read(monthlyPlanProvider(month).notifier)
        .recalculate(plan.budget);
    container
      ..invalidate(cardPlanDetailProvider)
      ..invalidate(categoryPlanDetailProvider);
  } catch (_) {
    // 다음 거래 반영 재계산 때 반영된다.
  }
}

/// 카드 혜택 자료 기준일 저장소. `USE_FAKE_API=false`면 백엔드 API를 쓴다.
final benefitMetaRepositoryProvider = Provider<BenefitMetaRepository>(
  (ref) => ApiConfig.useFakeApi
      ? const FakeBenefitMetaRepository()
      : ApiBenefitMetaRepository(ref.watch(apiClientProvider)),
);

/// 혜택 계산 기준 문구 (예: "2026.10. 기준"). 모르거나 불러오지 못하면 null.
final benefitBasisLabelProvider = FutureProvider<String?>((ref) async {
  try {
    return benefitBasisLabel(
      await ref.watch(benefitMetaRepositoryProvider).fetchSourceDate(),
    );
  } catch (_) {
    return null;
  }
});
