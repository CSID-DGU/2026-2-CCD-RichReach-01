# 리포트 (REPORT-01 ~ 03)

> 공통 형식(응답 감싸기, 금액·날짜·enum 표기, 인증)은 [공통 약속](common.md)을 따릅니다. 예시 JSON은 `ApiResponse`의 `data` 부분만 적었습니다.
> 기준 디자인: Figma `05 Report UI` (REPORT-01 월간 요약, 02 놓친 혜택, 03 과거 비교)
> 상태: **세 화면 모두 서버 API가 있고 앱도 연동했습니다.** (백엔드 #419·2026-12-05 명세·#470, 프론트 #424·#430·#472)

지난달까지의 실제 거래로 "받은 혜택", "놓친 혜택", "플랜대로 썼다면 더 받았을 혜택"을 보여 주는 화면입니다. 금액은 모두 카드 혜택 규칙으로 계산한 **추정값**이고, 카드사가 지급한 금액이 아닙니다.

세 화면은 같은 상세 응답(`GET /api/reports?month=`) 하나를 나눠 씁니다. 리포트 조회는 플랜을 만들거나 바꾸지 않습니다.

| 화면 | 보여주는 것 | 쓰는 값 |
|---|---|---|
| 공통 | "11월 리포트", 달 칩(다른 달 고르기) | `GET /api/reports/months` |
| REPORT-01 월간 요약 | 그 달 받은 혜택, 예상 혜택 대비 달성률(도넛), 가장 잘 활용한 카드·업종, 카드별 혜택 막대, 다음 달에 반영할 내용, "12월 플랜 만들기/보기" | `summary`, `dataStatus` |
| REPORT-02 놓친 혜택 | 놓친 것으로 추정되는 혜택, "혜택 대상 N건 중 K건", 놓친 원인별 금액, 놓친 거래 목록 | `missedBenefit` |
| REPORT-03 과거 비교 | Benefit Gap, 예상 개선율 도넛, 가입 후 3칸(기존 사용 방식·실제 사용 카드 기준·최적 배분 시) 또는 가입 전 2칸, 업종별 카드 변경 효과, 시뮬레이션 기준 | `comparison` |

**혜택 세 가지**

| 기호 | 뜻 | 필드 |
|---|---|---|
| A | 실제로 쓴 카드 기준 혜택 | `summary.receivedBenefit`, `comparison.actualBenefit` |
| B | 가입 전에 쓰던 방식(업종별로 가장 많이 쓴 카드)을 그 달 거래에 적용한 혜택 | `comparison.habitBenefit` |
| O | 같은 거래를 카드에 다시 배분했을 때의 혜택 | `comparison.reallocatedBenefit` |

## 리포트 달 목록

### `GET /api/reports/months`

```json
{ "months": ["2026-12", "2026-11", "2026-10"], "defaultMonth": "2026-11" }
```

- 전액 취소가 아닌 거래가 있는 달, 최근 달부터. **이번 달도 포함**합니다. 가입 월(KST) 직전 달부터만 보여 줍니다. (12월 가입이면 11월, 12월)
- `defaultMonth`: 처음 보여줄 달. 가장 최근의 지난달이고, 지난달이 없으면 이번 달, 거래가 없으면 `null`.
- 카드 동기화와 분석 카드 선택 뒤에는 달 목록과 상세 캐시를 갱신합니다. 12월 가입자가 11월 거래를 동기화하면 지난달이 `defaultMonth`이고, 과거 플랜은 필요 없습니다.

## 월간 리포트

### `GET /api/reports?month=2026-11`

응답은 `month`, `inProgress`, `aggregatedAt`, `dataStatus`, `summary`, `comparison`, `missedBenefit`, `sourceSnapshotDate`로 이루어집니다. 아래에서 부분별로 설명합니다.

- 유효한 거래가 없는 달은 `data`가 `null`입니다. 달 목록에 없는 달, 즉 **가입 월(KST) 직전 달보다 이전 달**도 거래가 있어도 `null`입니다. (12월 가입자가 10월을 요청하면 `null`, 11월·12월은 그대로)
- `month`가 없거나 형식이 틀리거나 아직 오지 않은 달이면 400 `COMMON-400`.
- `sourceSnapshotDate`: 카드 상품 원문 수집일 중 가장 오래된 날짜. 현재 약관 버전이나 지급 확정일이 아닙니다.
- 보유카드는 **지금의** 활성 카드 기준입니다. 분석에서 뺀 카드의 거래는 실제 카드에 고정합니다.

### 요약과 계산 범위 (`summary`, `dataStatus`)

```json
{
  "month": "2026-11",
  "inProgress": false,
  "aggregatedAt": "2026-12-04T10:00:00",
  "dataStatus": { "partial": false, "totalCount": 42, "calculatedCount": 42, "unsupportedCardCount": 0,
                  "unidentifiedCount": 0, "unidentifiedAmount": 0, "unidentifiedEstimatedBenefit": null,
                  "noRuleCount": 0, "collectionIncomplete": false,
                  "collectedFrom": "2026-09-01" },
  "confirmedOnly": true,
  "summary": {
    "receivedBenefit": 29800,
    "expectedBenefit": null,
    "bestCard": { "cardId": 3, "spendAmount": 410000, "transactionCount": 20, "benefit": 14200 },
    "bestCategory": { "category": "DINING", "spendAmount": 230000, "transactionCount": 14, "benefit": 11800 },
    "cards": [],
    "categories": [],
    "nextMonthAdjustments": []
  }
}
```

**받은 혜택과 예상 혜택**

- `receivedBenefit`: 실제 사용한 카드 기준의 **예상** 혜택. 분석에서 뺀 카드의 거래도 넣습니다. 계산한 거래가 하나도 없으면 `null`이고, `0`은 확인된 0원입니다.
- `expectedBenefit`: 그 달 플랜의 예상 혜택(`GET /api/plans`의 `expectedBenefit`, 마지막 버전). 그 달에 플랜이 없었으면 `null`이고, 이때 앱은 보조 금액과 달성률 도넛을 숨깁니다. 같은 소비를 다시 배분한 혜택은 `comparison.reallocatedBenefit`입니다.
- `bestCard`, `bestCategory`: 혜택이 없으면 `null`. `cards`, `categories`는 거래가 있는 것 전부이고 혜택, 사용액이 큰 순서입니다.
- `nextMonthAdjustments`: 최근 완료 월의 직전 3개월과, 해당 월을 포함한 3개월의 업종별 소비 비중을 같은 새 달 기본 예산에 적용한 차액(표시용). 수집 범위가 부족하거나 새 달 플랜이 이미 있으면 빈 목록입니다.
- `nextMonthProposedBudget`: `POST /api/plans`의 `budget`과 같은 형식의 전체 업종 제안액. 자동으로 적용하지 않습니다.

**계산하지 못한 거래**

- 계산할 수 있는 혜택 규칙이 없는 카드의 거래는 계산하지 않은 것으로 보고 `noRuleCount`에 셉니다. 그런 카드·업종의 `benefit`은 **`null`**이고(화면은 "계산할 수 없어요"), 규칙이 있는데 업종이나 실적이 맞지 않아 받지 못한 것은 `0`입니다. 판단은 카드 단위입니다.
- 가맹점을 확인하지 못한 거래(기타 업종으로 남은 거래)는 혜택을 계산하지 않고 `unidentifiedCount`(건수), `unidentifiedAmount`(순사용액 합계, 원)에 셉니다. 이 거래는 **비교(재배분 혜택, 놓친 혜택, 업종별 비교)에서도 빠집니다.** 확인한 거래가 하나라도 있으면 그 거래만으로 비교가 나오므로, 화면에 "가맹점을 확인하지 못한 N건(M원)은 제외했어요" 같은 안내를 함께 보여 주세요. 확인한 거래가 하나도 없으면 비교는 계산 불가(`null`)입니다. 비교는 이 밖에도 수집 기간이 그 달을 채우고, 전월 실적을 알고, 규칙이 있는 카드의 거래일 때만 나옵니다.
- 카드 상품을 알 수 없는 카드의 거래는 `unsupportedCardCount`로만 셉니다.
- 전월실적을 모르는 카드의 거래는 계산 건수와 A 합계에서 뺍니다. 그 카드의 혜택은 `null`이고, 계산할 수 있는 다른 카드의 합계와 카드·업종 내역은 부분 합계로 내려옵니다.

**수집 상태**

- `dataStatus.partial`: 진행 중인 달이거나, 수집 기간이 부족하거나, 계산하지 못한 거래가 있으면 `true`. 화면의 "42건 중 39건을 계산했어요"는 `calculatedCount`, `totalCount`로 만듭니다.
- `collectedFrom`, `collectedThrough`: 활성 카드사 전체가 공통으로 수집을 마친 기간. `collectedThrough`는 확인되지 않으면 `null`입니다.
- `collectionState`: 진행 중인 달은 월말 대신 오늘까지 모든 카드사의 수집이 끝났으면 `COMPLETE`, 마지막 수집일이 오늘보다 이르면 `PARTIAL`입니다. 진행 중인 달의 `partial`은 계속 `true`입니다.

**미확인 거래의 기본 적립 추정 (#470)**

- 카드의 "전 가맹점 기본 적립"(예: 이지캐시백 0.2%, IBK 기본 1.5%)은 가맹점과 상관없이 받는 혜택이라, 미확인 거래가 받았을 몫을 **별도로 추정**해서 내려 줍니다. `dataStatus.unidentifiedEstimatedBenefit`은 전체 합계, `summary.cards[].estimatedBenefit`은 카드별 값이고, 추정할 수 없으면 `null`입니다.
  - 이 값은 `receivedBenefit`, 카드의 `benefit`, 비교에 **더해지지 않습니다.** 앱은 "미확인 거래 기본 적립 약 N원(추정)"처럼 따로 보여 주세요. 카드의 `benefit`이 `null`(거래가 전부 미확인)이고 `estimatedBenefit`이 있으면 "계산 불가" 대신 "약 N원(추정)"으로 보여 줄 수 있습니다.
  - 적립에서 제외되는 거래(세금, 공과금, 상품권 등)가 미확인 거래에 섞여 있을 수 있어서 **실제보다 클 수 있습니다.** 그래서 "추정"입니다.
  - `dataStatus.collectionIncomplete`인 달(카드사 거래를 일부만 수집한 달)은 **수집된 거래 기준의 추정**입니다. 빠진 확인 거래가 이미 쓴 월·공유 한도를 모르기 때문에 남은 한도가 실제보다 클 수 있고, 빠진 미확인 거래는 추정을 낮춥니다. 두 방향이 섞여서 방향을 알 수 없는 값입니다. 필요하면 앱이 이런 달의 추정 표시를 줄이거나 생략할 수 있습니다.
  - `dataStatus.unidentifiedEstimatedBenefit`은 추정에 쓸 수 있는 규칙이 있는 카드의 추정만 합한 값이고, `dataStatus.unidentifiedAmount`는 **모든** 미확인 거래의 금액 합계입니다. 두 값은 대상이 달라서 직접 비교하거나 "금액 × 비율"로 맞춰 보면 안 됩니다.
  - 추정에는 승인된 규칙 중 전 가맹점·기본(BASE)·비율 혜택만 씁니다. 가맹점·결제수단이 지정된 규칙, 우대·추가 혜택, 일 한도·횟수 한도가 있는 규칙, 전월 실적 조건을 채우지 못한(또는 전월 실적을 모르는) 규칙은 쓰지 않습니다. 월 한도와 공유 한도는 확인된 거래가 이미 쓴 만큼 뺀 남은 한도까지만 씁니다.

### 비교와 놓친 혜택 (`comparison`, `missedBenefit`)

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

**차액의 기준**

| 값 | 계산 |
|---|---|
| `missedBenefit.amount` (REPORT-02) | O − A |
| `comparison.additionalBenefit`과 업종별 차액, `mode=PRE_JOIN` (가입 전) | O − A |
| 같은 값, `mode=POST_JOIN`이고 B를 계산할 수 있을 때 (가입 후) | O − B |

- `optimizationStatus=OPTIMAL`일 때만 `maximumProven=true`입니다. `FEASIBLE`은 검산된 실행 가능한 결과이지만 최대 혜택이라고 부를 수 없습니다.
- 가입 후인데 B가 없으면 B 기준 차액과 개선율은 `null`이고 A·O만 보여 줍니다. B가 0원이면 개선율은 `null`입니다.
- **계산 불가 `null`을 0원으로 바꾸지 않습니다.**
- 과거 보유 카드 이력이 없으면 `cardBasis=CURRENT_CONNECTED_CARDS`(현재 연결된 카드 기준 시뮬레이션)입니다.
- 전월실적 조건이 있는데 직전 달 수집 범위가 부족하면 비교 금액을 숨기고 `comparison.note`를 보여 줍니다. 이때 O/B 차액과 원인별 금액은 `null` 또는 빈 목록이고, `comparison.actualBenefit`에는 확인 가능한 A 부분 합계가 있을 수 있으므로 이 값만으로 O와의 차액을 계산하면 안 됩니다.

**놓친 혜택 (`missedBenefit`)**

- `comparedTransactionCount`(N)는 비교한 거래 수, `betterTransactionCount`(K)는 혜택이 늘어난 거래 수입니다. 비교할 수 없으면 둘 다 `null`입니다.
- `reasons`는 양의 거래별 차액을 대표 원인 한 가지에 배정합니다. 순서대로 판단합니다.

  | 순서 | `reason` | 조건 |
  |---|---|---|
  | 1 | `PERFORMANCE_SHORT` | 실제 카드에서 전월실적 차단이 기록됨 |
  | 2 | `LIMIT_REACHED` | 한도 차감이 기록됨 |
  | 3 | `OTHER_CARD` | 다른 카드로 옮긴 거래 |
  | 4 | `UNKNOWN` | 나머지. 여러 원인이 섞였거나 근거가 모호한 경우 포함 |

  - 복수 실적 구간 규칙이 모두 실적에 막힌 경우와, 확인된 월·공유 한도 차감(일부 차감 포함)만 진단 플래그로 표시합니다.
- `reasons` 합계는 양의 거래별 차액 합계이고, 여기서 `offsettingLoss`를 빼면 `amount`와 같습니다.
- `transactions`에는 거래별 실제·재배분 혜택과 적용 규칙 ID별 금액이 담깁니다. 음수 차액은 월 한도 재배분 때문에 생길 수 있고 합계(O − A)에 포함합니다.

## 앱 표시 기준

서버 응답은 위와 같고, 화면은 Figma `05 Report UI`를 따릅니다. (프론트 #430, #472)

**화면별**

- REPORT-01: 예상 혜택 달성률 도넛 = A ÷ 플랜 예상 혜택(`receivedBenefit ÷ expectedBenefit`). 그 달 플랜이 없어 `expectedBenefit`이 `null`이면 숨긴다. 재배분 혜택(O)은 `comparison.reallocatedBenefit`이다.
- REPORT-03: 가입 전(`PRE_JOIN`)도 제목 "Benefit Gap", "기존 방식 대비 (최대) 예상 추가 혜택", 예상 개선율 도넛을 보여 준다. 가입 전에는 실제 사용(A)이 기존 방식이라 개선율은 앱이 (O − A) ÷ A로 계산한다(`improvementRate`가 오면 그 값을 쓴다).
- REPORT-03 시뮬레이션 기준은 Figma 세 줄 그대로이고, `cardBasis`·`sourceSnapshotDate` 줄은 넣지 않는다. `comparison.note`는 비교 금액을 숨길 때만 보여 준다.
- 디자인이 없어 숨긴 것: 카드 전환 상세(`cardTransitions`), 카드별 혜택·놓친 거래 전체 시트, 거래 상세 시트(`...BenefitByRule`), 예산 화면의 리포트 예산 제안(`nextMonthProposedBudget`). 카드별 혜택과 놓친 거래는 목록에 모두 보여 준다.
- 계산 범위(`inProgress`, `calculatedCount < totalCount`, `collectionState=FAILED`, `collectionIncomplete`·`collectedFrom`)는 요약 위 안내 한 상자로 보여 준다.
- 미확인 거래 추정(#472): 카드의 `benefit`이 `null`이고 `estimatedBenefit`이 있으면 "약 N원"으로 보여 줍니다. 수집이 덜 됐거나(`collectionIncomplete`) 실패한(`collectionState=FAILED`) 달은 추정을 보여 주지 않습니다.
- "12월 플랜 만들기/보기"는 지난달 리포트에서만 보입니다. 이번 달 플랜이 없으면 새 달 예산 초안(`GET /api/plans/month-draft`)으로 예산 화면(ONB-06)을 열고, 있으면 월간 플랜 탭으로 갑니다.

**앱 구현**

- 저장소 `ReportRepository`(`fetchMonths`, `fetchReport`). 실제 모드는 `ApiReportRepository`(#424), 가짜 모드는 `FakeReportRepository`(Figma 예시 값)를 씁니다.
- 처음 여는 달은 `defaultMonth`, 달 칩에서는 `months` 전체(이번 달 포함)를 고를 수 있습니다.
- 카드 이름·이미지는 `cardId`로 보유카드 목록에서 찾고, 목록에 없는 카드는 뺍니다. 업종 이름은 앱의 11개 업종 이름을 씁니다. (Figma의 "외식"은 앱에서 "음식·배달")
- 혜택이 `null`이면 받은 혜택은 "계산할 수 없어요", 카드별 혜택은 "계산 불가"로 보여 줍니다. `expectedBenefit`이 `null`이면 예상 혜택과 달성률 도넛을, `nextMonthAdjustments`가 비면 "다음 달에 반영할 내용"을 숨깁니다.
- `inProgress`, `calculatedCount < totalCount`, `collectionIncomplete`이면 요약 위에 계산 범위 안내를 보여 줍니다.
- 리포트 화면을 아래로 당기면 달 목록과 리포트를 다시 받습니다. 거래내역 동기화("지금 동기화", "다시 불러오기")가 끝나도 다시 받습니다.

## 테스트

- 백엔드: JDK 21과 Docker MySQL(Testcontainers)을 켜고 `backend`에서 실행합니다.

  ```bash
  ./gradlew test --tests 'com.richreach.report.ReportApiTest' --tests 'com.richreach.report.service.ReportInputLoaderTest' --tests 'com.richreach.report.service.ReportComparisonAssemblerTest' --tests 'com.richreach.report.service.ReportBudgetAdjustmentServiceTest'
  ```

- 앱: `frontend`에서 `flutter analyze`, `flutter test test/features/report`

## 지난 기록

- [리포트 API 제안](archive/report-draft.md): 구현 전에 프론트가 제안한 `missed`, `gap` 형식과 질문 P1~P5
- [O·B 계산 연결 메모](archive/report-ob-integration.md): 재배분(O)·기존 방식(B) 계산기를 붙일 때의 백엔드 메모
- [후속 수정 메모](archive/report-postmerge-frontend.md): `collectedThrough`, N·K 추가 때 프론트 확인 사항
