import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../plan/application/monthly_plan_providers.dart';
import '../data/report_repository.dart';
import '../domain/monthly_report.dart';

/// 리포트 저장소. 서버 API가 없어 실제 모드에서도 가짜 데이터를 쓴다 (docs/api/report.md 참고).
final reportRepositoryProvider = Provider<ReportRepository>(
  (ref) => FakeReportRepository(currentMonth: ref.watch(currentMonthProvider)),
);

/// 리포트를 볼 수 있는 달. 최근 달부터.
final reportMonthsProvider = FutureProvider.autoDispose<List<DateTime>>(
  (ref) => ref.watch(reportRepositoryProvider).fetchMonths(),
);

/// 사용자가 고른 달. null이면 볼 수 있는 가장 최근 달.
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
