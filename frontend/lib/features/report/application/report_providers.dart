import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_config.dart';
import '../../../core/network/api_providers.dart';
import '../../onboarding/application/onboarding_data_providers.dart';
import '../../plan/application/monthly_plan_providers.dart';
import '../data/report_repository.dart';
import '../domain/monthly_report.dart';

/// 리포트 저장소. `USE_FAKE_API=false`면 백엔드 API를 쓴다.
final reportRepositoryProvider = Provider<ReportRepository>(
  (ref) => ApiConfig.useFakeApi
      ? FakeReportRepository(currentMonth: ref.watch(currentMonthProvider))
      : ApiReportRepository(
          ref.watch(apiClientProvider),
          ref.watch(cardRepositoryProvider),
        ),
);

/// 리포트를 볼 수 있는 달(최근 달부터)과 처음 보여줄 달.
final reportMonthsProvider = FutureProvider.autoDispose<ReportMonths>(
  (ref) => ref.watch(reportRepositoryProvider).fetchMonths(),
);

/// 사용자가 고른 달. null이면 서버가 정한 처음 보여줄 달.
final selectedReportMonthProvider =
    NotifierProvider<SelectedReportMonth, DateTime?>(SelectedReportMonth.new);

class SelectedReportMonth extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void select(DateTime month) => state = DateTime(month.year, month.month);
}

/// 달별 리포트. 그 달 거래가 없으면 null.
final monthlyReportProvider = FutureProvider.autoDispose
    .family<MonthlyReport?, DateTime>(
      (ref, month) => ref.watch(reportRepositoryProvider).fetchReport(month),
    );
