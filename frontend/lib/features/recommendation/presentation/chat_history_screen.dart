import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../onboarding/presentation/load_failure_view.dart';
import '../../plan/presentation/plan_detail_widgets.dart';
import '../application/recommendation_providers.dart';
import '../domain/recommendation.dart';

/// RECOMMEND-00 대화 기록. 대화를 누르면 카드 추천 화면에서 다시 이어 본다.
/// 왼쪽으로 밀어 하나씩, "전체 삭제"로 모두 지운다. 기록은 기기에 저장한다.
class ChatHistoryScreen extends ConsumerWidget {
  const ChatHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(chatHistoryProvider);
    final now = ref.watch(recommendationClockProvider)();

    return PlanDetailScaffold(
      title: '대화 기록',
      body: history.when(
        data: (entries) => entries.isEmpty
            ? const Center(
                child: Text('아직 대화 기록이 없어요.', style: AppTextStyles.description),
              )
            : ListView.separated(
                padding: detailPadding.copyWith(top: 12),
                itemCount: entries.length + 1,
                separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 4 : 12),
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return _ListHeader(
                      count: entries.length,
                      onClear: () => _confirmClear(context, ref),
                    );
                  }
                  final entry = entries[i - 1];
                  return _SwipeToDelete(
                    key: ObjectKey(entry),
                    onDelete: () =>
                        ref.read(chatHistoryProvider.notifier).remove(entry),
                    child: _HistoryCard(
                      entry: entry,
                      dateLabel: _dateLabel(entry.date, now),
                      onTap: () {
                        ref
                            .read(recommendationChatProvider.notifier)
                            .open(entry);
                        context.pop();
                      },
                    ),
                  );
                },
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => LoadFailureView(
          message: '대화 기록을 불러오지 못했어요.',
          onRetry: () => ref.invalidate(chatHistoryProvider),
        ),
      ),
    );
  }

  /// 지울지 한 번 더 묻고, 지우기로 하면 대화 기록을 모두 지운다.
  static Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('대화 기록을 모두 지울까요?', style: AppTextStyles.bodyStrong),
        content: Text(
          '지운 대화는 다시 볼 수 없어요.',
          style: AppTextStyles.caption.copyWith(height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(
              '취소',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              '전체 삭제',
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(chatHistoryProvider.notifier).clear();
  }

  /// 오늘이면 "오늘", 아니면 "10월 18일".
  static String _dateLabel(DateTime date, DateTime now) {
    final sameDay =
        date.year == now.year && date.month == now.month && date.day == now.day;
    return sameDay ? '오늘' : '${date.month}월 ${date.day}일';
  }
}

/// 목록 위: 대화 수와 전체 삭제.
class _ListHeader extends StatelessWidget {
  const _ListHeader({required this.count, required this.onClear});

  final int count;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            '대화 $count개 · 왼쪽으로 밀어서 삭제',
            style: AppTextStyles.caption.copyWith(fontSize: 11),
          ),
        ),
        TextButton(
          onPressed: onClear,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.textSecondary,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            minimumSize: const Size(48, 40),
          ),
          child: Text(
            '전체 삭제',
            style: AppTextStyles.caption.copyWith(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// 왼쪽으로 밀면 빨간 "삭제" 배경이 보이고, 끝까지 밀면 [onDelete]를 부른다.
class _SwipeToDelete extends StatelessWidget {
  const _SwipeToDelete({
    super.key,
    required this.onDelete,
    required this.child,
  });

  final VoidCallback onDelete;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: key!,
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        decoration: BoxDecoration(
          color: AppColors.error,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.delete_outline, color: AppColors.onPrimary, size: 20),
            SizedBox(width: 6),
            Text(
              '삭제',
              style: TextStyle(
                color: AppColors.onPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      child: child,
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.entry,
    required this.dateLabel,
    required this.onTap,
  });

  final ChatHistoryEntry entry;
  final String dateLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Material(
      color: AppColors.background,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: const Color(0xFFE6E8EF)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      entry.question,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyStrong,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    dateLabel,
                    style: AppTextStyles.caption.copyWith(fontSize: 11),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(entry.summary, style: AppTextStyles.caption),
            ],
          ),
        ),
      ),
    );
  }
}
