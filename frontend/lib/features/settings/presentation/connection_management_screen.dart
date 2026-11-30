import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_route.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/primary_button.dart';
import '../../auth/application/auth_providers.dart';
import '../../home/application/home_providers.dart';
import '../../onboarding/application/card_connection_providers.dart';
import '../../onboarding/application/onboarding_data_providers.dart';
import '../../onboarding/domain/owned_card.dart';
import '../../onboarding/presentation/load_failure_view.dart';
import '../../onboarding/presentation/onboarding_images.dart';
import '../../plan/application/monthly_plan_providers.dart';
import '../../plan/presentation/card_settings_screen.dart';
import '../application/settings_providers.dart';
import '../data/connection_management_repository.dart';
import 'settings_screen.dart';
import 'settings_widgets.dart';

/// 설정에서 카드사를 추가한 뒤(연결 완료·일부 실패 화면) 카드 연결 관리로 돌아간다.
/// 카드·거래가 늘었으니 목록과 플랜·거래·요약을 다시 불러온다. (이번 달 플랜은 서버가 새 거래로 다시 계산한다)
void returnToConnectionManagement(BuildContext context, WidgetRef ref) {
  ref.read(addingCompanyProvider.notifier).finish();
  ref
    ..invalidate(connectionListProvider)
    ..invalidate(accountSummaryProvider)
    ..invalidate(ownedCardsProvider)
    ..invalidate(monthlyPlanProvider)
    ..invalidate(cardPlanDetailProvider)
    ..invalidate(currentMonthSpendingProvider);
  context.go(AppRoute.connectionManagement.path);
}

/// 설정에서 카드사를 추가해 연결이 끝나면, 새 카드까지 다시 불러와 분석할 카드 확인(ONB-04)을 연다.
/// 새 카드는 서버가 분석 대상으로 선택한 채 저장하므로, 여기서 넣을지 고른다.
void openCardSelectAfterAdding(BuildContext context, WidgetRef ref) {
  ref.invalidate(ownedCardsProvider);
  context.push(AppRoute.cardSelect.path);
}

/// SETTINGS-02 카드 연결 관리. 연결한 카드사별 상태와 보유카드, 카드사 연결 해제.
class ConnectionManagementScreen extends ConsumerStatefulWidget {
  const ConnectionManagementScreen({super.key});

  @override
  ConsumerState<ConnectionManagementScreen> createState() =>
      _ConnectionManagementScreenState();
}

class _ConnectionManagementScreenState
    extends ConsumerState<ConnectionManagementScreen> {
  /// 연결 해제 중인 카드사 연결 ID
  String? _disconnecting;

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// 되돌릴 수 없다는 확인창 뒤 연결을 끊는다. 남은 카드사가 없으면 시작 화면 규칙(Q8)으로 이동한다.
  Future<void> _disconnect(ConnectedCompany connection) async {
    final name = connection.company.name;
    if (_disconnecting != null ||
        !await confirmCardDisconnect(
          context,
          name,
          cardNames: [for (final card in connection.cards) card.name],
        ) ||
        !mounted) {
      return;
    }
    setState(() => _disconnecting = connection.connectionId);
    try {
      await ref
          .read(cardSettingsRepositoryProvider)
          .disconnect(connection.connectionId);
    } catch (error) {
      if (!mounted) return;
      setState(() => _disconnecting = null);
      _showMessage(
        error is ApiException
            ? error.userMessage
            : '연결을 해제하지 못했어요. 잠시 후 다시 시도해 주세요.',
      );
      return;
    }
    if (!mounted) return;
    // 카드·거래·플랜이 바뀌었으니 다시 불러온다.
    ref
      ..invalidate(monthlyPlanProvider)
      ..invalidate(cardPlanDetailProvider)
      ..invalidate(currentMonthSpendingProvider)
      ..invalidate(accountSummaryProvider);
    final connections = await ref.refresh(connectionListProvider.future);
    if (!mounted) return;
    setState(() => _disconnecting = null);
    _showMessage('$name 연결을 해제했어요.');
    if (connections.isEmpty) {
      // 연결한 카드사가 하나도 없으면 처음 연결부터 (ONB-01).
      final router = GoRouter.of(context);
      AppRoute route;
      try {
        route = await ref.read(startRouteResolverProvider).resolve();
      } catch (_) {
        route = AppRoute.serviceIntro;
      }
      router.go(route.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final connections = ref.watch(connectionListProvider);
    final now = ref.watch(settingsClockProvider)();
    return SettingsScaffold(
      title: '카드 연결 관리',
      body: connections.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => LoadFailureView(
          message: '연결한 카드사를 불러오지 못했어요.',
          onRetry: () => ref.invalidate(connectionListProvider),
        ),
        data: (connections) => ListView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          children: [
            _SummaryBox(connections: connections, now: now),
            for (final connection in connections) ...[
              const SizedBox(height: 12),
              _CompanyCard(
                connection: connection,
                disconnecting: _disconnecting == connection.connectionId,
                onDisconnect: () => _disconnect(connection),
                onOpenCard: (card) => context.push(
                  AppRoute.settingsCardSettings.path.replaceFirst(
                    ':cardId',
                    card.id,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            // 연결 단계(ONB-02A~03B)만 다시 쓰고, 끝나면 이 화면으로 돌아온다 ([addingCompanyProvider]).
            PrimaryButton(
              label: '+ 카드사 연결 추가',
              onPressed: () {
                ref.read(addingCompanyProvider.notifier).start();
                ref.read(cardConnectionResultsProvider.notifier).clear();
                context.push(AppRoute.cardCompanySelect.path);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// 보라 요약: "연결된 카드사 3곳 / 보유카드 5장", 마지막 동기화.
class _SummaryBox extends StatelessWidget {
  const _SummaryBox({required this.connections, required this.now});

  final List<ConnectedCompany> connections;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final cardCount = connections.fold(0, (sum, c) => sum + c.cards.length);
    final synced = [for (final c in connections) ?c.lastSyncedAt]..sort();
    final syncText = switch (synced.lastOrNull) {
      final at? => '마지막 동기화 ${SettingsScreen.syncTimeOf(at, now)}',
      null => '아직 동기화하지 않았어요',
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, Color(0xFF42276D)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '연결된 카드사 ${connections.length}곳\n보유카드 $cardCount장',
            style: AppTextStyles.body.copyWith(
              fontSize: 14,
              height: 1.45,
              fontWeight: FontWeight.w600,
              color: AppColors.onPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            syncText,
            style: AppTextStyles.caption.copyWith(
              fontSize: 11,
              height: 1.45,
              color: AppColors.primarySurface,
            ),
          ),
        ],
      ),
    );
  }
}

/// 카드사 하나: 로고·이름·연결 상태, 연결 해제, 보유카드 펼치기.
class _CompanyCard extends StatefulWidget {
  const _CompanyCard({
    required this.connection,
    required this.disconnecting,
    required this.onDisconnect,
    required this.onOpenCard,
  });

  final ConnectedCompany connection;
  final bool disconnecting;
  final VoidCallback onDisconnect;
  final ValueChanged<OwnedCard> onOpenCard;

  @override
  State<_CompanyCard> createState() => _CompanyCardState();
}

class _CompanyCardState extends State<_CompanyCard> {
  bool _expanded = false;

  /// "Deep Dream 외 1장", 한 장이면 "NU 카드 1장"
  static String cardsSummary(List<OwnedCard> cards) => switch (cards) {
    [] => '불러온 카드 없음',
    [final card] => '${card.name} 1장',
    [final first, ...final rest] => '${first.name} 외 ${rest.length}장',
  };

  @override
  Widget build(BuildContext context) {
    final connection = widget.connection;
    final secondary = AppTextStyles.caption.copyWith(
      height: 1.45,
      color: AppColors.textSecondary,
    );
    return SettingsCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CardCompanyLogo(company: connection.company, size: 28),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  connection.company.name,
                  style: AppTextStyles.body.copyWith(
                    fontSize: 14,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              _StatusChip(status: connection.status),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: widget.disconnecting ? null : widget.onDisconnect,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.fromLTRB(8, 4, 12, 4),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: AppColors.textSecondary,
              ),
              child: Text(
                widget.disconnecting ? '해제 중' : '카드사 연결 해제',
                style: secondary.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          InkWell(
            onTap: connection.cards.isEmpty
                ? null
                : () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 4, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      cardsSummary(connection.cards),
                      overflow: TextOverflow.ellipsis,
                      style: secondary.copyWith(fontSize: 11),
                    ),
                  ),
                  if (connection.cards.isNotEmpty)
                    Icon(
                      _expanded
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                      size: 18,
                      color: AppColors.textSecondary,
                      semanticLabel: _expanded ? '카드 목록 접기' : '카드 목록 펼치기',
                    ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            const SizedBox(height: 6),
            const SettingsDivider(),
            for (final card in connection.cards)
              _CardRow(card: card, onTap: widget.onOpenCard),
          ],
        ],
      ),
    );
  }
}

/// 펼친 카드 한 줄: 작은 카드 그림과 이름. 분석할 수 있는 카드는 카드 정보(SETTINGS-03)를 연다.
class _CardRow extends StatelessWidget {
  const _CardRow({required this.card, required this.onTap});

  final OwnedCard card;
  final ValueChanged<OwnedCard> onTap;

  @override
  Widget build(BuildContext context) {
    // 카드 상품에 매칭되지 않아 분석할 수 없는 카드만 카드 정보를 열 수 없다.
    // (플랜 목표가 없거나 분석에서 뺀 카드도 카드 정보에서 "플랜 분석에 포함"을 켤 수 있다)
    final openable = card.analysisStatus != AnalysisStatus.unavailable;
    return InkWell(
      onTap: openable ? () => onTap(card) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          children: [
            CardImage(card: card, width: 38, height: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                card.name,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.body.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            if (openable)
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: AppColors.textSecondary,
              )
            else
              Text(
                '분석 불가',
                style: AppTextStyles.caption.copyWith(
                  fontSize: 10,
                  color: AppColors.textTertiary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final ConnectionStatus status;

  @override
  Widget build(BuildContext context) {
    final failed = status == ConnectionStatus.failed;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: failed ? AppColors.errorBackground : AppColors.primary,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.label,
        style: AppTextStyles.caption.copyWith(
          fontSize: 11,
          height: 1.45,
          fontWeight: FontWeight.w500,
          color: failed ? AppColors.error : AppColors.onPrimary,
        ),
      ),
    );
  }
}
