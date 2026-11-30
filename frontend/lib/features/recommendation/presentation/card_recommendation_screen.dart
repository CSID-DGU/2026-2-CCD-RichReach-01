import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_route.dart';
import '../../../core/formatters/money_formatter.dart';
import '../../../core/network/api_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/tab_page_title.dart';
import '../../home/application/home_providers.dart';
import '../../home/data/demo_payment_repository.dart';
import '../../onboarding/domain/owned_card.dart';
import '../../onboarding/domain/transaction.dart';
import '../application/recommendation_providers.dart';
import '../data/recommendation_question.dart';
import '../data/recommendation_repository.dart';
import '../domain/recommendation.dart';
import 'chat_widgets.dart';
import 'recommendation_views.dart';

/// 시연용 결제: 한 번 더 묻고, 결제하면 거래내역에 더한 뒤 "거래내역 보기"를 띄운다.
Future<void> _payForDemo(
  BuildContext context, {
  required OwnedCard card,
  required SpendingCategory category,
  required int amount,
  required int expectedBenefit,
  required String merchantName,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppColors.background,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('시연 결제', style: AppTextStyles.bodyStrong),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PaymentRow('가맹점', merchantName),
          _PaymentRow('금액', formatWon(amount)),
          _PaymentRow('카드', card.name),
          const SizedBox(height: 12),
          Text(
            '실제로 결제되지 않고, 거래내역에 시연용 거래로 추가돼요.',
            style: AppTextStyles.caption.copyWith(height: 1.45),
          ),
        ],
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
          child: const Text('결제하기'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;

  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  final router = GoRouter.of(context);
  try {
    await payForDemo(
      container,
      DemoPayment(
        card: card,
        merchantName: merchantName,
        category: category,
        amount: amount,
        expectedBenefit: expectedBenefit,
        approvedAt: container.read(recommendationClockProvider)(),
      ),
    );
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$merchantName ${formatWon(amount)}을 거래내역에 추가했어요.'),
          action: SnackBarAction(
            label: '거래내역 보기',
            onPressed: () => router.go(AppRoute.transactionHistory.path),
          ),
        ),
      );
  } catch (_) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('결제를 추가하지 못했어요. 잠시 후 다시 시도해 주세요.')),
      );
  }
}

/// 시연 결제 확인 창의 한 줄 (예: "금액 5,800원").
class _PaymentRow extends StatelessWidget {
  const _PaymentRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 52, child: Text(label, style: AppTextStyles.caption)),
        Expanded(child: Text(value, style: AppTextStyles.body)),
      ],
    ),
  );
}

/// RECOMMEND-01·01A·02·03 카드 추천. 대화가 없으면 시작 화면, 있으면 대화를 보여준다.
class CardRecommendationScreen extends ConsumerWidget {
  const CardRecommendationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messages = ref.watch(recommendationChatProvider);
    final chat = ref.read(recommendationChatProvider.notifier);
    final waiting = messages.lastOrNull is PendingMessage;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TabPageTitle(
              '카드 추천',
              trailing: messages.isEmpty
                  ? _HeaderAction(
                      label: '대화 기록',
                      onPressed: () => context.pushNamed(
                        AppRoute.recommendationHistory.name,
                      ),
                    )
                  : _HeaderAction(
                      label: '새 대화',
                      onPressed: waiting ? null : chat.startNew,
                    ),
            ),
            Expanded(
              child: messages.isEmpty
                  ? _StartView(onAsk: chat.send)
                  : _ChatView(
                      messages: messages,
                      onAsk: waiting ? null : chat.send,
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppDimens.screenPadding,
                8,
                AppDimens.screenPadding,
                18,
              ),
              child: ChatInputBar(onSend: chat.send, enabled: !waiting),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.textSecondary,
        textStyle: AppTextStyles.label,
      ),
      child: Text(label),
    );
  }
}

/// RECOMMEND-01 시작 화면: 안내, 빠른 질문, 예시 질문.
class _StartView extends StatelessWidget {
  const _StartView({required this.onAsk});

  final ValueChanged<String> onAsk;

  /// 빠른 질문 (디자인 순서). 질문에 쓰기 자연스러운 말이라 업종 이름과 다를 수 있다.
  static const _quickQuestions = ['외식', '카페', '쇼핑', '교통', '편의점'];

  static const _exampleDescriptions = [
    '금액 포함 → 최적 카드 1장',
    '금액 미입력 → 금액 구간별 추천',
    '실적·한도까지 반영',
  ];

  @override
  Widget build(BuildContext context) {
    final sectionTitle = AppTextStyles.bodyStrong.copyWith(
      fontSize: 13,
      height: 1.35,
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppDimens.screenPadding,
        20,
        AppDimens.screenPadding,
        16,
      ),
      children: [
        Text(
          '결제 전, 어떤 카드를\n사용할지 물어보세요',
          style: AppTextStyles.title.copyWith(
            fontWeight: FontWeight.w600,
            height: 1.22,
          ),
        ),
        const SizedBox(height: 14),
        const Padding(
          padding: EdgeInsets.only(left: 6),
          child: ChatBubble.assistant(
            '가맹점이나 업종을 알려주시면\n현재 실적과 혜택 한도를 반영해 추천해 드릴게요.',
          ),
        ),
        const SizedBox(height: 16),
        Text('빠른 질문', style: sectionTitle),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final word in _quickQuestions)
              QuickQuestionChip(
                label: word,
                onPressed: () => onAsk('$word 결제할 때 카드 뭐 써?'),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Text('이렇게 물어볼 수 있어요', style: sectionTitle),
        const SizedBox(height: 12),
        for (final (i, question)
            in FakeRecommendationRepository.exampleQuestions.indexed) ...[
          ExampleQuestionCard(
            question: question,
            description: _exampleDescriptions[i],
            onPressed: () => onAsk(question),
          ),
          const SizedBox(height: 14),
        ],
      ],
    );
  }
}

/// 질문과 답변 목록. 새 말이 오면 맨 아래로 내린다.
class _ChatView extends StatefulWidget {
  const _ChatView({required this.messages, required this.onAsk});

  final List<ChatMessage> messages;

  /// 브랜드 버튼으로 다시 물어볼 때. 답변을 기다리는 중이면 null.
  final ValueChanged<String>? onAsk;

  @override
  State<_ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<_ChatView> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(_ChatView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.messages.length != widget.messages.length ||
        !identical(oldWidget.messages.lastOrNull, widget.messages.lastOrNull)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(
            _scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(
        AppDimens.screenPadding,
        30,
        AppDimens.screenPadding,
        16,
      ),
      children: [
        for (final (i, message) in widget.messages.indexed) ...[
          ..._itemsFor(message, _questionBefore(i)),
          const SizedBox(height: 18),
        ],
      ],
    );
  }

  /// [index] 번째 말 바로 앞의 질문 (시연 결제의 가맹점 이름을 찾을 때 쓴다).
  String? _questionBefore(int index) {
    for (var i = index - 1; i >= 0; i--) {
      if (widget.messages[i] case UserMessage(:final text)) return text;
    }
    return null;
  }

  List<Widget> _itemsFor(ChatMessage message, String? question) =>
      switch (message) {
        UserMessage(:final text) => [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChatBubble.user(text),
          ),
        ],
        PendingMessage() => [
          const Padding(
            padding: EdgeInsets.only(left: 6),
            child: ChatBubble.assistant('가장 유리한 카드를 찾고 있어요.'),
          ),
        ],
        AssistantMessage(:final recommendation) => [
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: ChatBubble.assistant(recommendation.message),
          ),
          switch (recommendation) {
            CardRecommendation() => Padding(
              padding: const EdgeInsets.only(top: 10),
              child: CardRecommendationView(
                recommendation: recommendation,
                onOpenCard: (card) => context.pushNamed(
                  AppRoute.recommendationCardDetail.name,
                  pathParameters: {'cardId': card.id},
                ),
                onPay: switch (recommendation.amount) {
                  final amount? when ApiConfig.demoPaymentEnabled =>
                    (card, benefit) => _payForDemo(
                      context,
                      card: card,
                      category: recommendation.category,
                      amount: amount,
                      expectedBenefit: benefit,
                      merchantName:
                          RecommendationQuestion.merchantOf(question ?? '') ??
                          recommendation.category.label,
                    ),
                  _ => null,
                },
              ),
            ),
            FollowUpQuestion(:final options) => Padding(
              padding: const EdgeInsets.only(top: 12, left: 14),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in options)
                    QuickQuestionChip(
                      label: option.label,
                      semanticLabel: '${option.label} 고르기',
                      onPressed: switch (widget.onAsk) {
                        final ask? => () => ask(option.question),
                        null => null,
                      },
                    ),
                ],
              ),
            ),
            AmountRangeRecommendation() => Padding(
              padding: const EdgeInsets.only(top: 28),
              child: AmountRangeView(recommendation: recommendation),
            ),
            TextReply() => const SizedBox.shrink(),
          },
        ],
      };
}
