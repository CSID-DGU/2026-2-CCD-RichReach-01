import '../../onboarding/domain/transaction.dart';
import '../domain/recommendation.dart';

/// 결제 질문 글자에서 업종·금액·브랜드를 읽는다. 가짜 구현과 실제 API 구현이 함께 쓴다.
///
/// 실제 API 구현은 여기서 업종을 읽으면 `POST /api/recommendations/manual`로, 못 읽으면
/// `POST /api/recommendations/chat`(서버가 자연어를 해석)으로 보낸다.
abstract final class RecommendationQuestion {
  /// 업종을 알아볼 단어 (가맹점 이름 포함). 되묻기 버튼으로 보여주는 브랜드는 [_groups]에 있다.
  ///
  /// 업종은 백엔드 가맹점 업종 규칙과 같다: 제과점(베이커리)은 카페, 영화관은 문화·여행.
  static const _keywords = {
    SpendingCategory.cafe: [
      '카페', '커피', '빵집', '베이커리', '제과점', '제과', //
      // 버튼에는 없지만 알아보는 카페 브랜드
      '컴포즈', '이디야', '빽다방', '할리스', '폴바셋', '커피빈', '파스쿠찌',
    ],
    SpendingCategory.convenienceStore: [
      '편의점', '대형마트', '마트', '슈퍼', //
      // 버튼에는 없지만 알아보는 마트 (가맹점으로 보고 되묻지 않는다)
      '하나로마트', '트레이더스', '노브랜드',
    ],
    SpendingCategory.dining: ['외식', '식당', '아웃백', '맛집', '레스토랑', '패밀리', '배달', '치킨'],
    SpendingCategory.shopping: ['쇼핑', '쿠팡', '무신사', '온라인', '인터넷', '백화점', '옷'],
    SpendingCategory.transport: ['교통', '택시', '버스', '지하철', 'KTX'],
    SpendingCategory.fuelVehicle: ['주유', '충전소', '세차'],
    SpendingCategory.telecomSubscription: ['구독', 'OTT', '스트리밍'],
    SpendingCategory.cultureTravel: ['영화', '극장'],
  };

  /// 업종 이름이라 가맹점으로 보지 않는 단어
  static const _generic = {
    '카페', '커피', '빵집', '베이커리', '제과점', '제과', '편의점', '대형마트', '마트', '슈퍼', //
    '외식', '식당', '맛집', '레스토랑', '패밀리', '배달', '치킨', '쇼핑', '온라인', '인터넷', '백화점', //
    '옷', '교통', '택시', '버스', '지하철', '주유', '충전소', '세차', '영화', '극장', //
    '구독', 'OTT', '스트리밍',
  };

  /// 브랜드마다 혜택이 달라 브랜드를 되묻는 묶음. 버튼은 묶음마다 최대 4개이고 이 순서대로 보여준다.
  /// - [ask]: 되묻는 말.
  /// - [words]: 이 묶음을 가리키는 말(예: "빵집"). 질문에 있으면 이 묶음으로 되묻는다. 긴 말부터 적는다.
  /// - [fallback]: 그 업종인데 어느 묶음의 말도 없으면 이 묶음으로 되묻는다 (예: "카페 업종").
  /// - [shortLabel]: 버튼에는 브랜드 이름에서 [subject]를 뺀 이름을 쓴다 (예: "롯데백화점" → "롯데").
  ///
  /// 브랜드는 묶음 순서대로 찾으므로, 긴 이름을 가진 묶음을 앞에 둔다
  /// (예: "이마트24"는 이마트보다, "쿠팡이츠"는 쿠팡보다 먼저).
  static const _groups = [
    (
      category: SpendingCategory.convenienceStore,
      subject: '편의점',
      ask: '어느 편의점에 가시나요? 편의점 브랜드마다 카드 혜택이 달라요.',
      words: ['편의점'],
      fallback: true,
      shortLabel: false,
      brands: [
        (name: 'GS25', words: ['GS25', 'GS 25', '지에스25']),
        (name: 'CU', words: ['CU', '씨유']),
        (name: '세븐일레븐', words: ['세븐일레븐', '7-ELEVEN', '7일레븐']),
        (name: '이마트24', words: ['이마트24', 'EMART24']),
      ],
    ),
    (
      category: SpendingCategory.convenienceStore,
      subject: '마트',
      ask: '어느 마트에 가시나요? 마트 브랜드마다 카드 혜택이 달라요.',
      words: ['대형마트', '마트', '슈퍼'],
      fallback: false,
      shortLabel: false,
      brands: [
        (name: '이마트', words: ['이마트', 'EMART']),
        (name: '롯데마트', words: ['롯데마트']),
        (name: '홈플러스', words: ['홈플러스']),
      ],
    ),
    (
      category: SpendingCategory.cafe,
      subject: '제과점',
      ask: '어느 제과점에 가시나요? 제과점 브랜드마다 카드 혜택이 달라요.',
      words: ['빵집', '베이커리', '제과점', '제과'],
      fallback: false,
      shortLabel: false,
      brands: [
        (name: '파리바게뜨', words: ['파리바게뜨', '파리바게트', '파바']),
        (name: '뚜레쥬르', words: ['뚜레쥬르', '뚜쥬']),
      ],
    ),
    (
      category: SpendingCategory.cafe,
      subject: '카페',
      ask: '어느 카페에 가시나요? 카페 브랜드마다 카드 혜택이 달라요.',
      words: ['카페', '커피'],
      fallback: true,
      shortLabel: false,
      brands: [
        (name: '스타벅스', words: ['스타벅스', '스벅']),
        (name: '투썸플레이스', words: ['투썸']),
        (name: '메가커피', words: ['메가커피', '메가 커피', '메가MGC']),
      ],
    ),
    (
      category: SpendingCategory.cultureTravel,
      subject: '영화관',
      ask: '어느 영화관에 가시나요? 영화관 브랜드마다 카드 혜택이 달라요.',
      words: ['영화', '극장'],
      fallback: false,
      shortLabel: false,
      brands: [
        (name: 'CGV', words: ['CGV']),
        (name: '롯데시네마', words: ['롯데시네마', '롯시']),
        (name: '메가박스', words: ['메가박스']),
      ],
    ),
    (
      category: SpendingCategory.dining,
      subject: '배달앱',
      ask: '어느 배달앱으로 주문하시나요? 배달앱마다 카드 혜택이 달라요.',
      words: ['배달앱', '배달 앱', '배달'],
      fallback: false,
      shortLabel: false,
      brands: [
        (name: '배달의민족', words: ['배달의민족', '배달의 민족', '배민']),
        (name: '쿠팡이츠', words: ['쿠팡이츠', '쿠팡 이츠']),
        (name: '요기요', words: ['요기요']),
      ],
    ),
    (
      category: SpendingCategory.dining,
      subject: '패밀리레스토랑',
      ask: '어느 패밀리레스토랑에 가시나요? 브랜드마다 카드 혜택이 달라요.',
      words: ['패밀리레스토랑', '패밀리 레스토랑', '패밀리', '레스토랑'],
      fallback: false,
      shortLabel: false,
      brands: [
        (name: '아웃백', words: ['아웃백']),
        (name: '빕스', words: ['빕스', 'VIPS']),
        (name: '애슐리', words: ['애슐리']),
      ],
    ),
    (
      category: SpendingCategory.shopping,
      subject: '쇼핑몰',
      ask: '어느 쇼핑몰에서 결제하시나요? 쇼핑몰마다 카드 혜택이 달라요.',
      words: [
        '온라인쇼핑', '온라인 쇼핑', '인터넷쇼핑', '인터넷 쇼핑', //
        '쇼핑몰', '온라인', '인터넷',
      ],
      fallback: false,
      shortLabel: false,
      brands: [
        (name: '쿠팡', words: ['쿠팡', 'COUPANG']),
        (name: 'G마켓', words: ['G마켓', '지마켓', 'GMARKET']),
        (name: '옥션', words: ['옥션']),
        (name: '11번가', words: ['11번가']),
      ],
    ),
    (
      category: SpendingCategory.telecomSubscription,
      subject: '구독 서비스',
      ask: '어느 구독 서비스를 결제하시나요? 서비스마다 카드 혜택이 달라요.',
      words: ['구독', 'OTT', '스트리밍'],
      fallback: false,
      shortLabel: false,
      brands: [
        (name: '유튜브프리미엄', words: ['유튜브프리미엄', '유튜브 프리미엄', '유튜브', 'YOUTUBE']),
        (name: '넷플릭스', words: ['넷플릭스', 'NETFLIX']),
        (name: '티빙', words: ['티빙', 'TVING']),
        (name: '웨이브', words: ['웨이브', 'WAVVE']),
      ],
    ),
    (
      category: SpendingCategory.shopping,
      subject: '백화점',
      ask: '어느 백화점에 가시나요? 백화점마다 카드 혜택이 달라요.',
      words: ['백화점'],
      fallback: false,
      shortLabel: true,
      brands: [
        (name: '롯데백화점', words: ['롯데백화점', '롯데 백화점']),
        (name: '현대백화점', words: ['현대백화점', '현대 백화점']),
        (name: '신세계백화점', words: ['신세계백화점', '신세계 백화점', '신세계']),
      ],
    ),
  ];

  static bool _mentions(String text, List<String> words) =>
      words.any((word) => text.contains(word.toUpperCase()));

  /// 질문에 든 브랜드 (업종, 버튼 이름). 없으면 null.
  static (SpendingCategory, String)? _brandOf(String question) {
    final text = question.toUpperCase();
    for (final group in _groups) {
      for (final (:name, :words) in group.brands) {
        if (_mentions(text, words)) return (group.category, name);
      }
    }
    return null;
  }

  /// 업종을 알 수 없을 때의 안내 (가짜 구현)
  static const unknownCategoryReply = TextReply(
    message:
        '어디에서 결제하실지 알려주시면 가장 유리한 카드를 추천해 드릴게요. '
        '예) 스타벅스, 편의점, 온라인 쇼핑',
  );

  /// 질문에서 업종을 찾는다. 모르면 null.
  static SpendingCategory? categoryOf(String question) {
    if (_brandOf(question) case (final category, _)) return category;
    final text = question.toUpperCase();
    for (final MapEntry(key: category, value: words) in _keywords.entries) {
      if (words.any((word) => text.contains(word.toUpperCase()))) {
        return category;
      }
    }
    for (final category in SpendingCategory.values) {
      if (question.contains(category.label)) return category;
    }
    return null;
  }

  /// 질문에서 금액(원)을 찾는다. (예: "10만 원" → 100000, "3천원" → 3000, "25,000원" → 25000)
  static int? amountOf(String question) {
    final match = RegExp(r'(\d[\d,]*)\s*(만|천)\s*원?|(\d[\d,]*)\s*원')
        .firstMatch(question);
    if (match == null) return null;
    final number = int.tryParse(
      (match.group(1) ?? match.group(3))!.replaceAll(',', ''),
    );
    if (number == null || number <= 0) return null;
    return switch (match.group(2)) {
      '만' => number * 10000,
      '천' => number * 1000,
      _ => number,
    };
  }

  /// 질문에 든 가맹점·브랜드 이름 (예: "스타벅스", "투썸플레이스", "아웃백"). 없으면 null.
  /// 브랜드는 줄임말도 정식 이름으로 돌려준다 (예: "스벅" → "스타벅스").
  /// 업종 이름(예: "카페", "편의점")은 가맹점이 아니라 빼고 찾는다.
  static String? merchantOf(String question) {
    if (_brandOf(question) case (_, final name)) return name;
    final text = question.toUpperCase();
    for (final words in _keywords.values) {
      for (final word in words) {
        if (!_generic.contains(word) && text.contains(word.toUpperCase())) {
          return word;
        }
      }
    }
    return null;
  }

  /// 브랜드마다 혜택이 다른 업종인데 가맹점을 말하지 않았으면 되묻는 답변. 되물을 필요가 없으면 null.
  /// 브랜드를 고르면 질문의 업종 이름을 브랜드로 바꿔 다시 묻는다.
  static FollowUpQuestion? brandFollowUp(
    String question,
    SpendingCategory category,
  ) {
    // 브랜드나 가맹점(버튼에 없는 브랜드 포함)을 이미 말했으면 묻지 않는다.
    if (merchantOf(question) != null) return null;
    final text = question.toUpperCase();
    final candidates = _groups.where((g) => g.category == category);
    final group =
        candidates.where((g) => _mentions(text, g.words)).firstOrNull ??
        candidates.where((g) => g.fallback).firstOrNull;
    if (group == null) return null;
    final subject = group.subject;

    // 질문에 들어 있는 대상 이름(예: "편의점", "빵집", "편의·마트")을 브랜드로 바꾼다.
    final named = [
      ...group.words,
      subject,
      category.label,
    ].where(question.contains).firstOrNull;
    String withBrand(String brand) => named != null
        ? question.replaceFirst(named, brand)
        : '$brand $question';
    return FollowUpQuestion(
      message: group.ask,
      category: category,
      subject: subject,
      options: [
        for (final (:name, words: _) in group.brands)
          FollowUpOption(
            label: group.shortLabel ? name.replaceFirst(subject, '') : name,
            question: withBrand(name),
          ),
      ],
    );
  }
}
