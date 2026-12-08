import 'card_company.dart';

/// 거래 업종. 디자인에 보이는 6개이며, 세분화 여부는 API 문서(docs/api) Q5 답변 후 확정한다.
enum SpendingCategory {
  /// 음식점, 배달앱
  dining('DINING', '음식·배달'),

  /// 카페, 베이커리
  cafe('CAFE', '카페'),

  /// 편의점, 슈퍼마켓, 대형마트, 식료품
  convenienceStore('CONVENIENCE_STORE', '편의·마트'),

  /// 온라인쇼핑, 백화점, 아울렛, 의류·잡화
  shopping('SHOPPING', '쇼핑'),

  /// 버스, 지하철, 택시, 철도, 시외교통
  transport('TRANSPORT', '교통'),

  /// 주유, 전기·수소차 충전, 자동차 관련
  fuelVehicle('FUEL_VEHICLE', '주유·차량'),

  /// 병원, 약국, 안경, 뷰티, 반려동물
  lifeHealth('LIFE_HEALTH', '생활·건강'),

  /// 통신, 공과금, 관리비, 구독, 보험
  telecomSubscription('TELECOM_SUBSCRIPTION', '정기결제'),

  /// 영화, 공연, 레저, 여행, 숙박, 항공
  cultureTravel('CULTURE_TRAVEL', '문화·여행'),

  /// 학원, 교육, 서점, 도서
  education('EDUCATION', '교육·도서'),

  /// 위에 없는 업종과 분류하지 못한 거래
  etc('ETC', '기타');

  const SpendingCategory(this.code, this.label);

  final String code;
  final String label;
}

/// 거래내역 조회 기간.
enum TransactionPeriod {
  oneMonth('1M', '1개월', 1),
  threeMonths('3M', '3개월', 3),
  sixMonths('6M', '6개월', 6);

  const TransactionPeriod(this.code, this.label, this.months);

  final String code;
  final String label;
  final int months;
}

/// 거래 한 건.
class Transaction {
  const Transaction({
    required this.merchantName,
    required this.category,
    required this.company,
    required this.cardName,
    required this.amount,
    required this.approvedAt,
  });

  final String merchantName;
  final SpendingCategory category;
  final CardCompany company;

  /// 결제한 카드 이름 (예: "신한 Deep Dream")
  final String cardName;

  /// 원 단위 금액
  final int amount;
  final DateTime approvedAt;
}

/// 카드사별 거래 건수.
class CompanyTransactionCount {
  const CompanyTransactionCount({required this.company, required this.count});

  final CardCompany company;
  final int count;
}

/// 조회 기간의 거래내역 요약 (API 문서(docs/api)의 ONB-05 응답 형식).
class TransactionSummary {
  const TransactionSummary({
    required this.startDate,
    required this.endDate,
    required this.totalCount,
    required this.totalAmount,
    required this.connectedCardCount,
    required this.byCompany,
    required this.recentTransactions,
  });

  final DateTime startDate;
  final DateTime endDate;
  final int totalCount;

  /// 원 단위 총액
  final int totalAmount;
  final int connectedCardCount;

  final List<CompanyTransactionCount> byCompany;
  final List<Transaction> recentTransactions;

  /// 조회 기간에 거래가 한 건도 없음 (ONB-05A)
  bool get isEmpty => totalCount == 0;
}
