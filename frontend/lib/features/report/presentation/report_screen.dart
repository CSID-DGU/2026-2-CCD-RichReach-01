import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_route.dart';
import '../../../core/assets/app_assets.dart';
import '../../../core/formatters/money_formatter.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/progress_track.dart';
import '../../../core/widgets/summary_card.dart';
import '../../onboarding/application/budget_plan_providers.dart';
import '../../onboarding/presentation/load_failure_view.dart';
import '../../onboarding/presentation/onboarding_images.dart';
import '../../plan/application/monthly_plan_providers.dart';
import '../../plan/presentation/plan_dashboard_widgets.dart';
import '../../settings/application/settings_providers.dart';
import '../../settings/application/transaction_sync.dart';
import '../../settings/data/connection_management_repository.dart';
import '../application/report_providers.dart';
import '../domain/monthly_report.dart';

/// 리포트 탭의 세 화면.
enum ReportTab {
  summary('월간 요약'),
  missed('놓친 혜택'),
  gap('사용 방식 비교');

  const ReportTab(this.label);

  final String label;
}

/// REPORT-01 월간 요약 · 02 놓친 혜택 · 03 과거 비교. 위의 칩으로 화면을, 오른쪽 위 칩으로 달을 바꾼다.
/// 실제 모드에서는 같은 월간 리포트 응답을 세 탭에서 공유한다.
class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  ReportTab _tab = ReportTab.summary;

  @override
  Widget build(BuildContext context) {
    final months = ref.watch(reportMonthsProvider);
    final selected = ref.watch(selectedReportMonthProvider);
    final month = selected ?? months.value?.defaultMonth ?? months.value?.months.firstOrNull;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: switch (months) {
          AsyncError() => LoadFailureView(
            message: '리포트를 불러오지 못했어요.',
            onRetry: () => ref.invalidate(reportMonthsProvider),
          ),
          _ when month == null && months.isLoading => const Center(
            child: CircularProgressIndicator(),
          ),
          _ when month == null => const _NoReport(),
          _ => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ReportHeader(
                month: month,
                onPickMonth: () => _pickMonth(months.value?.months ?? const [], month),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimens.screenPadding,
                  12,
                  AppDimens.screenPadding,
                  12,
                ),
                child: _TabChips(
                  selected: _tab,
                  onSelected: (tab) => setState(() => _tab = tab),
                ),
              ),
              Expanded(
                child: _ReportBody(month: month, tab: _tab),
              ),
            ],
          ),
        },
      ),
    );
  }

  Future<void> _pickMonth(List<DateTime> months, DateTime current) async {
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            const Text('리포트 달 선택', style: AppTextStyles.bodyStrong),
            const SizedBox(height: 8),
            for (final m in months)
              ListTile(
                title: Text('${m.year}년 ${m.month}월'),
                trailing: _sameMonth(m, current)
                    ? const Icon(Icons.check, color: AppColors.primary)
                    : null,
                onTap: () => Navigator.of(context).pop(m),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked != null) {
      ref.read(selectedReportMonthProvider.notifier).select(picked);
    }
  }
}

bool _sameMonth(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month;

/// 연도와 월을 함께 표시한다.
class _ReportHeader extends ConsumerWidget {
  const _ReportHeader({required this.month, required this.onPickMonth});

  final DateTime month;
  final VoidCallback onPickMonth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inProgress = switch (ref.watch(monthlyReportProvider(month))) {
      AsyncData(value: final report?) => report.inProgress,
      _ => false,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(36, 8, 35, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${month.year}년 ${month.month}월 리포트${inProgress ? ' · 집계 중' : ''}',
              style: AppTextStyles.title.copyWith(
                fontSize: 24,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
          Semantics(
            button: true,
            label: '리포트 달 바꾸기',
            child: _Chip(label: '${month.month}월', onTap: onPickMonth),
          ),
        ],
      ),
    );
  }
}

/// 둥근 칩. [selected]면 보라 바탕.
class _Chip extends StatelessWidget {
  const _Chip({required this.label, this.selected = false, this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(999);
    return Material(
      color: selected ? AppColors.primary : AppColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: selected
            ? BorderSide.none
            : const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            label,
            style: AppTextStyles.caption.copyWith(
              fontSize: 11,
              height: 1.45,
              fontWeight: FontWeight.w500,
              color: selected ? AppColors.onPrimary : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _TabChips extends StatelessWidget {
  const _TabChips({required this.selected, required this.onSelected});

  final ReportTab selected;
  final ValueChanged<ReportTab> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final tab in ReportTab.values) ...[
          if (tab != ReportTab.values.first) const SizedBox(width: 8),
          _Chip(
            label: tab.label,
            selected: tab == selected,
            onTap: () => onSelected(tab),
          ),
        ],
      ],
    );
  }
}

class _NoReport extends ConsumerStatefulWidget {
  const _NoReport();

  @override
  ConsumerState<_NoReport> createState() => _NoReportState();
}

class _NoReportState extends ConsumerState<_NoReport> {
  /// 동기화 중일 때 상태를 다시 확인하는 간격
  static const _pollInterval = Duration(seconds: 3);

  Timer? _poll;
  bool _retrying = false;

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  /// 동기화가 끝날 때까지 연결 상태와 달 목록을 다시 받는다.
  void _pollWhileSyncing() {
    if (_poll?.isActive ?? false) return;
    _poll = Timer(_pollInterval, () {
      if (!mounted) return;
      ref
        ..invalidate(connectionListProvider)
        ..invalidate(reportMonthsProvider);
    });
  }

  Future<void> _retry() async {
    setState(() => _retrying = true);
    final outcome = await syncTransactionsNow(
      ProviderScope.containerOf(context),
    );
    if (!mounted) return;
    setState(() => _retrying = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(outcome.message)));
  }

  @override
  Widget build(BuildContext context) {
    final connections = ref.watch(connectionListProvider);
    final statuses = [
      for (final c in connections.value ?? const <ConnectedCompany>[]) c.status,
    ];
    if (_retrying ||
        connections.isLoading && !connections.hasValue ||
        statuses.contains(ConnectionStatus.syncing)) {
      if (!_retrying && connections.hasValue) _pollWhileSyncing();
      return const _EmptyMessage(message: '지난달 거래를 불러오고 있어요', loading: true);
    }
    if (statuses.contains(ConnectionStatus.failed)) {
      return _EmptyMessage(
        message: '지난달 거래를 모두 불러오지 못했어요',
        action: TextButton(onPressed: _retry, child: const Text('다시 불러오기')),
      );
    }
    return const _EmptyMessage(message: '연결한 카드에서 지난달 거래를 찾지 못했어요');
  }
}

class _EmptyMessage extends StatelessWidget {
  const _EmptyMessage({
    required this.message,
    this.loading = false,
    this.action,
  });

  final String message;
  final bool loading;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading) ...[
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
          ],
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTextStyles.description,
          ),
          if (action case final action?) ...[const SizedBox(height: 8), action],
        ],
      ),
    );
  }
}

class _Pending extends StatelessWidget {
  const _Pending(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(message, style: AppTextStyles.description),
    ),
  );
}

class _ReportBody extends ConsumerStatefulWidget {
  const _ReportBody({required this.month, required this.tab});

  final DateTime month;
  final ReportTab tab;

  @override
  ConsumerState<_ReportBody> createState() => _ReportBodyState();
}

class _ReportBodyState extends ConsumerState<_ReportBody> {
  MonthlyReport? _lastReport;

  @override
  void didUpdateWidget(covariant _ReportBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameMonth(oldWidget.month, widget.month)) _lastReport = null;
  }

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(monthlyReportProvider(widget.month));
    if (current case AsyncData(value: final report?)) _lastReport = report;
    return current.when(
      loading: () => _lastReport == null
          ? const Center(child: CircularProgressIndicator())
          : _reportList(_lastReport!, stale: true),
      error: (_, _) => _lastReport == null
          ? LoadFailureView(
              message: '리포트를 불러오지 못했어요.',
              onRetry: () => ref.invalidate(monthlyReportProvider(widget.month)),
            )
          : _reportList(_lastReport!, stale: true),
      data: (report) => report == null
          ? const Center(child: Text('이 달에는 리포트를 만들 거래가 없어요.',
              style: AppTextStyles.description))
          : _reportList(report),
    );
  }

  Widget _reportList(MonthlyReport report, {bool stale = false}) => RefreshIndicator(
    onRefresh: () async {
      ref.invalidate(reportMonthsProvider);
      final refreshed = ref.refresh(monthlyReportProvider(widget.month).future);
      await refreshed;
    },
    child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppDimens.screenPadding,
                0,
                AppDimens.screenPadding,
                24,
              ),
              children: [
                if (stale) ...[
                  const Text('새 데이터를 불러오지 못해 마지막으로 조회한 결과를 보여줍니다.',
                      style: AppTextStyles.description),
                  TextButton(onPressed: () => ref.invalidate(monthlyReportProvider(widget.month)),
                      child: const Text('다시 시도')),
                ],
                ...(switch (widget.tab) {
                ReportTab.summary => _summary(context, ref, report),
                ReportTab.missed => report.missed == null
                    ? const [_Pending('놓친 혜택 분석은 준비 중이에요.')]
                    : _missed(context, report),
                ReportTab.gap => report.gap == null
                    ? const [_Pending('같은 소비에서 받을 수 있는 추가 혜택을\n아직 계산하지 못했어요.')]
                    : _gap(report),
                }),
              ],
            ),
  );

  // ---- REPORT-01 월간 요약 ----

  List<Widget> _summary(
    BuildContext context,
    WidgetRef ref,
    MonthlyReport report,
  ) {
    final s = report.summary;
    final maxBenefit = s.cardBenefits.fold(
      0,
      (m, c) => (c.benefit ?? 0) > m ? c.benefit! : m,
    );
    return [
      SummaryCard(
        padding: const EdgeInsets.fromLTRB(18, 17, 18, 17),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${report.month.month}월 실제 사용 카드 기준 예상 혜택', style: _cardLabel),
                  const SizedBox(height: 40),
                  Text(s.receivedBenefit == null ? '계산 불가' : formatWon(s.receivedBenefit!), style: _cardAmount),
                  if (s.expectedBenefit case final expected?) ...[
                    const SizedBox(height: 6),
                    _LightPill('${s.optimizationStatus == 'OPTIMAL' ? '같은 소비의 최대 혜택' : '재배분 시 예상 혜택'}  ${formatWon(expected)}'),
                  ],
                ],
              ),
            ),
            if (s.achievement case final ratio?)
              UsageDonut(
                ratio: ratio < 1 && ratio >= 0.995 ? 0.99 : ratio,
                topLabel: '혜택 실현률',
                label: '실현',
                semanticsLabel: '혜택 실현률',
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      _Box(title: '혜택 금액 기준', body: '카드 혜택 규칙으로 계산한 예상 금액입니다. 카드사가 확정 지급한 금액은 아닙니다.'),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: _Metric(
              label: '가장 잘 활용한 카드',
              value: s.bestCard?.card.name ?? '-',
              caption: switch (s.bestCard) {
                final best? => best.benefit == null ? '계산 불가' : '혜택 ${formatWon(best.benefit!)}',
                null => null,
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _Metric(
              label: '가장 잘 활용한 업종',
              value: s.bestCategory?.category.label ?? '-',
              caption: switch (s.bestCategory) {
                final best? => best.benefit == null ? '계산 불가' : '혜택 ${formatWon(best.benefit!)}',
                null => null,
              },
            ),
          ),
        ],
      ),
      if (s.cardBenefits.isNotEmpty) ...[
        const SizedBox(height: 12),
        _Section(
          title: '카드별 혜택',
          children: [
            for (final c in s.cardBenefits.take(3))
              _BarRow(
                label: c.card.name,
                fraction: maxBenefit == 0 ? 0 : (c.benefit ?? 0) / maxBenefit,
                amount: c.benefit == null ? '계산 불가' : formatWon(c.benefit!),
              ),
            if (s.cardBenefits.length > 3)
              TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (context) => SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: ListView(
                        children: [
                          const Text('카드별 혜택 전체', style: AppTextStyles.sectionTitle),
                          const SizedBox(height: 12),
                          for (final c in s.cardBenefits)
                            ListTile(
                              title: Text(c.card.name),
                              subtitle: c.spendAmount == null ? null :
                                  Text('결제 ${formatWon(c.spendAmount!)} · ${c.transactionCount ?? 0}건'),
                              trailing: Text(c.benefit == null ? '계산 불가' : formatWon(c.benefit!)),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                child: const Text('전체 카드 보기'),
              ),
          ],
        ),
      ],
      if (s.nextMonthAdjustments.isNotEmpty) ...[
        const SizedBox(height: 12),
        _Box(
          title: '다음 달 예산 조정 제안',
          body: s.nextMonthAdjustments
              .map(
                (a) =>
                    '${a.category.label} 예산 ${a.amount > 0 ? '+' : '-'}${formatWon(a.amount.abs())}',
              )
              .join('\n'),
        ),
      ],
      if (report.dataStatus.hasUncalculated && !report.partial) ...[
        const SizedBox(height: 12),
        _Box(title: '일부 계산 불가',
          body: '거래 ${report.dataStatus.totalCount}건 중 ${report.dataStatus.calculatedCount}건의 혜택을 계산했어요.'),
      ],
      if (report.partial) ...[
        const SizedBox(height: 12),
        _Box(title: report.collectionState == 'FAILED' ? '수집 실패'
            : report.collectionIncomplete ? '부분 집계' : report.inProgress ? '집계 중' : '일부 계산 불가',
          body: report.collectionState == 'FAILED'
              ? '거래 수집이 실패해 비교 차액을 표시할 수 없습니다.'
              : report.collectionIncomplete && report.collectionState == 'UNKNOWN'
                  ? '거래 수집 범위를 확인할 수 없어 비교 차액을 표시하지 않습니다.'
              : report.collectionIncomplete && report.collectedFrom != null
                  ? '${report.collectedFrom!.year}년 ${report.collectedFrom!.month}월 ${report.collectedFrom!.day}일부터 수집한 거래 기준입니다. 비교 차액은 표시하지 않습니다.'
                  : report.inProgress ? '이번 달 거래를 집계하고 있습니다.'
                      : '일부 거래의 혜택을 계산할 수 없습니다.'),
      ],
      ..._nextPlanButton(context, ref, report),
    ];
  }

  /// 리포트 달 다음 달의 플랜이 없으면 "N월 플랜 만들기". 이번 달 플랜만 만들 수 있다.
  List<Widget> _nextPlanButton(
    BuildContext context,
    WidgetRef ref,
    MonthlyReport report,
  ) {
    // 리포트 달의 다음 달. 플랜은 이번 달만 만들 수 있어, 다음 달이 이번 달이고 플랜이 아직 없을 때만 보인다.
    // (다음 달 플랜이 이미 있거나, 다음 달이 이미 지난 달이면 숨긴다)
    final next = DateTime(report.month.year, report.month.month + 1);
    if (!_sameMonth(next, ref.watch(currentMonthProvider))) return const [];
    final plan = ref.watch(monthlyPlanProvider(next));
    if (!plan.hasValue) return const [];
    if (plan.value != null) {
      return [
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: PrimaryButton(
            label: '${next.month}월 플랜 보기',
            onPressed: () => context.go(AppRoute.monthlyPlan.path),
          ),
        ),
      ];
    }
    return [
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: PrimaryButton(
          label: '${next.month}월 플랜 만들기',
          onPressed: () {
            // 새 달 예산 초안(지난달 예산)으로 채운 소비패턴·예산 화면에서 플랜을 만든다.
            ref.invalidate(monthDraftProvider);
            final proposed = report.nextMonthProposedBudget;
            if (proposed != null) {
              ref.read(reportBudgetProposalProvider.notifier).set(proposed);
            } else {
              ref.read(reportBudgetProposalProvider.notifier).clear();
            }
            context.push(AppRoute.budget.path).then((_) {
              if (context.mounted) ref.read(reportBudgetProposalProvider.notifier).clear();
            });
          },
        ),
      ),
    ];
  }

  // ---- REPORT-02 놓친 혜택 ----

  List<Widget> _missed(BuildContext context, MonthlyReport report) {
    final m = report.missed!;
    final maxReason = m.reasons.fold(0, (x, r) => r.amount > x ? r.amount : x);
    return [
      SummaryCard(
        padding: const EdgeInsets.fromLTRB(18, 17, 18, 17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${report.month.month}월 달 놓친 것으로\n추정되는 혜택',
                        style: _cardLabel,
                      ),
                      const SizedBox(height: 22),
                      Text(m.total == null ? '계산 불가' : formatWon(m.total!), style: _cardAmount),
                    ],
                  ),
                ),
                Image.asset(
                  AppAssets.firstPlanGeneration,
                  width: 109,
                  height: 79,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                ),
              ],
            ),
            const SizedBox(height: 6),
            _LightPill(m.total == null
                ? '같은 소비에서 받을 수 있는 추가 혜택을 아직 계산하지 못했어요.'
                : '계산 거래 ${m.eligibleCount}건 중 ${m.missedCount}건에서 추가 혜택을 확인했어요.'),
          ],
        ),
      ),
      if (m.reasons.isNotEmpty) ...[
        const SizedBox(height: 12),
        _Section(
          title: '놓친 원인',
          children: [
            for (final r in m.reasons)
              _BarRow(
                label: r.reason.label,
                fraction: maxReason == 0 ? 0 : r.amount / maxReason,
                amount: formatWon(r.amount),
              ),
          ],
        ),
      ],
      if (m.offsettingLoss > 0) ...[
        const SizedBox(height: 12),
        _Box(title: '월 한도 재배분',
          body: '다른 거래에서 줄어든 혜택 ${formatWon(m.offsettingLoss)}을 반영한 순차액입니다.'),
      ],
      if (m.transactions.isNotEmpty) ...[
        const SizedBox(height: 12),
        _Section(
          title: '놓친 거래',
          children: [
            for (final t in m.transactions.take(3)) _MissedRow(transaction: t),
            if (m.transactions.length > 3)
              TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (context) => SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: ListView(
                        children: [
                          const Text('놓친 거래 전체', style: AppTextStyles.sectionTitle),
                          const SizedBox(height: 12),
                          for (final t in m.transactions) _MissedRow(transaction: t),
                        ],
                      ),
                    ),
                  ),
                ),
                child: Text('전체 ${m.transactions.length}건 보기'),
              ),
          ],
        ),
      ],
    ];
  }

  // ---- REPORT-03 과거 비교 ----

  List<Widget> _gap(MonthlyReport report) {
    final g = report.gap!;
    return [
      SummaryCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(g.preJoin ? '가입 전 혜택 비교' :
                          g.habitBenefit == null ? '사용 방식 비교' : 'Benefit Gap', style: _cardLabel),
                      const SizedBox(height: 4),
                      if (g.gap != null)
                        Text(
                          '${g.preJoin ? '실제 사용' : '기존 방식'} 대비 ${g.maximumProven ? '최대 ' : ''}예상 추가 혜택',
                          style: _cardLabel,
                        ),
                      const SizedBox(height: 4),
                      Text(
                        g.gap == null
                            ? '비교 불가'
                            : '+${formatWon(g.gap!)}',
                        style: _cardAmount,
                      ),
                    ],
                  ),
                ),
                if (g.improvement case final ratio? when ratio <= 1)
                  UsageDonut(
                    ratio: ratio,
                    topLabel: '예상 개선율',
                    label: '달성',
                    semanticsLabel: '혜택 개선율',
                  ),
                if (g.improvement case final ratio? when ratio > 1)
                  Text('예상 개선율 ${(ratio * 100).toStringAsFixed(0)}%', style: _cardLabel),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: Color(0x4DFFFFFF)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _GapAmount(
                    label: g.preJoin || g.habitBenefit == null
                        ? '실제 사용 카드 기준' : '기존 사용 방식',
                    amount: g.preJoin || g.habitBenefit == null
                        ? g.actualBenefit : g.habitBenefit,
                  ),
                ),
                if (!g.preJoin && g.habitBenefit != null) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: _GapAmount(
                      label: '실제 사용 카드 기준',
                      amount: g.actualBenefit,
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                Expanded(
                  child: _GapAmount(
                    label: g.maximumProven ? '최적 배분 시' : '재배분 시',
                    amount: g.optimalBenefit,
                  ),
                ),
              ],
            ),
            if (g.preJoin && g.gap != null) ...[
              const SizedBox(height: 10),
              Text(
                g.gap == 0
                    ? (g.maximumProven ? '계산 범위에서 더 받을 수 있는 혜택이 없었어요' : '추가 혜택을 확인하지 못했어요')
                    : '${report.month.month}월에 같은 소비를 카드루트 추천 방식으로 결제했다면, 혜택을 ${g.maximumProven ? '최대 ' : ''}${formatWon(g.gap!)} 더 받을 수 있었어요.',
                style: _cardLabel,
              ),
            ],
          ],
        ),
      ),
      if (g.changes.isNotEmpty) ...[
        const SizedBox(height: 12),
        _Section(
          title: '어떻게 달라지나요?',
          children: [for (final c in g.changes) _ChangeRow(change: c)],
        ),
      ],
      if (g.cardTransitions.isNotEmpty) ...[
        const SizedBox(height: 12),
        _Section(
          title: '카드 전환 상세',
          children: [
            for (final transition in g.cardTransitions)
              ListTile(
                dense: true,
                title: Text('${transition.fromCard?.name ?? '카드 확인 불가'} → ${transition.toCard?.name ?? '카드 확인 불가'}'),
                subtitle: Text('${transition.transactionCount}건 · ${formatWon(transition.spendAmount)}'),
                trailing: Text('${transition.benefitDifference >= 0 ? '+' : ''}${formatWon(transition.benefitDifference)}'),
              ),
          ],
        ),
      ],
      if (report.comparisonNote != null) ...[
        const SizedBox(height: 12),
        _Box(title: '비교 안내', body: report.comparisonNote!),
      ],
      const SizedBox(height: 12),
      _Box(
        title: '시뮬레이션 기준',
        body: '${g.cardBasis == 'CURRENT_CONNECTED_CARDS' ? '현재 연결된 카드 기준 시뮬레이션\n' : ''}'
            '${report.sourceSnapshotDate == null ? '' : '혜택 자료 기준일: ${report.sourceSnapshotDate!.year}-${report.sourceSnapshotDate!.month.toString().padLeft(2, '0')}-${report.sourceSnapshotDate!.day.toString().padLeft(2, '0')}\n'}'
            '• 실제 과거 거래금액과 업종을 그대로 사용\n'
            '• 실적·월 한도와 정량화 가능한 혜택만 반영\n'
            '• 마일리지·라운지·바우처는 계산에서 제외',
      ),
    ];
  }
}

TextStyle get _cardLabel => AppTextStyles.bodyStrong.copyWith(
  fontSize: 13,
  height: 1.35,
  color: AppColors.onPrimary,
);

TextStyle get _cardAmount => AppTextStyles.title.copyWith(
  fontSize: 22,
  fontWeight: FontWeight.w600,
  height: 1.35,
  color: AppColors.onPrimary,
);

/// 요약 카드 안의 연보라 알약 (예: "예상 혜택 32,400원").
class _LightPill extends StatelessWidget {
  const _LightPill(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.primarySubtle,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: AppTextStyles.caption.copyWith(
          fontSize: 10,
          height: 1.35,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}

/// 테두리가 있는 흰 상자 (가장 잘 활용한 카드·업종, 카드별 혜택 등).
class _Outlined extends StatelessWidget {
  const _Outlined({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, this.caption});

  final String label;
  final String value;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return _Outlined(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyles.caption.copyWith(
              fontSize: 11,
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 3),
          // 카드 이름이 길면 줄을 바꾸지 않고 글자를 줄여 한 줄에 맞춘다.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: AppTextStyles.title.copyWith(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                height: 1.45,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            caption ?? ' ',
            style: AppTextStyles.caption.copyWith(
              fontSize: 10,
              height: 1.45,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

/// 제목과 목록이 있는 상자 (카드별 혜택, 놓친 원인, 놓친 거래, 어떻게 달라지나요?).
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return _Outlined(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 26,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                title,
                style: AppTextStyles.bodyStrong.copyWith(
                  fontSize: 16,
                  height: 1.45,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const SizedBox(height: 6),
            child,
          ],
        ],
      ),
    );
  }
}

/// 이름 · 막대 · 금액 한 줄.
class _BarRow extends StatelessWidget {
  const _BarRow({
    required this.label,
    required this.fraction,
    required this.amount,
  });

  final String label;
  final double fraction;
  final String amount;

  @override
  Widget build(BuildContext context) {
    final text = AppTextStyles.body.copyWith(fontSize: 12, height: 1.45);
    return SizedBox(
      height: 34,
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.copyWith(fontWeight: FontWeight.w500),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 96,
            child: ProgressTrack(
              fraction: fraction.clamp(0.0, 1.0),
              height: 8,
              backgroundColor: AppColors.primarySubtle,
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 58,
            child: Text(
              amount,
              textAlign: TextAlign.right,
              style: text.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// 놓친 거래 한 줄: 업종 아이콘, 가맹점, "11월 17일 · 카드", 더 받을 혜택, "○○ 사용했을 시".
class _MissedRow extends StatelessWidget {
  const _MissedRow({required this.transaction});

  final MissedTransaction transaction;

  /// 가운데 회색 글자(날짜·쓴 카드)와 오른쪽 보라색 글자(더 유리한 카드)의 너비 비율 (9 : 11)
  static const _usedFlex = 9;
  static const _betterFlex = 11;

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final strong = AppTextStyles.bodyStrong.copyWith(
      fontSize: 14,
      height: 1.45,
    );
    final sub = AppTextStyles.caption.copyWith(fontSize: 11, height: 1.45);
    final purple = sub.copyWith(color: AppColors.primary);
    return InkWell(
      onTap: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ListView(
              shrinkWrap: true,
              children: [
                Text(t.merchantName, style: AppTextStyles.sectionTitle),
                const SizedBox(height: 12),
                Text('${t.approvedAt.year}년 ${t.approvedAt.month}월 ${t.approvedAt.day}일 · ${t.category.label}'),
                if (t.spendAmount != null) Text('결제 금액 ${formatWon(t.spendAmount!)}'),
                Text('실제 카드: ${t.usedCard?.name ?? '카드 정보 없음'} · ${t.actualBenefit == null ? '혜택 미확인' : formatWon(t.actualBenefit!)}'),
                Text('재배분 카드: ${t.betterCard?.name ?? '카드 정보 없음'} · ${t.reallocatedBenefit == null ? '혜택 미확인' : formatWon(t.reallocatedBenefit!)}'),
                const SizedBox(height: 8),
                Text('월 전체 거래를 재배분한 결과, 이 거래의 혜택 차이는 +${formatWon(t.missedBenefit)}입니다.'),
                if (t.actualBenefitByRule.isNotEmpty || t.reallocatedBenefitByRule.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text('적용된 계산 규칙', style: AppTextStyles.bodyStrong),
                  for (final entry in t.actualBenefitByRule.entries)
                    Text('실제 카드 · ${entry.key}: ${formatWon(entry.value)}'),
                  for (final entry in t.reallocatedBenefitByRule.entries)
                    Text('재배분 카드 · ${entry.key}: ${formatWon(entry.value)}'),
                ],
              ],
            ),
          ),
        ),
      ),
      child: SizedBox(
      height: 58,
      child: Row(
        children: [
          CategoryIcon(category: t.category, size: 40, iconSize: 18),
          const SizedBox(width: 12),
          // 회색(날짜·쓴 카드)과 보라색(더 유리한 카드) 글자의 너비를 나눠 둔다.
          // 카드 이름이 길면 카드 이름만 "…"로 줄이고, 날짜와 "사용했을 시"는 항상 보이게 한다.
          Expanded(
            flex: _usedFlex,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.merchantName,
                  style: strong,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Row(
                  children: [
                    Text(
                      '${t.approvedAt.month}월 ${t.approvedAt.day}일',
                      style: sub,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                  t.usedCard?.name ?? '실제 카드',
                        style: sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: _betterFlex,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('+${formatWon(t.missedBenefit)}', style: strong),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Text(
                        t.betterCard?.name ?? '재배분 카드',
                        style: purple,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(t.usedCard != null && t.betterCard != null &&
                        t.usedCard!.id == t.betterCard!.id
                        ? ' 같은 카드 재배분' : ' 사용했을 시', style: purple),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _GapAmount extends StatelessWidget {
  const _GapAmount({required this.label, required this.amount});

  final String label;
  final int? amount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyles.caption.copyWith(
              fontSize: 12,
              height: 1.45,
              color: SummaryCard.labelColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            amount == null ? '계산 불가' : formatWon(amount!),
            style: AppTextStyles.bodyStrong.copyWith(
              fontSize: 14,
              height: 1.45,
              color: AppColors.onPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// 업종 · "KB → 신한" · +늘어나는 혜택 한 줄.
class _ChangeRow extends StatelessWidget {
  const _ChangeRow({required this.change});

  final CategoryCardChange change;

  @override
  Widget build(BuildContext context) {
    final c = change;
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.category.label,
                  style: AppTextStyles.bodyStrong.copyWith(
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
                Text(
                  '동일한 소비금액 기준',
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 10,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          _Chip(label: c.fromCard == null || c.toCard == null
              ? '같은 카드 · 한도 배분 조정'
              : '${c.fromCard!.company.shortName} → ${c.toCard!.company.shortName}${c.otherTransitionCount > 0 ? ' 외 ${c.otherTransitionCount}개 조합' : ''}'),
          const SizedBox(width: 8),
          SizedBox(
            width: 64,
            child: Text(
              '${c.gain >= 0 ? '+' : '-'}${formatWon(c.gain.abs())}',
              textAlign: TextAlign.right,
              style: AppTextStyles.bodyStrong.copyWith(
                fontSize: 12,
                height: 1.45,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 제목과 설명 글만 있는 상자 (다음 달에 반영할 내용, 시뮬레이션 기준).
class _Box extends StatelessWidget {
  const _Box({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return _Outlined(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTextStyles.bodyStrong.copyWith(
              fontSize: 12,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            body,
            style: AppTextStyles.caption.copyWith(fontSize: 11, height: 1.45),
          ),
        ],
      ),
    );
  }
}
