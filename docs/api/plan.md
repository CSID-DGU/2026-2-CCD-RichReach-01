# 월간 플랜 (PLAN-01 ~ 03)

> 공통 형식(응답 감싸기, 금액·날짜·enum 표기, 인증)은 [공통 약속](common.md)을 따릅니다. 예시 JSON은 `ApiResponse`의 `data` 부분만 적었고, 필드의 최종 기준은 [API 명세](openapi.json)와 백엔드 코드입니다.

이번 달 플랜 조회, 플랜 변경 안내·자동 재계산, 소비예산 수정, 카드별·업종별 상세, 새 달 예산 초안입니다. 플랜을 처음 만드는 흐름은 [온보딩](onboarding.md), 예산 대화는 [월 예산 챗봇](plan-chat.md)에 있습니다.

## PLAN-01 월간 플랜

앱이 화면을 채우는 방법입니다.

- 이번 달 사용 금액·사용률: 거래 요약의 월 조회(`GET /api/transactions/summary?month=`, 백엔드 #231)로 채웁니다. 플랜과 같은 달을 조회하고, 합계는 `totalAmount`(분석 대상으로 고른 카드의 합), 카드별 금액은 `cards[].amount`를 `cardId`로 맞춥니다. (프론트 #237)
- 플랜 변경 안내: `GET /api/plans/{planId}/changes`에서 확인하지 않은 가장 최근 변경을 안내 띠·변경 내용 시트로 보여주고, 시트의 확인 버튼은 `PATCH /api/plans/changes/{changeId}/confirm` (#271, 프론트 #295)
- 소비예산 수정: `PUT /api/plans/budget` → 작업 상태 폴링(1.5초) → 완료되면 플랜 다시 조회 (#272, 프론트 #295). 업종별 예산은 **확정 예산(`confirmedBudget`, 예정지출 반영 전)의 업종별 비율**대로 천 원 단위로 나눕니다(최대 나머지 방식, 프론트 #322). 카드·업종별 목표 금액에는 예정지출이 더해져 있을 수 있어, 그 비율로 보내면 서버가 예정지출을 한 번 더 얹습니다(#302). `confirmedBudget`이 없는 응답이면 목표 금액 비율을 씁니다. (프론트 #316) 실패하면 서버 이유(`failureReason`)나 오류 안내를 보여주고 이전 플랜을 그대로 둡니다.
- 서버 자동 재계산 중(`recalculationJobId`가 있음)이면 앱은 지금 플랜을 보여주면서 작업이 끝날 때까지 기다렸다가 플랜을 다시 불러옵니다. (프론트 #295)
- 카드별 목표 사용금액에서 분석에서 뺀 카드(`GET /api/cards`의 `selected=false`)는 "분석 제외" 태그와 이번 달 사용 금액만 보여주고 목록 맨 아래에 둡니다. 서버 재계산은 분석에서 뺀 카드도 이번 달에 쓴 금액이 있으면 쓴 금액만큼 목표로 남깁니다. (프론트 #378)

| 화면 요소 | 필요한 데이터 | API | 상태 |
|---|---|---|---|
| 월 이동 (◀ 2026년 11월 ▶) | 그 달의 플랜 유무 | `GET /api/plans?month=` (없으면 404 `PLAN-001` → "플랜이 없어요" 안내) | ✅ 있음 |
| 새 달 플랜 만들기 (이번 달 플랜이 없을 때) | 이번 달 예산 초안 | `GET /api/plans/month-draft` → 고친 뒤 `POST /api/plans` (아래 "새 달 예산 초안" 참고) | ✅ 연동 (프론트 #329). 지난달 예산을 이어 쓰면 시작 화면이 ONB-06을 초안으로 채워 열고, ONB-07A·07B를 거쳐 월간 플랜으로 감 |
| 이번 달 계획: 소비예산 | 사용자가 확정한 그 달 예산 총액 | `confirmedBudget.total` (예정지출 반영 전, 없으면 `cardTargets`의 `targetAmount` 합) | ✅ 있음 (#302, 프론트 #316) |
| 이번 달 계획: 예상 혜택 | 예상 혜택 | `expectedBenefit` | ✅ 있음 |
| 이번 달 계획: 현재 사용·사용률(도넛) | **이번 달 1일~오늘** 분석 대상 카드의 사용 금액 | 거래 요약의 월 조회 (`month=2026-11`) → `totalAmount` | ✅ 있음 (#231, Q15) |
| 카드별 목표 사용금액 | 카드별 목표 금액 | `cardTargets` | ✅ 있음 |
| 카드별 사용 금액·남은 금액 (`238,000 / 350,000원`) | 카드별 이번 달 사용 금액 | 거래 요약의 월 조회 → `cards[].amount` | ✅ 있음 (#231, Q15) |
| 업종별 권장 사용 (11개 탭, 카드 순위) | 업종별 카드 배분 | `GET /api/plans/{planId}/categories` | ✅ 있음 |
| 플랜 변경 안내 ("○○ 플랜이 변경됐어요") | 플랜 변경 내역 | `GET /api/plans/{planId}/changes` (#271) | ✅ 연동 (#295) |
| 소비예산 수정 (연필) | 예산 변경 후 플랜 다시 만들기 | `PUT /api/plans/budget` (#272) | ✅ 연동 (#295) |

**업종별 사용계획** `GET /api/plans/{planId}/categories`

```json
{
  "planId": 7,
  "month": "2026-11",
  "categories": [
    {
      "category": "DINING",
      "targetAmount": 400000,
      "expectedBenefit": 12000,
      "cards": [
        { "cardId": 2, "cardName": "KB My WE:SH", "targetAmount": 300000, "expectedBenefit": 9000 },
        { "cardId": 1, "cardName": "신한 Deep Dream", "targetAmount": 100000, "expectedBenefit": 3000 }
      ]
    }
  ]
}
```

- 배분이 있는 업종만 업종 고정 순서로 오고, 업종 안의 카드는 금액이 큰 순입니다. 업종의 금액·혜택은 카드별 값의 합입니다.
- 배분이 없는 업종 탭은 "이 업종은 권장 카드가 없어요"로 보여줍니다.
- `planId`는 월 조회 응답의 `planId`를 씁니다. 없거나 다른 사용자의 `planId`는 404 `PLAN-001`입니다.
- 카드별 목표 사용금액의 카드 이름은 한 줄(길면 말줄임)이고, 카드사가 붙인 발급사 꼬리(`이지캐시백 카드(체크)|IBK기업은행`의 `|` 뒤)는 떼고 보여줍니다. 목표보다 많이 쓰면 "N원 초과"를 빨간 글씨로 보여줍니다. (프론트 #242)
- 같은 달 플랜이 서버에 두 개(`CP_SAT` 결과와 `EVEN_SPLIT` 기준안) 저장되지만, 월 조회는 화면에 보여줄 플랜 하나만 줍니다.

## PLAN-01 플랜 변경 안내와 재계산 (#271, HOME-02)

카드 동기화로 새 거래가 들어오거나 거래 업종을 고치면, 서버가 **이번 달 플랜의 남은 기간**을 자동으로 다시 계산합니다. 이미 쓴 금액은 그 카드에 고정하고 남은 예산만 다시 나눠요. 앱이 요청할 필요는 없습니다.

- **새 플랜 버전**: 바뀐 결과는 새 플랜(`planId`가 달라짐)로 저장되고, `GET /api/plans?month=`는 항상 최신 플랜을 줍니다. 이전 플랜은 지워지지 않아요. 배분이 이전과 같으면 새 플랜을 만들지 않습니다.
- `cardTargets`와 업종별 상세의 금액은 **이번 달 전체 목표**(이미 쓴 금액 + 남은 목표)입니다. 의미는 그대로예요.
- **이번 달 플랜만** 다시 계산합니다. 지난 달 거래가 늦게 들어와도 끝난 달의 플랜은 바뀌지 않아요.
- **재계산 중 표시**: `GET /api/plans?month=` 응답의 `recalculationJobId`가 null이 아니면 다시 계산하는 중입니다. `GET /api/plans/jobs/{jobId}`로 `status`(`IN_PROGRESS`, `COMPLETED`, `FAILED`)를 보다가 `COMPLETED`가 되면 플랜을 다시 조회하세요. 실패해도 이전 플랜은 그대로예요.

**챗봇 수정안 확정 (#277, 백엔드 PR #302, 프론트 연결 전)**: 월초에 플랜이 없으면 소비 분석의 `suggestedBudget`을 초안으로 쓰고, 월중에는 `GET /api/plans?month=`의 `confirmedBudget`과 `recommendationPreference`를 초안으로 씁니다. `POST /api/plans/chat/preview`는 대화 답변과 수정안만 돌려주며 저장하지 않습니다. 사용자가 수정안을 확인하면 `POST /api/plans/chat/confirm`에 `basePlanId`, `confirmed: true`, `proposedPlan`, `proposedPreference`를 보냅니다. `proposedPlan.budget`은 **예정지출 반영 전 확정 예산**입니다. 서버는 예정지출(#274)을 재계산 중 한 번만 반영합니다. 성공 응답의 `jobId`로 `GET /api/plans/jobs/{jobId}`를 조회하고 `COMPLETED`이면 월간 플랜을 다시 읽습니다. 변경 기록의 `reasonCode`는 `CHAT_CONFIRMED`, `reasonText`는 서버 고정 문구입니다. 실패하면 이전 플랜을 유지합니다. 자세한 요청·응답은 [월 예산 챗봇 API](plan-chat.md)를 참고하세요.

**변경 기록** `GET /api/plans/{planId}/changes` ("○○ 플랜이 변경됐어요" 안내와 HOME-02 변경 내용 확인창)

```json
{
  "planId": 14,
  "month": "2026-11",
  "changes": [
    {
      "changeId": 3, "planId": 14, "previousPlanId": 12,
      "reasonCode": "TRANSACTION_SYNCED",
      "reasonText": "새로 반영된 거래를 기준으로 남은 기간의 카드 사용 계획을 다시 계산했어요.",
      "previousBenefit": 31600, "currentBenefit": 32400, "benefitDelta": 800,
      "confirmed": false, "changedAt": "2026-11-21T14:30:00",
      "items": [
        { "type": "PRIORITY", "category": "CONVENIENCE", "cardId": 7, "cardName": "KB My WE:SH", "previousCardId": 5, "previousCardName": "우리 카드의 정석", "previousAmount": 60000, "currentAmount": 70000 },
        { "type": "AMOUNT", "category": "DINING", "cardId": 3, "cardName": "신한 Deep Dream", "previousCardId": null, "previousCardName": null, "previousAmount": 150000, "currentAmount": 130000 }
      ]
    }
  ]
}
```

- `changes`는 그 달의 변경 기록이고 **가장 최근 것이 먼저**입니다. 바뀐 적이 없으면 빈 목록이에요. 위 숫자와 이름은 형식을 보여주는 예시입니다.
- `items[].type`: `AMOUNT`(카드·업종별 목표 금액이 바뀜: `previousAmount` → `currentAmount`), `PRIORITY`(업종의 우선 카드, 즉 목표 금액이 가장 큰 카드가 바뀜: `previousCardId` → `cardId`). 같은 업종에서는 `PRIORITY`가 먼저 나옵니다.
- `reasonCode`: `TRANSACTION_SYNCED`(새 거래 반영), `CATEGORY_EDITED`(업종 수정). **`reasonText`는 서버가 정한 고정 문구**라 그대로 보여주면 됩니다. (AI가 만들지 않아요)
- `confirmed`: 사용자가 변경 내용을 확인했는지. 홈 배너는 `confirmed=false`인 가장 최근 기록이 있을 때 보여주면 됩니다.
- `cardName`은 카드가 활성일 때만 있고, 사라진 카드는 null이에요.
- **앱의 표시 방법** (프론트 #295): 안내 띠 문구는 바뀐 업종 이름 2개까지("음식·배달, 편의·마트 플랜이 변경됐어요", 3개 이상이면 "… 등", 항목이 없으면 "플랜이 변경됐어요"). 변경 내용 시트는 `PRIORITY`는 "이전 카드 → 새 카드", `AMOUNT`는 카드 이름과 금액 전후, 예상 혜택이 바뀌었으면 마지막에 "이번 달 예상 혜택" 전후, 아래에 `reasonText`를 보여줍니다. 카드 이름이 null이면 "카드 정보 없음"입니다.
- 없거나 다른 사용자의 플랜이면 404 `PLAN-001`입니다.

**확인 처리** `PATCH /api/plans/changes/{changeId}/confirm` ("변경된 플랜 확인" 버튼): 그 기록의 `confirmed`가 true가 된 기록을 돌려줍니다. 다시 눌러도 같은 결과예요. 없거나 다른 사용자의 기록이면 404 `PLAN-009`입니다.

**한계**
- 카드 상품과 매칭되지 않은 카드로 쓴 금액은 재계산에서 빠집니다. (재계산 엔진이 카드 상품을 요구해요)
- 변경 원인은 위 2가지 코드와 고정 문구입니다. 원인을 더 세분화할지는 기획 확인이 필요해요.
- 예산(소비예산)을 고친 뒤 플랜을 다시 만드는 API는 아래 "소비예산 수정"입니다. (#272)

## PLAN-01 소비예산 수정 (#272)

**`PUT /api/plans/budget`** (연필 아이콘으로 소비예산을 고친 뒤 저장)

요청 본문은 플랜 생성(`POST /api/plans`)과 같은 모양이고, 응답도 같은 `jobId`입니다.

```json
{
  "month": "2026-11",
  "budget": {
    "total": 350000,
    "byCategory": [
      { "category": "DINING", "amount": 200000 },
      { "category": "CAFE", "amount": 150000 }
    ]
  }
}
```

- 응답 `{ "jobId": "..." }`로 `GET /api/plans/jobs/{jobId}`를 1~2초마다 조회하다가 `status`가 `COMPLETED`가 되면 `GET /api/plans?month=`로 플랜을 다시 읽으세요. `FAILED`이면 **이전 플랜과 이전 예산이 그대로**입니다.
- 서버가 새 예산으로 **이번 달 남은 기간**의 카드 배분을 다시 계산합니다. 이미 쓴 금액은 그 카드에 고정돼요. 결과는 새 플랜(`planId`가 달라짐)으로 저장되고, 새 예산은 **계산이 성공했을 때만** 확정 예산으로 저장됩니다. 이후 거래가 반영되어 다시 계산할 때도 이 새 예산이 기준이에요.
- 변경 기록(`GET /api/plans/{planId}/changes`)에 `reasonCode: "BUDGET_CHANGED"`와 고정 문구("소비예산이 바뀌어 남은 기간의 카드 사용 계획을 다시 계산했어요.")가 남습니다.
- **이번 달 예산만** 고칠 수 있어요. 다른 달이면 400 `COMMON-400`입니다. 처음 플랜을 만들 때는 `POST /api/plans`를 쓰세요.
- **이미 쓴 금액보다 낮은 예산도 받습니다.** 그 업종은 남은 목표가 0원이 되고, 서버가 예산을 늘려서 맞추지 않아요. (예산을 줄일 수 없게 막지 않기 위해서입니다)
- 요청한 예산이 지금과 같고 배분도 같으면 새 플랜을 만들지 않고 지금 플랜으로 `COMPLETED`가 됩니다.

| 상태 | 코드 | 의미 |
|---|---|---|
| 400 | `COMMON-400` | 월이 `yyyy-MM` 형식이 아니거나 이번 달이 아님 |
| 400 | `PLAN-003` | 예산이 올바르지 않음 (총예산 범위, 업종 코드, 중복, **업종 예산의 합이 총예산과 다름**) |
| 400 | `PLAN-006` | 분석 대상으로 고른 카드가 없음 |
| 404 | `PLAN-001` | 그 달의 플랜이 없음 |
| 409 | `PLAN-005` | 같은 달에 다른 재계산이 진행 중. 보통 몇 초라 잠시 뒤 다시 보내면 됩니다. **같은 예산으로 다시 보내면 진행 중인 작업의 `jobId`를 그대로 돌려줘요.** |

**한계**: 카드 상품과 매칭되지 않은 카드로 쓴 금액은 재계산에서 빠집니다. 예산 최소·최대 금액은 플랜 생성과 같은 규칙(총예산 0원 초과 1,000억원 이하)이고, 더 좁힐지는 기획 확인이 필요해요.

## PLAN-02·03 카드별·업종별 상세

- 카드 이미지, 목표 사용금액, 이번 달 사용 금액, 업종별 목표는 PLAN-01과 같은 데이터(플랜·업종별 사용계획·월 요약)로 채웁니다.
- 카드의 전월 실적 기준, 혜택 한도·남은 한도, 예상 혜택, 업종별 사용 금액은 `GET /api/plans/{planId}/card-targets`(#273)로 채웁니다. 혜택 요약(카드 뒷면)은 이미 있는 `GET /api/cards/{카드상품ID}/benefits`를 씁니다. (프론트 #293)
- **앱의 표시 방법** (프론트 #293)
  - 목표 사용금액 게이지: `targetAmount`, `spentAmount`
  - "전월 실적 인정액 `previousMonthSpend` / 실적 기준": 전월 실적 인정액은 이번 달 혜택 구간을 정하는 전월 사용 금액이고, 없으면 "-"입니다(프론트 #326). SETTINGS-03 "이번 달 인정금액"은 `currentMonthAmount`입니다. 실적 기준은 `performance.tiers`의 가장 낮은 구간입니다. 카드 뒷면 "전월 실적 기준"과 SETTINGS-03 "실적 기준"도 같은 값입니다.
  - "남은 혜택 한도" = `benefitLimit.remainingAmount`, 카드 뒷면 "월 혜택 한도" = `benefitLimit.monthlyLimit`, "현재 예상 혜택" = `currentBenefit`
  - **`null`(알 수 없음)은 "-"로 보여줍니다.** 0원이나 "한도 없음"으로 바꾸지 않습니다.
  - `currentMonthAmountExact=false`이면 "총 사용 중 실적 제외" 대신 "* 실적에서 제외되는 결제가 있을 수 있어요 (`exclusionNotes`의 첫 문장)"을 보여주고, 제외 조건이 없으면 안내를 뺍니다.
  - 권장 사용 업종: `categories`에서 목표나 사용 금액이 있는 업종, 목표가 큰 순
  - 카드 뒷면 혜택 요약: 카드 혜택 API의 `benefits`에서 계산에 쓰는 혜택(`includedInCalculation`)을 먼저, 3개까지. 분류는 `categoryName`, 내용은 `ratePercent`(없으면 `rateMaxPercent`)나 `amount`와 `benefitType`(할인·적립·캐시백 등)으로 만들고, 비율·금액이 없는 혜택은 뺍니다. 카드 상품을 모르거나 혜택이 없으면 "혜택 정보가 없어요"
  - PLAN-03: 업종 목표·사용 금액과 카드별 금액은 업종별 상세 API, 카드 옆 혜택은 그 업종의 카드별 `expectedBenefit`("예상 혜택 N원", 0이면 뺌)입니다. 우선 카드 이유는 혜택(그 업종 예상 혜택), 실적(`shortfallToNextTier`로 "다음 실적 구간까지 N원 남음", 다 채웠으면 "실적 기준을 이미 채웠어요"), 한도(`remainingAmount`, 모르면 "혜택 한도를 확인할 수 없어요")로 만듭니다.

**카드별 상세** `GET /api/plans/{planId}/card-targets` (PLAN-02)

```json
{
  "planId": 14,
  "month": "2026-11",
  "cards": [
    {
      "cardId": 3, "cardName": "신한 Deep Dream",
      "targetAmount": 350000, "spentAmount": 238000, "remainingTarget": 112000,
      "expectedBenefit": 14500, "currentBenefit": 9800,
      "performance": {
        "tiers": [300000, 700000], "previousMonthSpend": 310000, "appliedTier": 300000,
        "currentMonthAmount": 238000, "currentMonthAmountExact": false,
        "achievedTier": null, "nextTier": 300000, "shortfallToNextTier": 62000,
        "exclusionNotes": ["상품권 구입액은 실적에서 제외"]
      },
      "benefitLimit": { "monthlyLimit": 15000, "usedAmount": 9800, "remainingAmount": 5200 },
      "categories": [
        { "category": "DINING", "targetAmount": 300000, "spentAmount": 120000, "expectedBenefit": 6000 }
      ]
    }
  ]
}
```

위 숫자와 이름은 형식을 보여주는 예시입니다. **`null`은 "알 수 없음"이고 0이나 "한도 없음"이 아니에요.** 화면은 `null`을 숫자 0이나 "무제한"으로 보여주면 안 됩니다.

- **카드와 순서**: 플랜에 배분이 있는 카드만 나오고 목표 금액이 큰 카드부터입니다. `cardName`은 카드가 삭제됐으면 null이에요.
- **`targetAmount`/`spentAmount`/`remainingTarget`**: 이번 달 목표, 이번 달 사용 금액(취소·환불 제외), 남은 목표(`max(0, 목표 - 사용)`). 사용 금액은 플랜의 월 기준이에요.
- **`expectedBenefit`**: 플랜대로 쓸 때의 예상 혜택. **`currentBenefit`**: 지금까지 쓴 금액만으로 계산한 예상 혜택입니다. 카드 상품과 매칭되지 않았거나 **혜택 규칙이 없는 카드는 null**이에요. (0원이 아니에요)
- **`performance`** (전월 실적 기준과 이번 달 실적)
  - `tiers`: 혜택 규칙의 전월실적 구간 하한(원) 목록, 작은 것부터. 혜택마다 구간이 달라 여러 개일 수 있고, 규칙이 없으면 빈 목록이에요.
  - `previousMonthSpend`: 전월 사용 금액. **이번 달 혜택의 구간**을 정하는 값이고, `appliedTier`는 그 금액이 채운 가장 높은 구간(없으면 null)입니다.
  - `currentMonthAmount`: 이번 달 사용 금액. **다음 달 혜택의 구간**을 정하는 값이고, `achievedTier`(채운 가장 높은 구간), `nextTier`(아직 못 채운 가장 낮은 구간), `shortfallToNextTier`(다음 구간까지 남은 금액)가 따라옵니다.
  - **`currentMonthAmountExact`는 항상 `false`입니다.** 실적에서 빠지는 결제(상품권, 세금 등)가 DB에 **문장으로만** 있어서 금액에서 뺄 수 없어요. 그래서 "이번 달 실적 인정 금액"은 사용 금액 그대로이고 카드사 실적과 다를 수 있습니다. `exclusionNotes`(제외 조건 원문, 최대 5개)를 "제외되는 결제가 있을 수 있어요" 같은 안내로 함께 보여 주세요.
- **`benefitLimit`**: `monthlyLimit`는 전월 실적 조건을 채운 혜택들의 월 한도를 합친 **추정값**입니다(같은 한도 묶음은 한 번만 세고, 묶음의 한도는 규칙별 한도의 합과 공유 한도 중 작은 값). **한도가 없거나 확인되지 않은 혜택이 하나라도 있으면 null**이고, 그럴 때 "한도 없음"으로 보이면 안 돼요. `usedAmount`는 `currentBenefit`와 같고, `remainingAmount`는 `max(0, 한도 - 사용)`이며 둘 중 하나라도 null이면 null입니다.
- **`categories`**: 목표가 있거나 이번 달에 쓴 업종이고 업종 고정 순서입니다. 목표가 없는 업종은 `targetAmount`와 `expectedBenefit`가 0이에요.
- 확인된 혜택 규칙만 구간과 한도에 쓰고, 확인 전 규칙은 쓰지 않습니다. 없거나 다른 사용자의 플랜이면 404 `PLAN-001`입니다.

**업종별 상세** `GET /api/plans/{planId}/categories/{category}` (PLAN-03)

- 명세의 URI입니다. `category`는 11개 업종 코드(대소문자 무시)이고, 아니면 400 `COMMON-400`이에요.
- 응답은 `GET /api/plans/{planId}/categories`의 업종 한 줄(`category`, `targetAmount`, `spentAmount`, `expectedBenefit`, `cards[]`)과 같습니다. 플랜에 그 업종의 배분이 없어도 오류가 아니라 목표와 혜택이 0이고 `cards`가 빈 응답이에요(Empty 상태).
- 기존 목록(`/categories`)에도 `spentAmount`(이번 달 사용 금액)를 추가했습니다. 업종 한 줄과 `cards[]` 각 줄에 있고, 기존 필드는 그대로예요.

## 새 달 예산 초안

**새 달 예산 초안 `GET /api/plans/month-draft` (#312)** — 플랜은 월 단위이고 재계산은 이번 달만 대상이라, 새 달(예: 12월 1일)이 되면 이번 달 플랜이 없습니다(`GET /api/plans?month=`가 404 `PLAN-001`). 이때 앱은 이 API로 이번 달 예산 초안을 받아 사용자가 고치게 하고, 확정하면 `POST /api/plans`로 만듭니다. **서버가 플랜을 자동으로 만들지는 않습니다.** (자동 생성은 정책을 정한 뒤 후속) 저장하지 않는 읽기 전용 API이고 파라미터는 없으며 대상은 항상 이번 달입니다.
- 응답 `data`: `targetMonth`(이번 달), `planExists`, `source`, `budget`, `previousMonth`, `previousMonthSpent`(지난달 소비, 원).
- `source`: `PREVIOUS_BUDGET`(지난달에 확정한 예산을 이어 씀) → 지난달 플랜이 없으면 `ANALYSIS`(최근 3개월 소비로 추천한 예산, `GET /api/plans/analysis`와 같은 값) → 둘 다 없으면 `NONE`이고 `budget`은 `null`입니다. (이때는 플랜을 만들 수 없으므로 카드 연동과 동기화를 먼저 안내합니다.)
- `budget`은 `POST /api/plans`의 `budget`과 같은 모양이라 그대로 넣을 수 있습니다. `targetMonth`를 `month`에 넣습니다. 지난달 예산은 예정지출(#274)을 얹기 전 확정 예산이라 예정지출이 이중으로 들어가지 않습니다.
- `planExists=true`이면 이미 이번 달 플랜이 있어 `POST /api/plans`가 409 `PLAN-004`입니다. 초안을 보여주지 말고 `GET /api/plans`로 플랜을 보여줍니다.
- **앱 구현 (프론트 #329)**: 시작 화면 규칙(Q8)에서 이번 달 플랜이 없으면(404 `PLAN-001`) 이 API를 부릅니다. `source=PREVIOUS_BUDGET`이고 `budget`이 있으면 카드 선택·소비 분석을 건너뛰고 ONB-06을 초안 예산으로 채워 엽니다. 제목은 "N월 소비계획을 확인해 주세요", 설명은 "지난달 예산을 이어서 채웠어요. 지난달에는 `previousMonthSpent`원을 썼어요."이고 뒤로가기는 숨깁니다. 플랜은 초안의 `targetMonth`로 만듭니다. `ANALYSIS`·`NONE`이거나 조회에 실패하면 지금처럼 ONB-04부터 시작하고, ONB-06도 분석 추천 예산을 씁니다.
- 월 경계: 예정지출, 예산 수정, 거래 반영 재계산은 모두 이번 달만 다룹니다. 새 달이 되면 지난달 예정지출은 이월되지 않고(할부도 이번 달 금액만 반영하는 기존 한계), 이번 달 플랜이 없는 동안의 거래 변경은 재계산을 시작하지 않습니다. 달은 서버 시계(한국 시간) 기준입니다.
