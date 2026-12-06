# 월간 리포트 API: 2026-12-05 명세

기존 `GET /api/reports/months`와 `GET /api/reports?month=yyyy-MM` 경로를 유지한다. 카드 동기화 및 분석 카드 선택 후 월 목록과 상세 캐시를 갱신한다. 12월 가입자가 11월 거래를 동기화하면 지난달이 `defaultMonth`이며, 과거 플랜은 필요 없다. 월 목록은 가입 월(KST) 직전 달부터 현재 달까지만 담는다.

상세 응답의 기존 `summary`는 유지하고 `comparison`, `missedBenefit`, `sourceSnapshotDate`를 추가한다. `sourceSnapshotDate`는 기존 카드 상품 원문 수집일 중 가장 오래된 날짜이며 현재 약관 버전이나 지급 확정일이 아니다. `summary.receivedBenefit`은 A(실제 사용 카드), `summary.expectedBenefit`은 그 달 플랜의 예상 혜택(`GET /api/plans`의 `expectedBenefit`, 마지막 버전)이고, 그 달에 플랜이 없으면 `null`이다. 재배분 혜택 O는 `comparison.reallocatedBenefit`이다. REPORT-02 `missedBenefit.amount`는 O−A다. REPORT-03의 `comparison.mode=PRE_JOIN`이면 `additionalBenefit` 및 업종별 차액은 O−A이며, `POST_JOIN`이고 B를 계산할 수 있으면 O−B다. 세 화면은 같은 상세 응답을 공유한다.

```json
{
  "summary": {"receivedBenefit": 200, "expectedBenefit": 1500,
    "nextMonthAdjustments": [], "nextMonthProposedBudget": null},
  "comparison": {
    "mode": "PRE_JOIN", "basis": "ACTUAL",
    "actualBenefit": 200, "habitBenefit": null,
    "reallocatedBenefit": 1500, "additionalBenefit": 1300,
    "improvementRate": null, "optimizationStatus": "FEASIBLE",
    "maximumProven": false, "cardBasis": "CURRENT_CONNECTED_CARDS",
    "categories": [{"category": "CAFE", "basisBenefit": 200,
      "reallocatedBenefit": 1500, "difference": 1300,
      "fromCardId": 1, "toCardId": 2}],
    "cardTransitions": [{"fromCardId": 1, "toCardId": 2,
      "transactionCount": 1, "spendAmount": 20000, "benefitDifference": 1300}],
    "note": "현재 연결된 카드 기준 시뮬레이션"
  },
  "missedBenefit": {"amount": 1300, "offsettingLoss": 0,
    "comparedTransactionCount": 1, "betterTransactionCount": 1,
    "reasons": [{"reason": "OTHER_CARD", "amount": 1300}], "transactions": [{
    "transactionId": 11, "approvedAt": "2026-11-17T09:00:00",
    "merchantName": "스타벅스",
    "category": "CAFE", "spendAmount": 20000,
    "actualCardId": 1, "reallocatedCardId": 2,
    "actualBenefit": 200, "reallocatedBenefit": 1500,
    "difference": 1300,
    "actualBenefitByRule": {}, "reallocatedBenefitByRule": {}
  }]}
}
```

`optimizationStatus=OPTIMAL`인 경우만 `maximumProven=true`다. `FEASIBLE`은 검산된 실행 가능 해이지만 최대 혜택이라고 부를 수 없다. 가입 전에는 Benefit Gap 및 개선율을 표시하지 않는다. 가입 후 B가 없으면 B 기반 차액과 개선율은 `null`이며 A·O만 표시한다. B가 0원이면 개선율은 `null`이다. 계산 불가 `null`을 0원으로 바꾸지 않는다.

과거 보유 카드 이력이 없으면 `cardBasis=CURRENT_CONNECTED_CARDS`를 현재 연결된 카드 기준 시뮬레이션으로 표시한다. 전월실적 조건이 있으나 직전 월 수집 범위가 부족하면 비교 금액을 숨기고 `comparison.note`를 표시한다. `dataStatus.partial`, `collectedFrom`, `collectedThrough`도 표시한다. 진행 중인 달은 월말 대신 현재 날짜까지 모든 카드사 계정의 수집이 끝났으면 `collectionState=COMPLETE`로 판정한다. 마지막 수집일이 오늘보다 이르면 `PARTIAL`이다. 전월실적을 모르는 카드의 거래는 계산 건수와 A 혜택 합계에서 빼고, 확인 가능한 다른 카드의 A 합계와 카드·업종 내역은 부분 집계로 제공한다. 이때 O/B 차액과 원인별 금액은 숨기며 `comparison.actualBenefit`은 확인 가능한 A 부분 합계다. 분석 제외 카드 거래는 실제 카드에 고정한다. 리포트 조회는 플랜을 만들거나 변경하지 않는다. `summary.nextMonthAdjustments`는 최근 완료 월의 직전 3개월과 해당 월을 포함한 3개월의 업종별 소비 비중을 같은 새 달 기본 예산에 적용한 차액이다. 수집 범위가 부족하거나 새 달 플랜이 이미 있으면 빈 목록이다.

카드사가 확정 지급한 혜택이 아닌 현재 승인 규칙으로 산출한 추정액이다. `missedBenefit.transactions`의 음수 차액은 월 한도 재배분 때문에 생길 수 있으며 합계 O−A에 포함한다.

## 현재 연결 범위

REPORT-02의 `reasons`는 양의 거래별 차액을 대표 원인 한 가지에 배정한다. 실제 카드에서 전월실적 차단이 기록되면 `PERFORMANCE_SHORT`, 다음으로 한도 차감이 기록되면 `LIMIT_REACHED`, 다음으로 다른 카드로 이동한 거래는 `OTHER_CARD`, 나머지는 `UNKNOWN`이다. 복수 실적 구간 규칙이 모두 실적에 막힌 경우와 확인된 월·공유 한도 차감(일부 차감 포함)만 진단 플래그로 표시한다. 여러 원인이 섞였거나 근거가 모호하면 `UNKNOWN`으로 둔다. `comparedTransactionCount`는 비교한 거래 수 N, `betterTransactionCount`는 혜택이 늘어난 거래 수 K다. 비교할 수 없으면 둘 다 `null`이다. `reasons` 합계는 양의 거래별 차액 합계이고, `offsettingLoss`를 빼면 `amount`와 일치한다. `missedBenefit.transactions`에는 거래별 실제·재배분 혜택과 적용 규칙 ID별 금액이 담긴다.

REPORT-01의 `summary.nextMonthAdjustments`는 표시용 차액이다. 같은 응답의 `summary.nextMonthProposedBudget`는 `POST /api/plans`의 `budget` 형식과 동일한 전체 업종 제안액이다. 새 달 플랜 화면은 기존 기본 초안을 유지하거나 리포트 제안을 선택할 수 있고, 적용 후에도 업종·총액을 수정할 수 있다. 선택 없이 자동으로 제안을 적용하지 않는다. 프론트 Flutter 실행 도구가 없는 환경에서는 위젯 테스트를 실행할 수 없으므로 배포 전에 앱 테스트가 필요하다.

## 로컬 확인

JDK 21과 Docker MySQL(Testcontainers)을 켜고 `cd backend && ./gradlew test --tests 'com.richreach.report.ReportApiTest' --tests 'com.richreach.report.service.ReportInputLoaderTest' --tests 'com.richreach.report.service.ReportComparisonAssemblerTest' --tests 'com.richreach.report.service.ReportBudgetAdjustmentServiceTest'`를 실행한다. 기존 플랜·수동 추천 회귀 테스트도 함께 확인한다. 앱은 Flutter SDK가 준비된 환경에서 `cd frontend && flutter analyze && flutter test test/features/report/report_screen_test.dart`를 실행한다. 현재 개발 PC에는 Flutter SDK가 없어 앱 테스트는 실행하지 못했다.

## 앱 표시 기준 (프론트 #430)

서버 응답 형식은 위와 같고, 화면은 Figma `05 Report UI`를 따른다. 위 본문과 다른 부분은 아래와 같다.

- REPORT-01: 예상 혜택 달성률 도넛 = A ÷ 플랜 예상 혜택(`receivedBenefit ÷ expectedBenefit`). 그 달 플랜이 없어 `expectedBenefit`이 `null`이면 숨긴다. 재배분 혜택(O)은 `comparison.reallocatedBenefit`이다.
- REPORT-03: 가입 전(`PRE_JOIN`)도 제목 "Benefit Gap", "기존 방식 대비 (최대) 예상 추가 혜택", 예상 개선율 도넛을 보여 준다. 가입 전에는 실제 사용(A)이 기존 방식이라 개선율은 앱이 (O − A) ÷ A로 계산한다(`improvementRate`가 오면 그 값을 쓴다).
- REPORT-03 시뮬레이션 기준은 Figma 세 줄 그대로이고, `cardBasis`·`sourceSnapshotDate` 줄은 넣지 않는다. `comparison.note`는 비교 금액을 숨길 때만 보여 준다.
- 디자인이 없어 숨긴 것: 카드 전환 상세(`cardTransitions`), 카드별 혜택·놓친 거래 전체 시트, 거래 상세 시트(`...BenefitByRule`), 예산 화면의 리포트 예산 제안(`nextMonthProposedBudget`). 카드별 혜택과 놓친 거래는 목록에 모두 보여 준다.
- 계산 범위(`inProgress`, `calculatedCount < totalCount`, `collectionState=FAILED`, `collectionIncomplete`·`collectedFrom`)는 요약 위 안내 한 상자로 보여 준다.
