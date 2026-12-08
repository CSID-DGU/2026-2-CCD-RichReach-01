import 'dart:convert';

import '../../../core/network/token_storage.dart';
import '../../onboarding/domain/card_company.dart';
import '../../onboarding/domain/owned_card.dart';
import '../../onboarding/domain/transaction.dart';
import '../domain/recommendation.dart';

/// 카드 추천 대화 기록(RECOMMEND-00) 저장소. 서버에 대화 기록 API가 없어 기기에 둔다.
abstract interface class ChatHistoryStore {
  /// 저장해 둔 기록. 한 번도 저장하지 않았으면 null.
  Future<List<ChatHistoryEntry>?> load();

  /// 기록을 통째로 바꿔 저장한다. 최근 [maxEntries]개까지만 남긴다.
  Future<void> save(List<ChatHistoryEntry> entries);

  /// 기기에 남기는 최대 대화 수
  static const maxEntries = 30;
}

/// 계정 값([TokenStorage.writeValue])으로 기기에 둔다. 로그아웃·탈퇴하면 함께 지워진다.
class LocalChatHistoryStore implements ChatHistoryStore {
  const LocalChatHistoryStore(this._storage);

  final TokenStorage _storage;

  static const key = 'recommend.history';

  @override
  Future<List<ChatHistoryEntry>?> load() async {
    final raw = await _storage.readValue(key);
    return raw == null ? null : ChatHistoryCodec.decode(raw);
  }

  @override
  Future<void> save(List<ChatHistoryEntry> entries) =>
      _storage.writeValue(key, ChatHistoryCodec.encode(entries));
}

/// 메모리에만 둔다 (가짜 데이터 모드·테스트).
class MemoryChatHistoryStore implements ChatHistoryStore {
  MemoryChatHistoryStore([this._entries]);

  List<ChatHistoryEntry>? _entries;

  @override
  Future<List<ChatHistoryEntry>?> load() async => _entries;

  @override
  Future<void> save(List<ChatHistoryEntry> entries) async =>
      _entries = entries.take(ChatHistoryStore.maxEntries).toList();
}

/// 대화 기록 ↔ JSON 문자열. 읽지 못하는 대화는 건너뛴다 (앱 버전이 바뀌어 형식이 달라졌을 때 등).
abstract final class ChatHistoryCodec {
  static String encode(List<ChatHistoryEntry> entries) => jsonEncode([
    for (final entry in entries.take(ChatHistoryStore.maxEntries))
      _entry(entry),
  ]);

  static List<ChatHistoryEntry> decode(String raw) {
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [for (final item in list) ?_tryParseEntry(item)];
    } on FormatException {
      return const [];
    }
  }

  static ChatHistoryEntry? _tryParseEntry(Object? json) {
    try {
      return _parseEntry(json as Map<String, Object?>);
    } catch (_) {
      return null;
    }
  }

  // ---- 쓰기 ----

  static Map<String, Object?> _entry(ChatHistoryEntry e) => {
    'question': e.question,
    'summary': e.summary,
    'date': e.date.toIso8601String(),
    'messages': [for (final message in e.messages) ?_message(message)],
  };

  static Map<String, Object?>? _message(ChatMessage m) => switch (m) {
    UserMessage(:final text) => {'type': 'user', 'text': text},
    AssistantMessage(:final recommendation) => {
      'type': 'assistant',
      'recommendation': _recommendation(recommendation),
    },
    PendingMessage() => null,
  };

  static Map<String, Object?> _recommendation(Recommendation r) => switch (r) {
    CardRecommendation() => {
      'type': 'card',
      'message': r.message,
      'category': r.category.code,
      'card': _card(r.card),
      'expectedBenefit': r.expectedBenefit,
      'rewardUnit': r.rewardUnit,
      'benefitLabel': r.benefitLabel,
      'reasons': r.reasons,
      'alternatives': [
        for (final a in r.alternatives)
          {'card': _card(a.card), 'expectedBenefit': a.expectedBenefit, 'rewardUnit': a.rewardUnit},
      ],
      'performanceNote': r.performanceNote,
      'planImpact': r.planImpact,
      'amount': r.amount,
      'planPick': switch (r.planPick) {
        final p? => {
          'card': _card(p.card),
          'expectedBenefit': p.expectedBenefit,
          'rewardUnit': p.rewardUnit,
          'benefitLabel': p.benefitLabel,
          'planImpact': p.planImpact,
          'reasons': p.reasons,
        },
        null => null,
      },
    },
    AmountRangeRecommendation() => {
      'type': 'amountRange',
      'message': r.message,
      'category': r.category.code,
      'followUp': r.followUp,
      'options': [
        for (final o in r.options)
          {
            'label': o.label,
            'card': _card(o.card),
            'note': o.note,
            'isBest': o.isBest,
          },
      ],
    },
    FollowUpQuestion() => {
      'type': 'followUp',
      'message': r.message,
      'category': r.category.code,
      'subject': r.subject,
      'options': [
        for (final o in r.options) {'label': o.label, 'question': o.question},
      ],
    },
    TextReply() => {'type': 'text', 'message': r.message},
  };

  static Map<String, Object?> _card(OwnedCard c) => {
    'id': c.id,
    'name': c.name,
    'company': c.company.code,
    'maskedNumber': c.maskedNumber,
    'type': c.type.code,
    'analysisStatus': c.analysisStatus.code,
    'productId': c.productId,
    'selected': c.selected,
    'imageUrl': c.imageUrl,
  };

  // ---- 읽기 ----

  static ChatHistoryEntry _parseEntry(Map<String, Object?> j) =>
      ChatHistoryEntry(
        question: j['question']! as String,
        summary: j['summary']! as String,
        date: DateTime.parse(j['date']! as String),
        messages: [
          for (final m in j['messages']! as List)
            _parseMessage(m as Map<String, Object?>),
        ],
      );

  static ChatMessage _parseMessage(Map<String, Object?> j) =>
      switch (j['type']) {
        'user' => UserMessage(j['text']! as String),
        'assistant' => AssistantMessage(
          _parseRecommendation(j['recommendation']! as Map<String, Object?>),
        ),
        final type => throw FormatException('알 수 없는 메시지: $type'),
      };

  static Recommendation _parseRecommendation(Map<String, Object?> j) {
    final message = j['message']! as String;
    return switch (j['type']) {
      'card' => CardRecommendation(
        message: message,
        category: _category(j),
        card: _parseCard(j['card']),
        expectedBenefit: j['expectedBenefit']! as int,
        rewardUnit: j['rewardUnit'] as String? ?? 'KRW',
        benefitLabel: j['benefitLabel']! as String,
        reasons: _strings(j['reasons']),
        alternatives: [
          for (final a in j['alternatives']! as List)
            CardComparison(
              card: _parseCard((a as Map)['card']),
              expectedBenefit: a['expectedBenefit']! as int,
              rewardUnit: a['rewardUnit'] as String? ?? 'KRW',
            ),
        ],
        performanceNote: j['performanceNote'] as String?,
        planImpact: j['planImpact'] as String?,
        amount: j['amount'] as int?,
        planPick: switch (j['planPick']) {
          final Map<String, Object?> p => PlanPick(
            card: _parseCard(p['card']),
            expectedBenefit: p['expectedBenefit']! as int,
            rewardUnit: p['rewardUnit'] as String? ?? 'KRW',
            benefitLabel: p['benefitLabel']! as String,
            planImpact: p['planImpact'] as String?,
            reasons: _strings(p['reasons']),
          ),
          _ => null,
        },
      ),
      'amountRange' => AmountRangeRecommendation(
        message: message,
        category: _category(j),
        followUp: j['followUp']! as String,
        options: [
          for (final o in j['options']! as List)
            AmountRangeOption(
              label: (o as Map)['label']! as String,
              card: _parseCard(o['card']),
              note: o['note']! as String,
              isBest: o['isBest'] == true,
            ),
        ],
      ),
      'followUp' => FollowUpQuestion(
        message: message,
        category: _category(j),
        subject: j['subject']! as String,
        options: [
          for (final o in j['options']! as List)
            FollowUpOption(
              label: (o as Map)['label']! as String,
              question: o['question']! as String,
            ),
        ],
      ),
      'text' => TextReply(message: message),
      final type => throw FormatException('알 수 없는 답변: $type'),
    };
  }

  static SpendingCategory _category(Map<String, Object?> j) =>
      _byCode(SpendingCategory.values, j['category'], (c) => c.code);

  /// 서버 값([code])으로 enum을 찾는다. 없으면 [StateError].
  static T _byCode<T>(
    List<T> values,
    Object? code,
    String Function(T) codeOf,
  ) => values.firstWhere((v) => codeOf(v) == code);

  static List<String> _strings(Object? json) => [
    for (final s in json! as List) s as String,
  ];

  static OwnedCard _parseCard(Object? json) {
    final j = json! as Map;
    return OwnedCard(
      id: j['id']! as String,
      name: j['name']! as String,
      company: _byCode(CardCompany.values, j['company'], (c) => c.code),
      maskedNumber: j['maskedNumber']! as String,
      type: _byCode(CardType.values, j['type'], (c) => c.code),
      analysisStatus: _byCode(
        AnalysisStatus.values,
        j['analysisStatus'],
        (c) => c.code,
      ),
      productId: j['productId'] as int?,
      selected: j['selected'] != false,
      imageUrl: j['imageUrl'] as String?,
    );
  }
}
