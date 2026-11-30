import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/network/token_storage.dart';
import 'package:frontend/features/onboarding/domain/card_company.dart';
import 'package:frontend/features/onboarding/domain/owned_card.dart';
import 'package:frontend/features/onboarding/domain/transaction.dart';
import 'package:frontend/features/recommendation/data/chat_history_store.dart';
import 'package:frontend/features/recommendation/domain/recommendation.dart';

const _card = OwnedCard(
  id: 'SH-1',
  name: '신한 Deep Dream',
  company: CardCompany.shinhan,
  maskedNumber: '1234',
  type: CardType.check,
  analysisStatus: AnalysisStatus.partial,
  productId: 7,
  selected: false,
  imageUrl: 'https://example.com/card.png',
);

const _other = OwnedCard(
  id: 'KB-2',
  name: 'KB My WE:SH',
  company: CardCompany.kb,
  maskedNumber: '5678',
  type: CardType.credit,
  analysisStatus: AnalysisStatus.available,
);

final _entry = ChatHistoryEntry(
  question: '외식 3만 원이면?',
  summary: 'KB My WE:SH를 추천했어요',
  date: DateTime(2026, 10, 18, 9, 30),
  messages: const [
    UserMessage('외식 3만 원이면?'),
    AssistantMessage(
      CardRecommendation(
        message: '이 카드가 좋아요',
        category: SpendingCategory.dining,
        card: _card,
        expectedBenefit: 3000,
        benefitLabel: '외식 10% 할인',
        reasons: ['할인율이 가장 높아요'],
        alternatives: [CardComparison(card: _other, expectedBenefit: 1500)],
        performanceNote: '실적까지 62,000원 남음',
        amount: 30000,
        planPick: PlanPick(
          card: _other,
          expectedBenefit: 1500,
          benefitLabel: '외식 5% 혜택',
          planImpact: '외식 남은 목표 100,000원 → 70,000원',
          reasons: ['목표가 가장 많이 남았어요'],
        ),
      ),
    ),
    UserMessage('편의점은?'),
    AssistantMessage(
      FollowUpQuestion(
        message: '어느 편의점에 가시나요?',
        category: SpendingCategory.convenienceStore,
        subject: '편의점',
        options: [FollowUpOption(label: 'GS25', question: 'GS25 갈 건데 카드 뭐 써?')],
      ),
    ),
    AssistantMessage(
      AmountRangeRecommendation(
        message: '금액마다 달라요',
        category: SpendingCategory.convenienceStore,
        followUp: '금액을 알려주세요',
        options: [
          AmountRangeOption(
            label: '10,000원 미만',
            card: _card,
            note: '최대 1,000원 할인',
            isBest: true,
          ),
        ],
      ),
    ),
    AssistantMessage(TextReply(message: '잘 모르겠어요')),
    PendingMessage(),
  ],
);

void main() {
  test('대화 기록을 JSON으로 저장했다가 그대로 되살린다 (기다리는 중 표시는 빼고)', () {
    final [restored] = ChatHistoryCodec.decode(
      ChatHistoryCodec.encode([_entry]),
    );

    expect(restored.question, _entry.question);
    expect(restored.summary, _entry.summary);
    expect(restored.date, _entry.date);
    expect(restored.messages, hasLength(6));

    final card =
        (restored.messages[1] as AssistantMessage).recommendation
            as CardRecommendation;
    expect(card.category, SpendingCategory.dining);
    expect(card.card.name, '신한 Deep Dream');
    expect(card.card.company, CardCompany.shinhan);
    expect(card.card.type, CardType.check);
    expect(card.card.analysisStatus, AnalysisStatus.partial);
    expect(card.card.productId, 7);
    expect(card.card.selected, isFalse);
    expect(card.card.imageUrl, 'https://example.com/card.png');
    expect(card.alternatives.single.expectedBenefit, 1500);
    expect(card.performanceNote, '실적까지 62,000원 남음');
    expect(card.planImpact, isNull);
    expect(card.amount, 30000);
    expect(card.planPick!.card.id, 'KB-2');
    expect(card.planPick!.planImpact, '외식 남은 목표 100,000원 → 70,000원');
    expect(card.summary, _entry.summary);

    final followUp =
        (restored.messages[3] as AssistantMessage).recommendation
            as FollowUpQuestion;
    expect(followUp.options.single.question, 'GS25 갈 건데 카드 뭐 써?');

    final range =
        (restored.messages[4] as AssistantMessage).recommendation
            as AmountRangeRecommendation;
    expect(range.options.single.isBest, isTrue);
    expect(range.followUp, '금액을 알려주세요');

    expect(
      (restored.messages[5] as AssistantMessage).recommendation,
      isA<TextReply>(),
    );
  });

  test('읽지 못하는 대화는 건너뛰고, 깨진 값이면 빈 기록', () {
    final good = ChatHistoryCodec.encode([_entry]);
    final mixed = '[{"question": 1}, ${good.substring(1, good.length - 1)}]';

    expect(ChatHistoryCodec.decode(mixed), hasLength(1));
    expect(ChatHistoryCodec.decode('not json'), isEmpty);
  });

  test('기기 저장소는 최근 30개까지만 남기고, 로그아웃하면 함께 지워진다', () async {
    final storage = MemoryTokenStorage();
    final store = LocalChatHistoryStore(storage);
    expect(await store.load(), isNull);

    await store.save(List.filled(35, _entry));
    expect(await store.load(), hasLength(ChatHistoryStore.maxEntries));

    await storage.clear();
    expect(await store.load(), isNull);
  });
}
