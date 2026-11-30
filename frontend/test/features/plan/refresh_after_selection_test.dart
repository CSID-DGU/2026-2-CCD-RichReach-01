import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/plan/application/monthly_plan_providers.dart';
import 'package:frontend/features/plan/data/monthly_plan_repository.dart';
import 'package:frontend/features/plan/domain/monthly_plan.dart';

import '../../helpers/pump_app.dart';

/// 플랜 조회·재계산 요청 수를 세는 저장소.
class _CountingPlans extends FakeMonthlyPlanRepository {
  _CountingPlans()
    : super(
        currentMonth: testCurrentMonth,
        delay: Duration.zero,
        recalculateDelay: Duration.zero,
      );

  var fetched = 0;
  var recalculated = 0;

  @override
  Future<MonthlyPlan?> fetchPlan(DateTime month) {
    fetched++;
    return super.fetchPlan(month);
  }

  @override
  Future<MonthlyPlan> recalculate(DateTime month, {required int budget}) {
    recalculated++;
    return super.recalculate(month, budget: budget);
  }
}

void main() {
  test('카드 선택을 바꾼 뒤에는 플랜을 다시 불러오기만 하고, 재계산은 서버에 맡긴다', () async {
    final plans = _CountingPlans();
    final container = ProviderContainer(
      overrides: [
        monthlyPlanRepositoryProvider.overrideWithValue(plans),
        currentMonthProvider.overrideWithValue(testCurrentMonth),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(
      monthlyPlanProvider(testCurrentMonth),
      (_, _) {},
    );
    addTearDown(sub.close);
    await container.read(monthlyPlanProvider(testCurrentMonth).future);
    expect(plans.fetched, 1);

    refreshPlanAfterSelection(container);
    await container.read(monthlyPlanProvider(testCurrentMonth).future);

    expect(plans.fetched, 2);
    expect(plans.recalculated, 0);
  });
}
