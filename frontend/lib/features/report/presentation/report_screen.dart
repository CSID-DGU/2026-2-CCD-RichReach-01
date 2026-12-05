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
  gap('과거 비교');

  const ReportTab(this.label);

  final String label;
}

/// REPORT-01 월간 요약 · 02 놓친 혜택 · 03 과거 비교. 위의 칩으로 화면을, 오른쪽 위 칩으로 달을 바꾼다.
/// 서버는 지금 월간 요약만 주어, 놓친 혜택·과거 비교는 값이 없으면 준비 중으로 보여준다 (docs/api/report.md).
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

/// "11월 리포트"와 달 칩.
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
              '${month.month}월 리포트',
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

/// 볼 수 있는 리포트 달이 없을 때. 카드사 동기화 상태로 이유를 알려준다.
/// - 첫 동기화 중: 로딩, 끝나면 달 목록을 다시 받는다.
/// - 동기화 실패: "다시 불러오기"
/// - 동기화를 마쳤는데 거래가 없음: 빈 상태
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

class _ReportBody extends ConsumerWidget {
  const _ReportBody({required this.month, required this.tab});

  final DateTime month;
  final ReportTab tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(monthlyReportProvider(month));
    return report.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => LoadFailureView(
        message: '리포트를 불러오지 못했어요.',
        onRetry: () => ref.invalidate(monthlyReportProvider(month)),
      ),
      data: (report) => report == null
          ? const Center(
              child: Text(
                '이 달에는 리포트를 만들 거래가 없어요.',
                style: AppTextStyles.description,
              ),
            )
          : RefreshIndicator(
              // 거래를 동기화하거나 시연 결제를 한 뒤 당겨서 다시 계산한 리포트를 받는다.
              onRefresh: () async {
                ref.invalidate(reportMonthsProvider);
                return ref.refresh(monthlyReportProvider(month).future);
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  AppDimens.screenPadding,
                  0,
                  AppDimens.screenPadding,
                  24,
                ),
                children: switch (tab) {
                  ReportTab.summary => _summary(context, ref, report),
                  ReportTab.missed => switch (report.missed) {
                    final missed? => _missed(report, missed),
                    null => const [_Pending('놓친 혜택 분석은 준비 중이에요.')],
                  },
                  ReportTab.gap => switch (report.gap) {
                    final gap? => _gap(report.month, gap),
                    null => const [
                      _Pending('같은 소비에서 받을 수 있는 추가 혜택을\n아직 계산하지 못했어요.'),
                    ],
                  },
                },
              ),
            ),
    );
  }

  /// 계산 범위 안내. 진행 중인 달, 계산하지 못한 거래, 수집 기간 부족을 알린다. 없으면 null.
  static String? _coverageNote(MonthlyReport report) {
    final m = report.month.month;
    final status = report.dataStatus;
    final notes = [
      if (report.inProgress) '$m월은 아직 진행 중이라 오늘까지의 거래로 계산했어요.',
      if (status.hasUncalculated)
        '거래 ${status.totalCount}건 중 ${status.calculatedCount}건의 혜택을 계산했어요.',
      if (status.collectionIncomplete && !report.inProgress)
        '$m월 거래를 모두 불러오지 못했어요. 수집된 거래 기준으로 계산했어요.',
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
                  Text(switch (s.receivedBenefit) {
                    final received? => formatWon(received),
                    null => '계산할 수 없어요',
                  }, style: _cardAmount),
                  if (s.expectedBenefit case final expected?) ...[
                    const SizedBox(height: 6),
                    _LightPill('예상 혜택  ${formatWon(expected)}'),
                  ],
                ],
              ),
            ),
            if (s.achievement case final ratio?)
              UsageDonut(
                ratio: ratio,
                topLabel: '예상 혜택',
                label: '달성',
                semanticsLabel: '예상 혜택 달성률',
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
              caption: _benefitCaption(s.bestCard?.benefit),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _Metric(
              label: '가장 잘 활용한 업종',
              value: s.bestCategory?.category.label ?? '-',
              caption: _benefitCaption(s.bestCategory?.benefit),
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
                amount: switch (c.benefit) {
                  final benefit? => formatWon(benefit),
                  null => '계산 불가',
                },
              ),
          ],
        ),
      ],
      if (s.nextMonthAdjustments.isNotEmpty) ...[
        const SizedBox(height: 12),
        _Box(
          title: '다음 달에 반영할 내용',
          body: s.nextMonthAdjustments
              .map(
                (a) =>
                    '${a.category.label} 예산 ${a.amount > 0 ? '+' : '-'}${formatWon(a.amount.abs())}',
              )
              .join(' · '),
        ),
      ],
      ..._nextPlanButton(context, ref, report.month),
    ];
  }

  /// 리포트 달 다음 달의 플랜이 없으면 "N월 플랜 만들기". 이번 달 플랜만 만들 수 있다.
  List<Widget> _nextPlanButton(
    BuildContext context,
    WidgetRef ref,
    DateTime reportMonth,
  ) {
    // 리포트 달의 다음 달. 플랜은 이번 달만 만들 수 있어, 다음 달이 이번 달이고 플랜이 아직 없을 때만 보인다.
    // (다음 달 플랜이 이미 있거나, 다음 달이 이미 지난 달이면 숨긴다)
    final next = DateTime(reportMonth.year, reportMonth.month + 1);
    if (!_sameMonth(next, ref.watch(currentMonthProvider))) return const [];
    final plan = ref.watch(monthlyPlanProvider(next));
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
            context.push(AppRoute.budget.path);
          },
        ),
      ),
    ];
  }

  static String? _benefitCaption(int? benefit) =>
      benefit == null ? null : '혜택 ${formatWon(benefit)}';

  // ---- REPORT-02 놓친 혜택 ----

  List<Widget> _missed(MonthlyReport report, MissedBenefits m) {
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
                      Text(formatWon(m.total), style: _cardAmount),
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
              '혜택 대상 ${m.eligibleCount}건 중 ${m.missedCount}건에서 더 유리한 카드가 있었어요.',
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

  List<Widget> _gap(DateTime month, BenefitGap g) {
    // 재배분 결과가 없으면 비교 카드의 금액·그래프·업종별 예시를 숨긴다 (월간 요약은 그대로).
    if (!g.calculated) {
      return const [_Pending('같은 소비에서 받을 수 있는 추가 혜택을\n아직 계산하지 못했어요.')];
    }
    final beforeSignup = !g.afterSignup;
    final optimal = g.solution == GapSolution.optimal;
    final most = optimal ? '최대 ' : '';
    final optimalLabel = optimal ? '최적 배분 시' : '재배분 시';
    // 가입 후에는 기존 사용 방식(B)까지 3칸, 가입 전이나 B를 계산할 수 없으면 2칸
    final threeColumns = g.afterSignup && g.habitBenefit != null;
    final columns = [
      if (threeColumns) ('기존 사용 방식', g.habitBenefit),
      ('실제 사용 카드 기준', g.actualBenefit),
      (optimalLabel, g.optimalBenefit),
    ];
    final changes = [
      for (final c in g.changes)
        if (c.gain > 0) c,
    ]..sort((a, b) => b.gain.compareTo(a.gain));
    // 차액 아래 문장: 0원이면 상태 문구, 가입 전 리포트는 신규 가입자 안내 문장
    final sentence = switch (g.gap) {
      0 when optimal => '계산 범위에서 더 받을 수 있는 혜택이 없었어요.',
      0 => '추가 혜택을 확인하지 못했어요.',
      final gap? when beforeSignup =>
        '${month.month}월에 같은 소비를 카드루트 추천 방식으로 결제했다면, '
            '혜택을 $most${formatWon(gap)} 더 받을 수 있었어요.',
      _ => null,
    };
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
                      // 가입 전 비교는 실제 사용이 기준이라 제안서 KPI명(Benefit Gap)을 쓰지 않는다.
                      Text(
                        beforeSignup ? '가입 전 혜택 비교' : 'Benefit Gap',
                        style: _cardLabel,
                      ),
                      // 비교 기준이 없으면 차액과 개선율을 숨긴다.
                      if (g.baseline != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          '${beforeSignup ? '실제 사용' : '기존 방식'} 대비 $most예상 추가 혜택',
                          style: _cardCaption,
                        ),
                        const SizedBox(height: 4),
                        Text(switch (g.gap) {
                          0 => '0원',
                          final gap? => '+${formatWon(gap)}',
                          null => '비교할 수 없어요',
                        }, style: _cardAmount),
                      ],
                      if (sentence != null) ...[
                        const SizedBox(height: 10),
                        Text(sentence, style: _cardCaption),
                      ],
                    ],
                  ),
                ),
                if (g.improvement case final ratio?) ...[
                  const SizedBox(width: 8),
                  UsageDonut(
                    ratio: ratio,
                    topLabel: '예상 개선율',
                    label: null,
                    semanticsLabel: '예상 개선율',
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: Color(0x4DFFFFFF)),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final (i, (label, amount)) in columns.indexed) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(
                    child: _GapAmount(label: label, amount: amount),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
      // 비교 기준을 계산할 수 없으면 업종별 비교 목록을 숨긴다.
      if (g.baseline != null && !g.invalid && changes.isNotEmpty) ...[
        const SizedBox(height: 12),
        _Section(
          title: '어떻게 달라지나요?',
          children: [for (final c in changes) _ChangeRow(change: c)],
        ),
      ],
      const SizedBox(height: 12),
      _Box(
        title: '시뮬레이션 기준',
        body: [
          // 가입 전에는 과거 카드 보유 이력이 없어 지금 연결된 카드로 계산한다.
          if (beforeSignup) '• 현재 연결된 카드 기준 시뮬레이션이에요',
          '• 거래 금액과 업종은 그대로 유지했어요',
          '• 당시 사용할 수 있었던 카드의 계산 가능한 실적·한도를 반영했어요',
          '• 원화로 비교하기 어려운 마일리지·라운지·바우처는 제외했어요',
        ].join('\n'),
      ),
    ];
  }
}

TextStyle get _cardLabel => AppTextStyles.bodyStrong.copyWith(
  fontSize: 13,
  height: 1.35,
  color: AppColors.onPrimary,
);

TextStyle get _cardCaption => AppTextStyles.caption.copyWith(
  fontSize: 11,
  height: 1.45,
  color: SummaryCard.labelColor,
);

TextStyle get _cardAmount => AppTextStyles.title.copyWith(
  fontSize: 22,
  fontWeight: FontWeight.w600,
  height: 1.35,
  color: AppColors.onPrimary,
);

/// 아직 서버가 계산하지 않는 화면의 안내.
class _Pending extends StatelessWidget {
  const _Pending(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 120),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: AppTextStyles.description,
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
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                amount,
                maxLines: 1,
                style: text.copyWith(fontWeight: FontWeight.w600),
              ),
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
    return SizedBox(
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
                        t.usedCard.name,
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
                        t.betterCard.name,
                        style: purple,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(' 사용했을 시', style: purple),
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
  const _GapAmount({required this.label, required this.amount});

  final String label;

  /// 계산할 수 없으면 null ("계산 불가")
  final int? amount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 3칸일 때 좁은 화면에서는 줄을 바꾸지 않고 글자를 줄인다.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              maxLines: 1,
              style: AppTextStyles.caption.copyWith(
                fontSize: 12,
                height: 1.45,
                color: SummaryCard.labelColor,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            switch (amount) {
              final won? => formatWon(won),
              null => '계산 불가',
            },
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

/// 카드 전환 칩 글자 (예: "KB → 신한", "KB → 신한 외 1개 조합", "같은 카드 · 한도 배분 조정").
String _changeLabel(CategoryCardChange c) => switch (c) {
  CategoryCardChange(
    kind: CardChangeKind.switchCard,
    :final fromCard?,
    :final toCard?,
  ) =>
    '${fromCard.company.shortName} → ${toCard.company.shortName}'
        '${c.otherCombinations > 0 ? ' 외 ${c.otherCombinations}개 조합' : ''}',
  CategoryCardChange(kind: CardChangeKind.sameCard) => '같은 카드 · 한도 배분 조정',
  _ => '카드 배분 변경',
};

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
          // 업종 글자와 카드 전환 칩의 너비를 4 : 6으로 나누고, 칩과 금액은 오른쪽에 붙인다.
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
                Text(
                  '같은 소비 금액 기준',
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 10,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 6,
            child: Align(
              alignment: Alignment.centerRight,
              child: _Chip(label: _changeLabel(c)),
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
