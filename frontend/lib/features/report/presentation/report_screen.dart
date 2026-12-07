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
import '../../../core/widgets/word_wrap_text.dart';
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
  gap('과거 비교');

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
    final month =
        selected ??
        months.value?.defaultMonth ??
        months.value?.months.firstOrNull;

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
                onPickMonth: () =>
                    _pickMonth(months.value?.months ?? const [], month),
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

/// 연도와 월을 함께 표시한다. 진행 중인 달은 제목 대신 요약 위 계산 범위 안내로 알린다.
class _ReportHeader extends StatelessWidget {
  const _ReportHeader({required this.month, required this.onPickMonth});

  final DateTime month;
  final VoidCallback onPickMonth;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(36, 8, 35, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${month.year}년 ${month.month}월 리포트',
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
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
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
              onRetry: () =>
                  ref.invalidate(monthlyReportProvider(widget.month)),
            )
          : _reportList(_lastReport!, stale: true),
      data: (report) => report == null
          ? const Center(
              child: Text(
                '이 달에는 리포트를 만들 거래가 없어요.',
                style: AppTextStyles.description,
              ),
            )
          : _reportList(report),
    );
  }

  Widget _reportList(MonthlyReport report, {bool stale = false}) =>
      RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(reportMonthsProvider);
          final refreshed = ref.refresh(
            monthlyReportProvider(widget.month).future,
          );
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
              const Text(
                '새 리포트를 불러오지 못해 마지막으로 불러온 내용을 보여 드려요.',
                style: AppTextStyles.description,
              ),
              TextButton(
                onPressed: () =>
                    ref.invalidate(monthlyReportProvider(widget.month)),
                child: const Text('다시 시도'),
              ),
            ],
            ...(switch (widget.tab) {
              ReportTab.summary => _summary(context, ref, report),
              ReportTab.missed =>
                report.missed == null
                    ? const [_Pending('놓친 혜택 분석은 준비 중이에요.')]
                    : _missed(context, report),
              ReportTab.gap =>
                report.gap == null
                    ? const [_Pending('같은 소비에서 받을 수 있는 추가 혜택을\n아직 계산하지 못했어요.')]
                    : _gap(report),
            }),
          ],
        ),
      );

  /// 계산 범위 안내. 진행 중인 달, 계산하지 못한 거래, 수집 실패·기간 부족을 알린다. 없으면 null.
  /// 가맹점 미확인 거래의 기본 적립 추정을 보여 줄지. 거래를 일부만 수집한 달은
  /// 남은 한도를 몰라 추정이 어느 쪽으로 틀릴지 알 수 없어 보여 주지 않는다 (백엔드 #470 안내).
  static bool _showsEstimates(MonthlyReport report) =>
      !report.collectionIncomplete &&
      !report.dataStatus.collectionIncomplete &&
      report.collectionState != 'FAILED';

  static String? _coverageNote(MonthlyReport report) {
    final m = report.month.month;
    final status = report.dataStatus;
    final incomplete =
        report.collectionIncomplete || status.collectionIncomplete;
    final from = report.collectedFrom;
    final notes = [
      if (report.inProgress) '$m월은 아직 진행 중이라 오늘까지의 거래로 계산했어요.',
      if (status.hasUncalculated)
        '거래 ${status.totalCount}건 중 ${status.calculatedCount}건의 혜택을 계산했어요.',
      if (_showsEstimates(report))
        if (status.unidentifiedEstimatedBenefit case final estimated?
            when estimated > 0)
          '가맹점을 확인하지 못한 거래의 기본 적립은 약 ${formatWon(estimated)}으로 추정돼요.',
      if (report.collectionState == 'FAILED')
        '$m월 거래를 불러오지 못해 비교 금액은 보여 드릴 수 없어요.'
      else if (incomplete && !report.inProgress)
        from == null
            ? '$m월 거래를 모두 불러오지 못했어요. 수집된 거래 기준으로 계산했어요.'
            : '$m월 거래를 모두 불러오지 못했어요. ${from.month}월 ${from.day}일부터 수집된 거래 기준으로 계산했어요.',
    ];
    return notes.isEmpty ? null : notes.join('\n');
  }

  // ---- REPORT-01 월간 요약 ----

  List<Widget> _summary(
    BuildContext context,
    WidgetRef ref,
    MonthlyReport report,
  ) {
    final s = report.summary;
    // 거래가 전부 미확인이라 혜택을 계산하지 못한 카드에만 추정을 보여 준다.
    int? estimatedFor(CardBenefit c) => _showsEstimates(report)
        ? switch (c.estimatedBenefit) {
            final e? when e > 0 => e,
            _ => null,
          }
        : null;
    final maxBenefit = s.cardBenefits.fold(
      0,
      (m, c) => (c.benefit ?? 0) > m ? c.benefit! : m,
    );
    return [
      if (_coverageNote(report) case final note?) ...[
        _Notice(note),
        const SizedBox(height: 12),
      ],
      SummaryCard(
        padding: const EdgeInsets.fromLTRB(18, 17, 18, 17),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${report.month.month}월 달 받은 혜택', style: _cardLabel),
                  const SizedBox(height: 40),
                  Text(
                    s.receivedBenefit == null
                        ? '계산 불가'
                        : formatWon(s.receivedBenefit!),
                    style: _cardAmount,
                  ),
                  if (s.expectedBenefit case final expected?) ...[
                    const SizedBox(height: 6),
                    _LightPill('예상 혜택  ${formatWon(expected)}'),
                  ],
                ],
              ),
            ),
            if (s.achievement case final ratio?)
              UsageDonut(
                ratio: ratio < 1 && ratio >= 0.995 ? 0.99 : ratio,
                topLabel: '예상 혜택',
                label: '달성',
                semanticsLabel: '예상 혜택 달성률',
              )
            else
              // 그 달 플랜이 없어 달성률을 모르면, 놓친 혜택 카드처럼 카드 그림으로 자리를 채운다.
              Image.asset(
                AppAssets.firstPlanGeneration,
                width: 109,
                height: 79,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: _Metric(
              label: '가장 잘 활용한 카드',
              value: s.bestCard?.card.name ?? '-',
              caption: switch (s.bestCard) {
                final best? =>
                  best.benefit == null
                      ? '계산 불가'
                      : '혜택 ${formatWon(best.benefit!)}',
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
                final best? =>
                  best.benefit == null
                      ? '계산 불가'
                      : '혜택 ${formatWon(best.benefit!)}',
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
            for (final c in s.cardBenefits)
              _BarRow(
                label: c.card.name,
                fraction: maxBenefit == 0 ? 0 : (c.benefit ?? 0) / maxBenefit,
                amount: switch ((c.benefit, estimatedFor(c))) {
                  (final benefit?, _) => formatWon(benefit),
                  (null, final estimated?) => '약 ${formatWon(estimated)}',
                  _ => '계산 불가',
                },
              ),
            if (s.cardBenefits.any(
              (c) => c.benefit == null && estimatedFor(c) != null,
            ))
              WordWrapText(
                '* "약"이 붙은 금액은 가맹점을 확인하지 못한 거래에 카드의 기본 적립을 적용해 추정한 금액이에요.',
                style: _cardLabel.copyWith(
                  fontSize: 11,
                  height: 1.45,
                  fontWeight: FontWeight.w400,
                ),
              ),
          ],
        ),
      ],
      if (s.topAdjustments() case final adjustments
          when adjustments.isNotEmpty) ...[
        const SizedBox(height: 12),
        _Box(
          title: '다음 달에 반영할 내용',
          body: adjustments
              .map(
                (a) =>
                    '${a.category.label} 예산 ${a.amount > 0 ? '+' : '-'}${formatWon(a.amount.abs())}',
              )
              .join(' · '),
        ),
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
    // 플랜이 이미 있으면 월간 플랜 탭에서 보면 되니 버튼을 두지 않는다.
    if (!plan.hasValue || plan.value != null) return const [];
    return [
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: PrimaryButton(
          label: '${next.month}월 플랜 만들기',
          onPressed: () {
            // 새 달 예산 초안(지난달 예산)으로 채운 소비패턴·예산 화면에서 플랜을 만든다.
            ref.invalidate(monthDraftProvider);
            // 리포트의 다음 달 예산 제안은 디자인이 나올 때까지 예산 화면에 넘기지 않는다.
            context.push(AppRoute.budget.path);
          },
        ),
      ),
    ];
  }

  // ---- REPORT-02 놓친 혜택 ----

  /// 비교(REPORT-02·03)에서 뺀 가맹점 미확인 거래 안내. 없으면 빈 목록.
  static List<Widget> _unidentifiedNotice(MonthlyReport report) {
    final status = report.dataStatus;
    if (status.unidentifiedCount <= 0) return const [];
    final amount = status.unidentifiedAmount > 0
        ? '(${formatWon(status.unidentifiedAmount)})'
        : '';
    return [
      _Notice('가맹점을 확인하지 못한 ${status.unidentifiedCount}건$amount은 비교에서 제외했어요.'),
      const SizedBox(height: 12),
    ];
  }

  List<Widget> _missed(BuildContext context, MonthlyReport report) {
    final m = report.missed!;
    final maxReason = m.reasons.fold(0, (x, r) => r.amount > x ? r.amount : x);
    return [
      ..._unidentifiedNotice(report),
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
                      Text(
                        m.total == null ? '계산 불가' : formatWon(m.total!),
                        style: _cardAmount,
                      ),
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
            _LightPill(
              m.total == null
                  ? '같은 소비에서 받을 수 있는 추가 혜택을 아직 계산하지 못했어요.'
                  : '혜택 대상 ${m.eligibleCount}건 중 ${m.missedCount}건에서 더 유리한 카드가 있었어요.',
            ),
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
        _Box(
          title: '월 한도 재배분',
          body:
              '월 한도 때문에 다른 거래에서 줄어든 혜택 ${formatWon(m.offsettingLoss)}을 빼고 계산했어요.',
        ),
      ],
      if (m.transactions.isNotEmpty) ...[
        const SizedBox(height: 12),
        _Section(
          title: '놓친 거래',
          children: [
            for (final t in m.transactions) _MissedRow(transaction: t),
          ],
        ),
      ],
    ];
  }

  // ---- REPORT-03 과거 비교 ----

  /// 혜택이 늘어나는 업종만, 늘어나는 금액이 큰 순으로.
  static List<CategoryCardChange> _increases(BenefitGap g) =>
      g.changes.where((c) => c.gain > 0).toList()
        ..sort((a, b) => b.gain.compareTo(a.gain));

  List<Widget> _gap(MonthlyReport report) {
    final g = report.gap!;
    return [
      ..._unidentifiedNotice(report),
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
                      Text('Benefit Gap', style: _cardLabel),
                      const SizedBox(height: 4),
                      if (g.gap != null)
                        Text(
                          '기존 방식 대비 ${g.maximumProven ? '최대 ' : ''}예상 추가 혜택',
                          style: _cardLabel,
                        ),
                      const SizedBox(height: 4),
                      Text(
                        g.gap == null ? '비교 불가' : '+${formatWon(g.gap!)}',
                        style: _cardAmount,
                      ),
                      // Figma: 가입 전 리포트(A/O 두 칸)만 금액 아래에 설명 문장을 둔다.
                      if (g.preJoin && g.gap != null) ...[
                        const SizedBox(height: 10),
                        WordWrapText(
                          g.gap == 0
                              ? (g.maximumProven
                                    ? '계산 범위에서 더 받을 수 있는 혜택이 없었어요.'
                                    : '추가 혜택을 확인하지 못했어요.')
                              : '${report.month.month}월에 같은 소비를 카드루트 추천 방식으로 '
                                    '결제했다면, 혜택을 ${g.maximumProven ? '최대 ' : ''}'
                                    '${formatWon(g.gap!)} 더 받을 수 있었어요.',
                          style: _cardLabel.copyWith(
                            fontSize: 11,
                            height: 1.45,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                // 100%를 넘어도 계산값을 그대로 쓰고, 도넛은 가득 채운다.
                if (g.improvement case final ratio?)
                  UsageDonut(
                    ratio: ratio,
                    topLabel: '예상 개선율',
                    label: null,
                    semanticsLabel: '예상 개선율',
                  ),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: Color(0x4DFFFFFF)),
            const SizedBox(height: 10),
            Builder(
              builder: (context) {
                // 가입 후 리포트이고 B를 계산했으면 세 칸(기존 방식·실제·최적), 아니면 두 칸(실제·최적).
                final threeColumns = !g.preJoin && g.habitBenefit != null;
                return Row(
                  children: [
                    if (threeColumns) ...[
                      Expanded(
                        child: _GapAmount(
                          label: '기존 사용 방식',
                          amount: g.habitBenefit,
                          compact: true,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: _GapAmount(
                        label: '실제 사용 카드 기준',
                        amount: g.actualBenefit,
                        compact: threeColumns,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _GapAmount(
                        label: '최적 배분 시',
                        amount: g.optimalBenefit,
                        compact: threeColumns,
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
      if (_increases(g).isNotEmpty) ...[
        const SizedBox(height: 12),
        _Section(
          title: '어떻게 달라지나요?',
          children: [for (final c in _increases(g)) _ChangeRow(change: c)],
        ),
      ],
      // 서버 안내는 비교 금액을 숨길 때만 보여 준다. (카드 기준 안내는 시뮬레이션 기준과 겹친다)
      if (report.comparisonNote != null && g.gap == null) ...[
        const SizedBox(height: 12),
        _Box(title: '비교 안내', body: report.comparisonNote!),
      ],
      const SizedBox(height: 12),
      _Box(
        title: '시뮬레이션 기준',
        body:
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
            // "약 12,345원"처럼 길면 줄을 바꾸지 않고 글자를 줄인다.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                amount,
                maxLines: 1,
                textAlign: TextAlign.right,
                style: text.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 놓친 거래 한 줄: 업종 아이콘, 가맹점, "11월 17일 · 카드", 더 받을 혜택, "○○ 사용 시".
class _MissedRow extends StatelessWidget {
  const _MissedRow({required this.transaction});

  final MissedTransaction transaction;

  /// 가운데 회색 글자(날짜·쓴 카드)와 오른쪽 보라색 글자(더 유리한 카드)의 너비 비율 (11 : 9)
  static const _usedFlex = 11;
  static const _betterFlex = 9;

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final strong = AppTextStyles.bodyStrong.copyWith(
      fontSize: 14,
      height: 1.45,
    );
    final sub = AppTextStyles.caption.copyWith(fontSize: 11, height: 1.45);
    final purple = sub.copyWith(color: AppColors.primary);
    return SizedBox(
      height: 58,
      child: Row(
        children: [
          CategoryIcon(category: t.category, size: 40, iconSize: 18),
          const SizedBox(width: 12),
          // 회색(날짜·쓴 카드)과 보라색(더 유리한 카드) 글자의 너비를 나눠 둔다.
          // 카드 이름이 길면 카드 이름만 "…"로 줄이고, 날짜와 "사용 시"는 항상 보이게 한다.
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
                    Text(
                      t.usedCard != null &&
                              t.betterCard != null &&
                              t.usedCard!.id == t.betterCard!.id
                          ? ' 같은 카드 재배분'
                          : ' 사용 시',
                      style: purple,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GapAmount extends StatelessWidget {
  const _GapAmount({
    required this.label,
    required this.amount,
    this.compact = false,
  });

  final String label;
  final int? amount;

  /// 세 칸(기존 방식·실제·최적)일 때. 라벨이 한 줄에 들어가도록 여백과 글자를 줄인다.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 10, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 세 칸(기존 방식·실제·최적)이어도 라벨은 한 줄로, 좁으면 글자를 줄인다.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              maxLines: 1,
              style: AppTextStyles.caption.copyWith(
                fontSize: compact ? 10 : 12,
                height: 1.45,
                color: SummaryCard.labelColor,
              ),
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

  /// 카드를 옮기지 않았으면 같은 카드 안의 한도 배분, 옮긴 카드를 알면 "KB → 신한",
  /// 옮긴 카드가 보유카드 목록에 없으면(해지 등) 카드 이름 없이 배분 변경으로 보여준다.
  static String _label(CategoryCardChange c) {
    if (!c.moved) return '같은 카드 · 한도 배분 조정';
    final (from, to) = (c.fromCard, c.toCard);
    if (from == null || to == null) return '카드 배분 변경';
    final others = c.otherTransitionCount > 0
        ? ' 외 ${c.otherTransitionCount}개 조합'
        : '';
    return '${from.company.shortName} → ${to.company.shortName}$others';
  }

  @override
  Widget build(BuildContext context) {
    final c = change;
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          // 업종(4)과 카드 전환 칩(6)의 너비를 나눠, 칩이 길어도 업종 이름이 줄바꿈되지 않게 한다.
          Expanded(
            flex: 4,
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
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '동일한 소비금액 기준',
                    maxLines: 1,
                    style: AppTextStyles.caption.copyWith(
                      fontSize: 10,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 6,
            child: Align(
              alignment: Alignment.centerRight,
              child: _Chip(label: _label(c)),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 64,
            child: Text(
              '+${formatWon(c.gain)}',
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

/// 계산 범위 안내 (예: "거래 42건 중 39건의 혜택을 계산했어요.").
class _Notice extends StatelessWidget {
  const _Notice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.primarySubtle,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 16, color: AppColors.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: AppTextStyles.caption.copyWith(
                fontSize: 11,
                height: 1.45,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
