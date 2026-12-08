/// 숫자에 세 자리마다 쉼표를 넣는다. (예: 2480000 → 2,480,000)
String formatNumber(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer(value < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// 원 단위 금액 표시. (예: 2480000 → 2,480,000원)
String formatWon(int amount) => '${formatNumber(amount)}원';

/// 카드 혜택 단위를 원화와 포인트로 구분한다. 서로 다른 단위가 섞이면 총액을 표시하지 않는다.
String formatBenefit(int amount, String? unit) => switch (unit) {
  'POINT' => '${formatNumber(amount)}P',
  'MIXED' => '원·포인트 혼합',
  _ => formatWon(amount),
};

/// 늘거나 준 금액 표시. 0보다 크면 "+"를 붙인다. (예: 800 → +800원, -20000 → -20,000원)
String formatSignedWon(int amount) =>
    '${amount > 0 ? '+' : ''}${formatWon(amount)}';
