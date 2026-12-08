import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app/app_route.dart';
import 'package:frontend/features/home/data/demo_payment_repository.dart';
import 'package:frontend/features/home/presentation/transaction_history_screen.dart';
import 'package:frontend/features/onboarding/domain/transaction.dart';
import 'package:frontend/features/plan/presentation/card_plan_detail_screen.dart';
import 'package:frontend/features/recommendation/data/chat_history_store.dart';
import 'package:frontend/features/recommendation/data/recommendation_question.dart';
import 'package:frontend/features/recommendation/data/recommendation_repository.dart';
import 'package:frontend/features/recommendation/domain/recommendation.dart';
import 'package:frontend/features/recommendation/presentation/card_recommendation_screen.dart';
import 'package:frontend/features/recommendation/presentation/chat_history_screen.dart';

import '../../helpers/finders.dart';
import '../../helpers/pump_app.dart';

/// 대화 목록 (입력창도 스크롤 영역이 있어 목록을 따로 지정한다)
final _chatList = find.descendant(
  of: find.byType(ListView),
  matching: find.byType(Scrollable),
);

Recommendation _answer(String question) =>
    FakeRecommendationRepository.answer(question, month: testCurrentMonth);

void main() {
  group('질문 읽기', () {
    test('업종과 가맹점 이름으로 업종을 찾는다', () {
      expect(
        RecommendationQuestion.categoryOf('아웃백에서 10만 원'),
        SpendingCategory.dining,
      );
      expect(
        RecommendationQuestion.categoryOf('GS25 갈 건데'),
        SpendingCategory.convenienceStore,
      );
      expect(
        RecommendationQuestion.categoryOf('스타벅스 갈래'),
        SpendingCategory.cafe,
      );
      expect(RecommendationQuestion.categoryOf('뭐 쓰지?'), isNull);
    });

    test('브랜드 줄임말도 알아보고, 가맹점은 정식 이름으로 돌려준다', () {
      for (final question in ['스벅 갈래', '컴포즈 갈 건데', '빽다방 5천원', '씨유 갈래']) {
        expect(
          RecommendationQuestion.categoryOf(question),
          isNotNull,
          reason: question,
        );
      }
      expect(RecommendationQuestion.merchantOf('스벅 5천원'), '스타벅스');
      expect(RecommendationQuestion.merchantOf('투썸 갈래'), '투썸플레이스');
      expect(RecommendationQuestion.merchantOf('커피빈 갈래'), '커피빈');
      expect(RecommendationQuestion.merchantOf('아웃백에서 10만 원'), '아웃백');
      // 업종 이름은 가맹점이 아니다.
      expect(RecommendationQuestion.merchantOf('카페 갈래'), isNull);
    });

    test('브랜드를 말하면 되묻지 않고, 업종만 말하면 브랜드 버튼(최대 4개)을 보여준다', () {
      List<String>? labels(String question, SpendingCategory category) =>
          RecommendationQuestion.brandFollowUp(
            question,
            category,
          )?.options.map((o) => o.label).toList();

      // 버튼에 없는 브랜드도 가맹점이라 되묻지 않는다.
      expect(labels('빽다방 갈래', SpendingCategory.cafe), isNull);
      expect(labels('스벅 갈래', SpendingCategory.cafe), isNull);
      expect(labels('카페 갈 건데', SpendingCategory.cafe), [
        '스타벅스',
        '투썸플레이스',
        '메가커피',
      ]);
      // 컴포즈커피는 버튼에서 뺐지만 가맹점으로는 알아본다 (#345).
      expect(labels('컴포즈 갈 건데', SpendingCategory.cafe), isNull);
      expect(labels('편의점 갈 건데', SpendingCategory.convenienceStore), [
        'GS25',
        'CU',
        '세븐일레븐',
        '이마트24',
      ]);
      // 제과점은 카페 업종이지만 제과점 브랜드를 묻는다.
      expect(labels('빵집 가는데 카드 뭐 써?', SpendingCategory.cafe), [
        '파리바게뜨',
        '뚜레쥬르',
      ]);
      // 영화관은 문화·여행 업종. 여행처럼 영화가 아니면 묻지 않는다.
      expect(labels('영화 보러 갈 건데', SpendingCategory.cultureTravel), [
        'CGV',
        '롯데시네마',
        '메가박스',
      ]);
      expect(labels('여행 가는데', SpendingCategory.cultureTravel), isNull);
    });

    test('제과점·영화관 업종과 브랜드를 알아보고, 고른 브랜드로 다시 묻는다', () {
      expect(
        RecommendationQuestion.categoryOf('베이커리 갈래'),
        SpendingCategory.cafe,
      );
      expect(
        RecommendationQuestion.categoryOf('파바에서 1만 원'),
        SpendingCategory.cafe,
      );
      expect(RecommendationQuestion.merchantOf('파바에서 1만 원'), '파리바게뜨');
      expect(
        RecommendationQuestion.categoryOf('롯시 갈 건데'),
        SpendingCategory.cultureTravel,
      );
      expect(
        RecommendationQuestion.categoryOf('메가박스 2만 원'),
        SpendingCategory.cultureTravel,
      );
      final bakery = RecommendationQuestion.brandFollowUp(
        '제과점 갈 건데',
        SpendingCategory.cafe,
      )!;
      expect(bakery.message, '어느 제과점에 가시나요? 제과점 브랜드마다 카드 혜택이 달라요.');
      expect(bakery.options.last.question, '뚜레쥬르 갈 건데');
      final movie = RecommendationQuestion.brandFollowUp(
        '영화 보러 갈 건데',
        SpendingCategory.cultureTravel,
      )!;
      expect(movie.options.first.question, 'CGV 보러 갈 건데');
    });

    test('만·천·쉼표 금액을 원으로 바꾼다', () {
      expect(RecommendationQuestion.amountOf('10만 원 결제'), 100000);
      expect(RecommendationQuestion.amountOf('5만원이면?'), 50000);
      expect(RecommendationQuestion.amountOf('3천원'), 3000);
      expect(RecommendationQuestion.amountOf('25,000원 결제'), 25000);
      expect(RecommendationQuestion.amountOf('GS25 갈 건데'), isNull);
    });
  });

  group('가짜 추천', () {
    test('금액이 있으면 혜택이 가장 큰 카드 한 장을 추천한다', () {
      final r = _answer('아웃백에서 10만 원 결제할 거야') as CardRecommendation;

      expect(r.message, '현재 플랜을 기준으로 신한 Deep Dream이 가장 유리해요.');
      expect(r.card.name, '신한 Deep Dream');
      expect(r.expectedBenefit, 10000);
      expect(r.benefitLabel, '음식·배달 10% 할인');
      expect(r.performanceNote, '실적까지 62,000원 남음');
      expect(r.planImpact, '음식·배달 목표 130,000원 → 30,000원');
      expect(r.reasons, [
        '혜택 한도가 남아 있어 10% 할인이 적용돼요.',
        '실적 달성에도 도움이 되고 추가 소비가 필요하지 않아요.',
      ]);
      expect(r.alternatives.map((c) => c.expectedBenefit), [5000, 3000]);
      expect(r.summary, '신한 Deep Dream을 추천했어요');
    });

    test('남은 혜택 한도보다 많이 받을 수는 없다', () {
      final r = _answer('아웃백에서 30만 원') as CardRecommendation;
      expect(r.expectedBenefit, 14000);
      expect(r.reasons.first, '남은 혜택 한도만큼 14,000원이 적용돼요.');
    });

    test('금액이 없으면 금액 구간별로 추천하고 평소 결제 금액 구간을 현재 최적으로 표시한다', () {
      final r = _answer('GS25 갈 건데 카드 뭐 써?') as AmountRangeRecommendation;

      expect(r.options.map((o) => o.card.name), [
        'KB My WE:SH',
        '신한 Deep Dream',
        '우리 카드의정석',
      ]);
      expect(r.options.map((o) => o.note), [
        '최대 1,000원 할인',
        '5% 할인 · 한도 여유',
        '정액 할인 후 적립 유리',
      ]);
      expect(r.options.map((o) => o.isBest), [false, true, false]);
      expect(r.summary, '금액 구간별로 3장을 안내했어요');
    });

    test('편의점·카페만 말하면 브랜드를 되묻고, 고르면 업종 이름을 브랜드로 바꿔 묻는다', () {
      final r = _answer('편의점 갈 건데 카드 뭐 써?') as FollowUpQuestion;

      expect(r.message, '어느 편의점에 가시나요? 편의점 브랜드마다 카드 혜택이 달라요.');
      expect(r.options.map((o) => o.label), ['GS25', 'CU', '세븐일레븐', '이마트24']);
      expect(r.options.first.question, 'GS25 갈 건데 카드 뭐 써?');
      expect(_answer('커피 마실 건데'), isA<FollowUpQuestion>());
      expect(_answer('스타벅스에서 5천원'), isA<CardRecommendation>());
      expect(_answer('CU 3천원'), isA<CardRecommendation>());
    });

    test('마트만 말하면 마트 브랜드를 되묻는다 (#432)', () {
      final r = _answer('마트 갈 건데 카드 뭐 써?') as FollowUpQuestion;

      expect(r.message, '어느 마트에 가시나요? 마트 브랜드마다 카드 혜택이 달라요.');
      expect(r.category, SpendingCategory.convenienceStore);
      expect(r.options.map((o) => o.label), ['이마트', '롯데마트', '홈플러스']);
      expect(r.options.first.question, '이마트 갈 건데 카드 뭐 써?');
      expect(
        (_answer('대형마트에서 장 볼 거야') as FollowUpQuestion).options.first.question,
        '이마트에서 장 볼 거야',
      );
      // 브랜드나 버튼에 없는 마트 이름을 말하면 되묻지 않는다.
      expect(_answer('이마트에서 5만원'), isA<CardRecommendation>());
      expect(_answer('하나로마트 3만원'), isA<CardRecommendation>());
      // 이마트24는 마트가 아니라 편의점 브랜드로 읽는다.
      expect(RecommendationQuestion.merchantOf('이마트24 3천원'), '이마트24');
      expect(
        (_answer('편의점 갈 건데') as FollowUpQuestion).subject,
        '편의점',
      );
    });

    test('온라인 쇼핑·백화점·배달앱·패밀리레스토랑도 브랜드를 되묻는다', () {
      FollowUpQuestion ask(String question) =>
          _answer(question) as FollowUpQuestion;
      List<String> labels(String question) =>
          ask(question).options.map((o) => o.label).toList();

      expect(ask('온라인 쇼핑 5만 원이면?').message,
          '어느 쇼핑몰에서 결제하시나요? 쇼핑몰마다 카드 혜택이 달라요.');
      expect(labels('온라인 쇼핑 5만 원이면?'), ['쿠팡', 'G마켓', '옥션', '11번가']);
      expect(ask('온라인 쇼핑 5만 원이면?').options.first.question, '쿠팡 5만 원이면?');

      expect(labels('백화점 갈 건데'), ['롯데', '현대', '신세계']);
      // 버튼은 짧게, 다시 묻는 질문에는 백화점 이름 전체를 쓴다.
      expect(ask('백화점 갈 건데').options.first.question, '롯데백화점 갈 건데');

      expect(ask('배달 시킬 건데').message,
          '어느 배달앱으로 주문하시나요? 배달앱마다 카드 혜택이 달라요.');
      expect(labels('배달 시킬 건데'), ['배달의민족', '쿠팡이츠', '요기요']);
      expect(ask('배달 시킬 건데').category, SpendingCategory.dining);

      expect(labels('패밀리레스토랑 갈 건데'), ['아웃백', '빕스', '애슐리']);
      expect(_answer('애슐리퀸즈 4만원'), isA<CardRecommendation>());
      expect(labels('레스토랑 갈 건데'), ['아웃백', '빕스', '애슐리']);

      expect(ask('구독 결제할 건데').message,
          '어느 구독 서비스를 결제하시나요? 서비스마다 카드 혜택이 달라요.');
      expect(labels('구독 결제할 건데'), ['유튜브프리미엄', '넷플릭스', '티빙', '웨이브']);
      expect(ask('OTT 결제할 건데').category, SpendingCategory.telecomSubscription);
      expect(ask('구독 결제할 건데').options[1].question, '넷플릭스 결제할 건데');
      // 브랜드를 말하면 되묻지 않는다. (가짜 데이터에는 정기결제 혜택 카드가 없어 안내 문구로 답한다)
      expect(_answer('넷플릭스 17000원'), isNot(isA<FollowUpQuestion>()));
      expect(RecommendationQuestion.merchantOf('유튜브 프리미엄 14900원'), '유튜브프리미엄');
      expect(ask('레스토랑 갈 건데').options.first.question, '아웃백 갈 건데');

      // 브랜드를 말하면 바로 추천하고, 쿠팡이츠는 쿠팡(쇼핑)이 아니라 배달앱으로 읽는다.
      expect(_answer('쿠팡 3만원'), isA<CardRecommendation>());
      expect(RecommendationQuestion.categoryOf('쿠팡이츠 2만원'), SpendingCategory.dining);
      expect(RecommendationQuestion.categoryOf('쿠팡 3만원'), SpendingCategory.shopping);
      expect(RecommendationQuestion.categoryOf('빕스 5만원'), SpendingCategory.dining);
      expect(_answer('신세계 10만원'), isA<CardRecommendation>());
      // 그냥 쇼핑은 어느 쪽인지 몰라 되묻지 않는다.
      expect(
        RecommendationQuestion.brandFollowUp('쇼핑 10만원', SpendingCategory.shopping),
        isNull,
      );
    });

    test('업종을 모르면 다시 물어본다', () {
      expect(_answer('뭐 쓰지?'), isA<TextReply>());
    });
  });

  group('RECOMMEND 화면', () {
    testWidgets('시작 화면은 안내, 빠른 질문, 예시 질문을 보여준다', (tester) async {
      await pumpAppAt(tester, AppRoute.cardRecommendation);

      expect(find.byType(CardRecommendationScreen), findsOneWidget);
      expect(findText('결제 전, 어떤 카드를\n사용할지 물어보세요'), findsOneWidget);
      expect(find.bySemanticsLabel('빠른 질문 편의점'), findsOneWidget);
      expect(findText('“아웃백에서 10만 원 결제할 거야”'), findsOneWidget);
      expect(findText('대화 기록'), findsOneWidget);
    });

    testWidgets('예시 질문을 누르면 찾는 중 안내 뒤에 추천 카드를 보여준다', (tester) async {
      await pumpAppAt(
        tester,
        AppRoute.cardRecommendation,
        recommendation: FakeRecommendationRepository(
          delay: const Duration(seconds: 1),
          now: () => testNow,
        ),
      );

      await tester.tap(findText('“아웃백에서 10만 원 결제할 거야”'));
      await tester.pump();

      expect(findText('아웃백에서 10만 원 결제할 거야'), findsOneWidget);
      expect(findText('가장 유리한 카드를 찾고 있어요.'), findsOneWidget);
      expect(find.byTooltip('보내기'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(findText('가장 유리한 카드를 찾고 있어요.'), findsNothing);
      expect(findText('현재 플랜을 기준으로 신한 Deep Dream이 가장 유리해요.'), findsOneWidget);
      expect(findText('추천'), findsOneWidget);
      expect(findText('10,000원'), findsOneWidget);
      expect(findText('음식·배달 목표 130,000원 → 30,000원'), findsOneWidget);
      await tester.scrollUntilVisible(
        findText('다른 카드와 비교'),
        200,
        scrollable: _chatList,
      );
      expect(findText('5,000원'), findsOneWidget);
      expect(findText('새 대화'), findsOneWidget);
    });

    testWidgets('금액 없이 물어보면 금액 구간별 추천을 보여준다', (tester) async {
      await pumpAppAt(tester, AppRoute.cardRecommendation);

      await tester.enterText(find.byType(TextField), 'GS25 갈 건데 카드 뭐 쓸까');
      await tester.pump();
      await tester.tap(find.byTooltip('보내기'));
      await tester.pumpAndSettle();

      expect(findText('금액 구간별 추천'), findsOneWidget);
      expect(findText('10,000원 미만'), findsOneWidget);
      expect(findText('현재 최적'), findsOneWidget);
      await tester.scrollUntilVisible(
        findText('정확한 금액을 입력하면 카드 한 장과 예상 혜택을 바로 추천해드려요.'),
        200,
        scrollable: _chatList,
      );
    });

    testWidgets('새 대화를 시작하면 지난 대화가 기록 맨 위에 남는다', (tester) async {
      await pumpAppAt(tester, AppRoute.cardRecommendation);
      await tester.tap(find.bySemanticsLabel('빠른 질문 외식'));
      await tester.pumpAndSettle();

      await tester.tap(findText('새 대화'));
      await tester.pumpAndSettle();
      expect(findText('결제 전, 어떤 카드를\n사용할지 물어보세요'), findsOneWidget);

      await tester.tap(findText('대화 기록'));
      await tester.pumpAndSettle();

      expect(find.byType(ChatHistoryScreen), findsOneWidget);
      expect(findText('외식 결제할 때 카드 뭐 써?'), findsOneWidget);
      expect(findText('오늘'), findsNWidgets(2));
      expect(findText('10월 18일'), findsOneWidget);
      expect(findText('10월 15일'), findsOneWidget);
      expect(findText('신한 Deep Dream을 추천했어요'), findsOneWidget);
    });

    testWidgets('대화 기록을 누르면 그 대화를 다시 보여준다', (tester) async {
      await pumpAppAt(tester, AppRoute.cardRecommendation);
      await tester.tap(findText('대화 기록'));
      await tester.pumpAndSettle();

      await tester.tap(findText('온라인 쇼핑 5만 원이면?'));
      await tester.pumpAndSettle();

      expect(find.byType(CardRecommendationScreen), findsOneWidget);
      expect(findText('온라인 쇼핑 5만 원이면?'), findsOneWidget);
      expect(findText('추천 이유'), findsOneWidget);
    });

    testWidgets('대화 기록을 왼쪽으로 밀면 지우고 기기에 저장한다', (tester) async {
      final store = MemoryChatHistoryStore();
      await pumpAppAt(tester, AppRoute.cardRecommendation, chatHistory: store);
      await tester.tap(findText('대화 기록'));
      await tester.pumpAndSettle();
      expect(findText('대화 3개 · 왼쪽으로 밀어서 삭제'), findsOneWidget);

      await tester.drag(findText('온라인 쇼핑 5만 원이면?'), const Offset(-500, 0));
      await tester.pumpAndSettle();

      expect(findText('온라인 쇼핑 5만 원이면?'), findsNothing);
      expect(findText('대화 2개 · 왼쪽으로 밀어서 삭제'), findsOneWidget);
      final saved = await store.load();
      expect(saved, hasLength(2));
      expect(saved!.map((e) => e.question), isNot(contains('온라인 쇼핑 5만 원이면?')));
    });

    testWidgets('전체 삭제를 확인하면 대화 기록을 모두 지운다', (tester) async {
      final store = MemoryChatHistoryStore();
      await pumpAppAt(tester, AppRoute.cardRecommendation, chatHistory: store);
      await tester.tap(findText('대화 기록'));
      await tester.pumpAndSettle();

      await tester.tap(findText('전체 삭제'));
      await tester.pumpAndSettle();
      expect(findText('대화 기록을 모두 지울까요?'), findsOneWidget);
      await tester.tap(findText('취소'));
      await tester.pumpAndSettle();
      expect(findText('온라인 쇼핑 5만 원이면?'), findsOneWidget);

      await tester.tap(findText('전체 삭제'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, '전체 삭제').last);
      await tester.pumpAndSettle();

      expect(findText('아직 대화 기록이 없어요.'), findsOneWidget);
      expect(await store.load(), isEmpty);
    });

    testWidgets('기기에 저장된 대화 기록을 불러온다', (tester) async {
      final store = MemoryChatHistoryStore([
        ChatHistoryEntry(
          question: '저장해 둔 질문',
          summary: '추천할 카드를 찾지 못했어요',
          date: testNow,
          messages: const [
            UserMessage('저장해 둔 질문'),
            AssistantMessage(TextReply(message: '저장해 둔 답변')),
          ],
        ),
      ]);
      await pumpAppAt(tester, AppRoute.cardRecommendation, chatHistory: store);
      await tester.tap(findText('대화 기록'));
      await tester.pumpAndSettle();

      expect(findText('저장해 둔 질문'), findsOneWidget);
      expect(findText('온라인 쇼핑 5만 원이면?'), findsNothing);

      await tester.tap(findText('저장해 둔 질문'));
      await tester.pumpAndSettle();
      expect(findText('저장해 둔 답변'), findsOneWidget);
      expect(await store.load(), isEmpty);
    });

    testWidgets('시연 결제를 하면 그 가맹점·금액·카드로 거래내역에 추가된다', (tester) async {
      final payments = FakeDemoPayments();
      await pumpAppAt(
        tester,
        AppRoute.cardRecommendation,
        demoPayments: payments,
      );
      await tester.tap(findText('“아웃백에서 10만 원 결제할 거야”'));
      await tester.pumpAndSettle();

      final pay = find.text('이 카드로 결제하기 (시연)');
      expect(pay, findsWidgets);
      await tester.scrollUntilVisible(pay.first, 200, scrollable: _chatList);
      await tester.tap(pay.first);
      await tester.pumpAndSettle();
      expect(findText('시연 결제'), findsOneWidget);
      expect(findText('100,000원'), findsWidgets);

      await tester.tap(findText('결제하기'));
      await tester.pumpAndSettle();

      final [paid] = payments.inMonth(testCurrentMonth);
      expect(paid.merchantName, '아웃백');
      expect(paid.amount, 100000);
      expect(paid.category, SpendingCategory.dining);
      expect(paid.approvedAt, testNow);
      expect(findText('아웃백 100,000원 결제를 추가했어요.'), findsOneWidget);

      await tester.tap(findText('거래내역 보기'));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionHistoryScreen), findsOneWidget);
      expect(findText('100,000원'), findsWidgets);
    });

    testWidgets('시연 결제를 취소하면 거래를 추가하지 않는다', (tester) async {
      final payments = FakeDemoPayments();
      await pumpAppAt(
        tester,
        AppRoute.cardRecommendation,
        demoPayments: payments,
      );
      await tester.tap(findText('“아웃백에서 10만 원 결제할 거야”'));
      await tester.pumpAndSettle();
      final pay = find.text('이 카드로 결제하기 (시연)');
      await tester.scrollUntilVisible(pay.first, 200, scrollable: _chatList);
      await tester.tap(pay.first);
      await tester.pumpAndSettle();
      await tester.tap(findText('취소'));
      await tester.pumpAndSettle();

      expect(payments.inMonth(testCurrentMonth), isEmpty);
    });

    testWidgets('편의점을 물으면 브랜드를 되묻고, 브랜드를 고르면 구간별로 추천한다', (tester) async {
      await pumpAppAt(tester, AppRoute.cardRecommendation);

      await tester.tap(findText('“편의점 갈 건데 카드 뭐 써?”'));
      await tester.pumpAndSettle();

      expect(findText('어느 편의점에 가시나요? 편의점 브랜드마다 카드 혜택이 달라요.'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('GS25 고르기'));
      await tester.pumpAndSettle();

      expect(findText('GS25 갈 건데 카드 뭐 써?'), findsOneWidget);
      expect(findText('금액 구간별 추천'), findsOneWidget);
    });

    testWidgets('다른 카드와 비교의 카드를 누르면 그 카드의 플랜 상세가 열린다', (tester) async {
      await pumpAppAt(tester, AppRoute.cardRecommendation);
      await tester.tap(findText('“아웃백에서 10만 원 결제할 거야”'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        findText('KB My WE:SH'),
        200,
        scrollable: _chatList,
      );

      await tester.tap(findText('KB My WE:SH'));
      await tester.pumpAndSettle();

      expect(find.byType(CardPlanDetailScreen), findsOneWidget);
      expect(find.bySemanticsLabel('카드 추천'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      expect(find.byType(CardPlanDetailScreen), findsNothing);
      expect(findText('추천 이유'), findsOneWidget);
    });
  });
}
