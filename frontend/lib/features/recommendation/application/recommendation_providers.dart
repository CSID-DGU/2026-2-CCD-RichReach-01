import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_config.dart';
import '../../../core/network/api_providers.dart';
import '../../onboarding/application/onboarding_data_providers.dart';
import '../../plan/application/monthly_plan_providers.dart';
import '../data/api_recommendation_repository.dart';
import '../data/chat_history_store.dart';
import '../data/recommendation_repository.dart';
import '../domain/recommendation.dart';
import 'plan_pick.dart';

/// 카드 추천 저장소. `USE_FAKE_API=false`면 백엔드 API를 쓴다.
final recommendationRepositoryProvider = Provider<RecommendationRepository>(
  (ref) => ApiConfig.useFakeApi
      ? FakeRecommendationRepository()
      : ApiRecommendationRepository(
          ref.watch(apiClientProvider),
          ref.watch(cardRepositoryProvider),
        ),
);

/// 지금 시각. 테스트에서 날짜를 고정할 때 바꿔 끼운다.
final recommendationClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// 지금 보고 있는 대화. 비어 있으면 시작 화면(RECOMMEND-01)을 보여준다.
final recommendationChatProvider =
    NotifierProvider<RecommendationChat, List<ChatMessage>>(
      RecommendationChat.new,
    );

class RecommendationChat extends Notifier<List<ChatMessage>> {
  @override
  List<ChatMessage> build() => const [];

  /// 답변을 기다리는 중이면 true (그동안은 새 질문을 보내지 않는다)
  bool get isWaiting => state.lastOrNull is PendingMessage;

  /// [question]을 보내고 답변을 받는다.
  Future<void> send(String question) async {
    final text = question.trim();
    if (text.isEmpty || isWaiting) return;

    final previous = [
      for (final message in state)
        if (message is! PendingMessage) message,
    ];
    state = [...state, UserMessage(text), const PendingMessage()];
    Recommendation answer;
    try {
      answer = await ref
          .read(recommendationRepositoryProvider)
          .recommend(text, previous: previous);
    } catch (_) {
      answer = const TextReply(message: '추천을 불러오지 못했어요. 잠시 후 다시 물어봐 주세요.');
    }
    // 실제 API는 서버가 플랜 중심 카드(planRecommendation)를 준다. 가짜 데이터만 앱이 고른다.
    if (answer is CardRecommendation &&
        ref.read(recommendationRepositoryProvider)
            is FakeRecommendationRepository) {
      answer = await _withPlanPick(answer);
    }
    if (!ref.mounted) return;
    state = [
      for (final message in state)
        if (message is! PendingMessage) message,
      AssistantMessage(answer),
    ];
  }

  /// (가짜 데이터) 이번 달 월간 플랜의 그 업종 상세로 플랜 중심 카드를 붙인다. 플랜을 불러오지 못하면 그대로 둔다.
  Future<CardRecommendation> _withPlanPick(CardRecommendation answer) async {
    try {
      final plan = await ref
          .read(monthlyPlanRepositoryProvider)
          .fetchCategoryPlan(ref.read(currentMonthProvider), answer.category);
      return withPlanPick(answer, plan);
    } catch (_) {
      return answer;
    }
  }

  /// 지금 대화를 기록에 남기고 새 대화를 시작한다.
  void startNew() {
    final messages = state.where((m) => m is! PendingMessage).toList();
    final question = messages.whereType<UserMessage>().firstOrNull;
    if (question != null) {
      final answer = messages.whereType<AssistantMessage>().lastOrNull;
      ref
          .read(chatHistoryProvider.notifier)
          .add(
            ChatHistoryEntry(
              question: question.text,
              summary: answer?.recommendation.summary ?? '답변을 기다리던 대화예요',
              date: ref.read(recommendationClockProvider)(),
              messages: messages,
            ),
          );
    }
    state = const [];
  }

  /// 지난 대화를 다시 연다. 지금 대화는 기록에 남긴다.
  void open(ChatHistoryEntry entry) {
    if (isWaiting) return;
    startNew();
    ref.read(chatHistoryProvider.notifier).remove(entry);
    state = entry.messages;
  }
}

/// 대화 기록을 두는 곳. `USE_FAKE_API=true`면 메모리에만 둔다.
final chatHistoryStoreProvider = Provider<ChatHistoryStore>(
  (ref) => ApiConfig.useFakeApi
      ? MemoryChatHistoryStore()
      : LocalChatHistoryStore(ref.watch(tokenStorageProvider)),
);

/// 지난 대화 목록 (RECOMMEND-00). 최근 대화부터. 기기에 저장한다.
final chatHistoryProvider =
    AsyncNotifierProvider<ChatHistory, List<ChatHistoryEntry>>(ChatHistory.new);

class ChatHistory extends AsyncNotifier<List<ChatHistoryEntry>> {
  /// 기기에 저장해 둔 기록. 한 번도 저장하지 않았으면 저장소의 기록(가짜 데이터의 예시 대화)을 쓴다.
  @override
  Future<List<ChatHistoryEntry>> build() async =>
      await ref.watch(chatHistoryStoreProvider).load() ??
      await ref.watch(recommendationRepositoryProvider).fetchHistory();

  /// 대화를 맨 위에 더한다. 목록을 아직 불러오는 중이면 다 불러온 뒤에 더한다.
  Future<void> add(ChatHistoryEntry entry) async {
    await _set([entry, ...await _loaded()]);
  }

  /// 대화 하나를 지운다 (밀어서 삭제, 다시 열기).
  Future<void> remove(ChatHistoryEntry entry) async {
    await _set([
      for (final item in await _loaded())
        if (!identical(item, entry)) item,
    ]);
  }

  /// 대화 기록을 모두 지운다.
  Future<void> clear() async {
    await _loaded();
    await _set(const []);
  }

  /// 화면에 바로 반영하고 기기에 저장한다. 저장하지 못해도 화면의 기록은 그대로 둔다.
  Future<void> _set(List<ChatHistoryEntry> entries) async {
    final kept = entries.take(ChatHistoryStore.maxEntries).toList();
    state = AsyncData(kept);
    try {
      await ref.read(chatHistoryStoreProvider).save(kept);
    } catch (_) {
      // 다음 변경 때 다시 저장한다.
    }
  }

  /// 다 불러온 뒤의 최신 목록. 기다리는 동안 다른 변경이 있었으면 그것을 반영한다.
  Future<List<ChatHistoryEntry>> _loaded() async {
    final loaded = await future;
    return state.value ?? loaded;
  }
}
