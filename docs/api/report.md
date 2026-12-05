# 리포트 (REPORT-01 ~ 03)

> 공통 형식(응답 감싸기, 금액·날짜·enum 표기, 인증)은 [공통 약속](common.md)을 따릅니다. 예시 JSON은 `ApiResponse`의 `data` 부분만 적었습니다.
> 기준 디자인: Figma `05 Report UI` (REPORT-01 월간 요약, 02 놓친 혜택, 03 과거 비교)
> 상태: **월간 요약까지 서버 API가 있고 앱도 연동했습니다(백엔드 #419, 프론트 #424).** 아래 "구현된 API"가 실제 형식이고, "제안 API"의 `missed`, `gap`은 아직 없습니다. 앱은 두 값이 없으면 놓친 혜택·과거 비교 탭에 "준비 중" 안내를 보여 줍니다.

## 구현된 API (#419)

### `GET /api/reports/months`

```json
{ "months": ["2026-12", "2026-11", "2026-10"], "defaultMonth": "2026-11" }
```

- 전액 취소가 아닌 거래가 있는 달, 최근 달부터. **이번 달도 포함**합니다.
- `defaultMonth`: 처음 보여줄 달. 가장 최근의 지난달이고, 지난달이 없으면 이번 달, 거래가 없으면 `null`.

### `GET /api/reports?month=2026-11`

```json
{
  "month": "2026-11",
  "inProgress": false,
  "aggregatedAt": "2026-12-04T10:00:00",
  "dataStatus": { "partial": false, "totalCount": 42, "calculatedCount": 42, "unsupportedCardCount": 0,
                  "unidentifiedCount": 0, "noRuleCount": 0, "collectionIncomplete": false,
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

- `receivedBenefit`: 실제 사용한 카드 기준의 **예상** 혜택. 분석에서 뺀 카드의 거래도 넣습니다. 계산한 거래가 하나도 없으면 `null`이고, `0`은 확인된 0원입니다.
- `expectedBenefit`: 같은 소비를 다시 배분한 혜택. **아직 계산하지 않아 `null`** 입니다. 앱은 보조 금액과 달성률 도넛을 숨겨야 합니다.
- 계산할 수 있는 혜택 규칙이 없는 카드의 거래는 계산하지 않은 것으로 보고 `noRuleCount`에 셉니다. 그런 카드·업종의 `benefit`은 **`null`**이고(화면은 "계산할 수 없어요"), 규칙이 있는데 업종이나 실적이 맞지 않아 받지 못한 것은 `0`입니다. 판단은 카드 단위입니다.
- `bestCard`, `bestCategory`: 혜택이 없으면 `null`. `cards`, `categories`는 거래가 있는 것 전부이고 혜택, 사용액이 큰 순서입니다.
- `dataStatus.partial`: 진행 중인 달이거나, 수집 기간이 부족하거나, 계산하지 못한 거래가 있으면 `true`. 화면의 "42건 중 39건을 계산했어요"는 `calculatedCount`, `totalCount`로 만듭니다.
- `nextMonthAdjustments`: 계산 규칙이 정해지기 전이라 항상 빈 목록입니다.
- `missed`, `gap`은 **응답에 없습니다.** 앱은 두 값이 없을 때를 처리해야 합니다.
- 유효한 거래가 없는 달은 `data`가 `null`. `month`가 없거나 형식이 틀리거나 아직 오지 않은 달이면 400 `COMMON-400`.
- 보유카드는 **지금의** 활성 카드 기준입니다. 카드 상품을 알 수 없는 카드의 거래는 `unsupportedCardCount`로만 셉니다.

지난달까지의 실제 거래로 "받은 혜택", "놓친 혜택", "플랜대로 썼다면 더 받았을 혜택"을 보여 주는 화면입니다. 금액은 모두 카드 혜택 규칙으로 계산한 **추정값**이고, 카드사가 지급한 금액이 아닙니다.

## 앱 화면과 데이터

| 화면 | 보여주는 것 | 필요한 값 |
|---|---|---|
| 공통 | "11월 리포트", 달 칩(다른 달 고르기) | 리포트를 볼 수 있는 달 목록 |
| REPORT-01 월간 요약 | 그 달 받은 혜택, 예상 혜택 대비 달성률(도넛), 가장 잘 활용한 카드·업종, 카드별 혜택 막대, 다음 달에 반영할 내용, "12월 플랜 만들기/보기" | `summary` |
| REPORT-02 놓친 혜택 | 놓친 것으로 추정되는 혜택, "혜택 대상 8건 중 3건", 놓친 원인별 금액, 놓친 거래 목록 | `missed` |
| REPORT-03 과거 비교 | Benefit Gap(O − 비교 기준), 예상 개선율 도넛, 가입 후 3칸(기존 사용 방식·실제 사용 카드 기준·최적 배분 시) 또는 가입 전 2칸(실제 사용 카드 기준·최적 배분 시), 업종별 카드 변경 효과, 시뮬레이션 기준 | `gap` ([과거 비교 화면 규칙](#과거-비교-화면-규칙-report-03)) |

- 달성률 = 받은 혜택 ÷ 예상 혜택, 개선율 = Benefit Gap ÷ 기존 혜택. 앱이 계산합니다.
- "12월 플랜 만들기/보기"는 지난달 리포트에서만 보입니다. 이번 달 플랜이 없으면 새 달 예산 초안(`GET /api/plans/month-draft`)으로 예산 화면(ONB-06)을 열고, 있으면 월간 플랜 탭으로 갑니다. (리포트 API와 상관없음)

## 제안 API

> 달 목록과 `summary`는 위 "구현된 API"가 실제 형식입니다. 이 절에서는 아직 없는 `missed`, `gap`의 제안만 유효합니다.

### 리포트 달 목록 `GET /api/reports/months`

```json
{ "months": ["2026-11", "2026-10", "2026-09"] }
```

- 거래가 있는 **끝난 달**만, 최근 달부터. 이번 달은 아직 끝나지 않아 넣지 않는 것을 제안합니다.

### 월간 리포트 `GET /api/reports?month=2026-11`

```json
{
  "month": "2026-11",
  "summary": {
    "receivedBenefit": 29800,
    "expectedBenefit": 32400,
    "bestCard": { "cardId": 3, "benefit": 14200 },
    "bestCategory": { "category": "DINING", "benefit": 11800 },
    "cards": [
      { "cardId": 3, "benefit": 14200 },
      { "cardId": 4, "benefit": 9400 },
      { "cardId": 5, "benefit": 6200 }
    ],
    "nextMonthAdjustments": [
      { "category": "SHOPPING", "amount": -20000 },
      { "category": "TRANSPORT", "amount": 15000 }
    ]
  },
  "missed": {
    "total": 6200,
    "eligibleCount": 8,
    "missedCount": 3,
    "reasons": [
      { "reason": "OTHER_CARD", "amount": 3500 },
      { "reason": "LIMIT_REACHED", "amount": 1700 },
      { "reason": "PERFORMANCE_SHORT", "amount": 1000 }
    ],
    "transactions": [
      { "transactionId": 812, "merchantName": "아웃백", "category": "DINING", "approvedAt": "2026-11-17T19:30:00",
        "usedCardId": 3, "betterCardId": 4, "missedBenefit": 700 }
    ]
  },
  "gap": {
    "afterSignup": true,
    "solution": "OPTIMAL",
    "habitBenefit": 21600,
    "actualBenefit": 29800,
    "optimalBenefit": 32400,
    "changes": [
      { "category": "DINING", "kind": "SWITCH_CARD", "fromCardId": 4, "toCardId": 3, "otherCombinations": 0, "gain": 5800 },
      { "category": "CONVENIENCE_STORE", "kind": "SAME_CARD", "fromCardId": null, "toCardId": null, "otherCombinations": 0, "gain": 2100 }
    ]
  }
}
```

| 필드 | 뜻 |
|---|---|
| `summary.receivedBenefit` | 그 달 거래(취소 반영)로 계산한 혜택 합계. 거래 목록의 `benefitAmount` 합과 같은 기준 |
| `summary.expectedBenefit` | 그 달 플랜의 예상 혜택(`GET /api/plans`의 `expectedBenefit`, 마지막 버전). 플랜이 없었으면 `null` |
| `summary.bestCard`, `bestCategory` | 받은 혜택이 가장 큰 카드·업종. 혜택이 없었으면 `null` |
| `summary.cards` | 카드별 받은 혜택, 큰 순. `cardId`는 보유카드 ID(`GET /api/cards`) |
| `summary.nextMonthAdjustments` | 다음 달 예산에 반영할 업종별 증감(늘리면 양수). 예: 예산보다 많이 쓴 업종은 늘리고 남은 업종은 줄이기. 없으면 빈 목록 (계산 방법은 백엔드와 정할 것) |
| `missed.total` | 거래마다 "그 시점에 보유카드 중 혜택이 가장 큰 카드" − "실제 받은 혜택"을 더한 값 |
| `missed.eligibleCount`, `missedCount` | 어느 카드로든 혜택을 받을 수 있었던 거래 수, 그중 더 유리한 카드가 있었던 거래 수 |
| `missed.reasons` | 놓친 금액을 원인별로 나눈 것, 큰 순. `OTHER_CARD`(더 유리한 카드를 안 씀), `LIMIT_REACHED`(쓴 카드의 월 한도를 다 씀), `PERFORMANCE_SHORT`(쓴 카드의 전월 실적 미달) |
| `missed.transactions` | 놓친 거래, 놓친 금액이 큰 순 (최대 20건 제안) |
| `gap.afterSignup` | 가입한 달 이후의 리포트인지. `true`면 기존 사용 방식(B)과 비교하는 3칸, `false`면 실제 사용(A)과 비교하는 2칸 |
| `gap.solution` | `OPTIMAL`(최적해 확인) 또는 `FEASIBLE`(실행 가능한 해만). 화면의 "최대", "최적 배분 시/재배분 시"가 바뀜 |
| `gap.habitBenefit` | B: 같은 달의 같은 거래를 가입 전 카드 사용 방식대로 결제했을 때의 예상 혜택. 가입 전 리포트나 계산할 수 없으면 `null` |
| `gap.actualBenefit` | A: 실제로 쓴 카드 기준의 예상 혜택 (= `summary.receivedBenefit`). 계산할 수 없으면 `null` |
| `gap.optimalBenefit` | O: 같은 거래 금액·업종을 그 달 기준 최적 배분(CP-SAT)으로 나눴을 때의 예상 혜택 |
| `gap.changes` | 업종별 차액(가입 후 O − B, 가입 전 O − A)과 카드 전환. `kind`: `SWITCH_CARD`(가장 많이 옮긴 조합 `fromCardId → toCardId`, 그 밖의 조합 수 `otherCombinations`), `SAME_CARD`(같은 카드 · 한도 배분 조정), `MULTIPLE_CARDS`(카드 배분 변경). 줄어드는 업종은 음수 |

### 과거 비교 화면 규칙 (REPORT-03)

A = 실제 사용 카드 기준, B = 기존 사용 방식, O = 최적 배분 시. 비교 기준은 같은 달의 같은 거래이고, 세 값 모두 카드 혜택 규칙에 따른 예상 혜택입니다.
예: 12월 가입자는 11월 리포트까지 2칸(A·O)으로 보고, 1월이 되면 12월 리포트부터 3칸(B·A·O)으로 봅니다.

| 시안 영역 | 의미·데이터·문구 | 상태별 처리·동작 |
| --- | --- | --- |
| 상단 제목·서브 안내·금액 | 제목 "Benefit Gap", 아래 "기존 방식 대비 최대 예상 추가 혜택". 금액 = O − B (가입 전은 O − A). 예: 32,400원 − 21,600원 = +10,800원 | 최적해면 "최대"를 표시하고, 실행 가능한 해만 있으면 "기존 방식 대비 예상 추가 혜택". 비교 기준이 없으면 금액·개선율 숨김. O가 기준보다 작은 등 값이 비정상이면 "비교할 수 없어요" |
| 오른쪽 예상 개선율 | 라벨 "예상 개선율". 기준 > 0일 때 (O − 기준) ÷ 기준 × 100. 예: 50% | 기준이 없거나 0원이면 숨김. 100% 초과도 계산값 그대로 표시하고, 도넛은 가득 채움 |
| 카드 하단 칸 | 가입 후: 기존 사용 방식 B → 실제 사용 카드 기준 A → 최적 배분 시 O. 가입 전: A → O | 실행 가능한 해만 있으면 "재배분 시". A를 계산할 수 없으면 "계산 불가". 가입 후인데 B를 계산할 수 없으면 차액·개선율을 숨기고 A와 O 두 칸만 |
| 안내 문장 | 가입 전 리포트에만 "11월에 같은 소비를 카드루트 추천 방식으로 결제했다면, 혜택을 최대 10,800원 더 받을 수 있었어요." | 가입 후 리포트(3칸)에는 표시하지 않음. A − B도 따로 표시하지 않음 |
| 어떻게 달라지나요? | 업종별 차액(가입 후 O − B, 가입 전 O − A). 예: "음식·배달 / 같은 소비 금액 기준 / KB → 신한 / +5,800원" | 늘어나는 업종만 큰 순으로 보여줌(줄어드는 업종은 상세 화면에서 음수로 표시할 예정). 같은 카드면 "같은 카드 · 한도 배분 조정", 여러 카드면 "카드 배분 변경". 비교 기준을 계산할 수 없으면 목록 숨김 |
| 카드 전환 칩 | 그 업종에서 바뀐 거래 중 가장 많이 옮겨 간 카드 조합(바뀐 순결제액 합 기준) | 조합이 더 있으면 "외 N개 조합". 상세(기존·재배분 카드와 거래 수, 소비액·혜택 차이)는 추후 |
| 시뮬레이션 기준 | "거래 금액과 업종은 그대로 유지했어요" / "당시 사용할 수 있었던 카드의 계산 가능한 실적·한도를 반영했어요" / "원화로 비교하기 어려운 마일리지·라운지·바우처는 제외했어요" | 펼쳐서 분석 기간·계산 거래 수·기준 데이터 기간·적용한 규칙 범위를 보여주는 것은 추후 (API 값 필요) |

- **오류**: 형식이 틀리거나 아직 끝나지 않은 달이면 400 `COMMON-400`, 그 달 거래가 없으면 `data`를 `null`로 (앱은 "이 달에는 리포트를 만들 거래가 없어요.")
- **범위**: 분석 대상 카드(`cardScope=SELECTED`)의 거래만. 카드 상품과 매칭되지 않은 카드는 혜택을 계산할 수 없어 빼고, 그 사실을 안내 문구로 줄 수 있으면 좋습니다.
- **계산 기준**: 카드 추천(`/manual`)과 같은 혜택 계산기와 확인된 규칙(`READY_ONLY`)을 씁니다. 화면의 "시뮬레이션 기준" 문구(실제 거래금액·업종 그대로, 실적·월 한도와 정량화 가능한 혜택만, 마일리지·라운지·바우처 제외)와 맞춰 주세요.

## 앱 구현

- 저장소 `ReportRepository`(`fetchMonths`, `fetchReport`). 실제 모드는 `ApiReportRepository`(#424), 가짜 모드는 `FakeReportRepository`(Figma 예시 값)를 씁니다.
- 처음 여는 달은 `defaultMonth`, 달 칩에서는 `months` 전체(이번 달 포함)를 고를 수 있습니다.
- 카드 이름·이미지는 `cardId`로 보유카드 목록에서 찾고, 목록에 없는 카드는 뺍니다. 업종 이름은 앱의 11개 업종 이름을 씁니다. (Figma의 "외식"은 앱에서 "음식·배달")
- 혜택이 `null`이면 받은 혜택은 "계산할 수 없어요", 카드별 혜택은 "계산 불가"로 보여 줍니다. `expectedBenefit`이 `null`이면 예상 혜택과 달성률 도넛을, `nextMonthAdjustments`가 비면 "다음 달에 반영할 내용"을 숨깁니다.
- `inProgress`, `calculatedCount < totalCount`, `collectionIncomplete`이면 요약 위에 계산 범위 안내를 보여 줍니다.
- 리포트 화면을 아래로 당기면 달 목록과 리포트를 다시 받습니다.
- 과거 비교는 위 "과거 비교 화면 규칙"대로 만들어 두었고, 서버가 `gap`을 주기 전까지 실제 모드에서는 "준비 중" 안내, 가짜 모드에서는 가장 최근 달을 가입 후(3칸), 그 전 달을 가입 전(2칸)으로 보여 줍니다.

## 백엔드와 정할 것

| # | 질문 | 프론트 제안 |
|---|---|---|
| P1 | 리포트를 그때그때 계산할까요, 달이 끝나면 저장해 둘까요? | 끝난 달은 거래가 거의 바뀌지 않으니 처음 요청 때 계산해 저장, 늦게 들어온 거래가 있으면 다시 계산 |
| P2 | "놓친 혜택"의 비교 대상은 그 거래 시점의 보유카드 전체인가요, 분석 대상 카드만인가요? | 분석 대상 카드만 (플랜·추천과 같은 범위) |
| P3 | `nextMonthAdjustments`는 어떻게 정할까요? | 예산 대비 사용 차이가 큰 업종 2개, 1만 원 단위 |
| P4 | 과거 비교의 "최적"은 그 달 확정 예산 기준인가요, 실제 사용 금액 기준인가요? | 실제 사용 금액(업종별 합계)을 예산으로 넣어 CP-SAT으로 배분 |
| P5 | 기존 사용 방식(B)은 어떻게 계산할까요? 가입한 달은 가입 후 리포트로 볼까요? | 가입 전 거래에서 업종별로 쓰던 카드 비율을 같은 달의 같은 거래에 적용. 가입한 달부터 가입 후 리포트(3칸) |
