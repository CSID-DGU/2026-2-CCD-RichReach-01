# 결제 전 카드 추천 (RECOMMEND-00 ~ 03)

> 공통 형식(응답 감싸기, 금액·날짜·enum 표기, 인증)은 [공통 약속](common.md)을 따릅니다. 예시 JSON은 `ApiResponse`의 `data` 부분만 적었고, 필드의 최종 기준은 [API 명세](openapi.json)와 백엔드 코드입니다.
> 기준 디자인: Figma "3. Monthly Plan & Card Recommendation" RECOMMEND-00 ~ 03

결제 전에 어떤 카드를 쓸지 묻는 대화 화면의 API입니다. 추천 카드·금액·순위는 모두 서버 계산기가 정하고, AI(OpenAI)는 자연어 질문을 읽고 결과를 문장으로 설명하는 일만 합니다.

## 한눈에 보기

| API | 쓰는 때 | 문서 |
|---|---|---|
| `POST /api/recommendations/manual` | 앱이 질문에서 **업종을 읽었을 때** (업종·금액·가맹점을 보냄) | 이 문서 |
| `POST /api/recommendations/chat` | 앱이 **업종을 못 읽었을 때** (질문 문장과 이전 대화를 보냄) | [추천 AI](recommendation-chat.md) |
| `POST /api/transactions/demo` | 시연 때 추천 카드로 결제한 거래를 더할 때 | [아래](#시연용-결제) |

- 두 API의 추천 결과는 같은 구조입니다. `/chat`은 질문을 읽은 뒤 서버 안에서 `/manual` 계산을 부릅니다.
- 대화 기록(RECOMMEND-00)은 서버에 저장하지 않고 앱이 기기에 저장합니다. ([대화 기록](#대화-기록-recommend-00))

## 수동 입력 추천 `POST /api/recommendations/manual`

로그인 필요. 앱이 질문 글자에서 **업종과 금액을 읽어** 보내면(읽는 일은 앱이 합니다), 서버가 분석 대상으로 고른 보유카드끼리 **이번 결제 1건으로 늘어나는 혜택**을 비교해 가장 유리한 카드를 알려줍니다. LLM은 쓰지 않고 카드·금액·순위·문구를 모두 서버가 정합니다. 읽기 전용이라 거래나 월간 플랜을 바꾸지 않습니다. 

### 요청

```json
{ "category": "CONVENIENCE_STORE", "amount": 100000, "merchantName": "이마트", "inStoreDirect": true }
```

| 필드 | 형식 | 조건 |
|---|---|---|
| `category` | 문자열 | 필수. `DINING`, `CAFE`, `CONVENIENCE_STORE`, `SHOPPING`, `TRANSPORT`, `FUEL_VEHICLE`, `LIFE_HEALTH`, `TELECOM_SUBSCRIPTION`, `CULTURE_TRAVEL`, `EDUCATION`, `ETC` 중 하나 (대소문자 무시) |
| `amount` | 정수 | 1 ~ 100,000,000 (원). **금액을 모르면 보내지 않습니다.** 그러면 금액 구간별 추천(`type=RANGE`)을 줍니다. |
| `merchantName` | 문자열 | 선택. 100자 이하. 지정 가맹점 또는 허용된 지점명이 확인될 때만 해당 혜택을 계산합니다. 이마트 에브리데이 등 다른 업태는 제외합니다. |
| `inStoreDirect` | 불리언 | 선택. 사용자가 매장 방문·직접 카드 결제를 명시했을 때만 `true`. 없으면 `false`로 처리하며 매장 직접 결제 전용 혜택은 계산하지 않습니다. |

### 응답

응답 `data`의 `type`은 `CARD`, `RANGE`, `TEXT` 중 하나입니다.

### `CARD`: 금액을 알 때 (RECOMMEND-02)
```json
{
  "type": "CARD",
  "message": "추천 카드는 'KB국민카드 노리 체크카드'이고, 이번 결제의 예상 혜택은 1,000원이에요.",
  "parsed": { "category": "CAFE", "amount": 10000 },
  "card": {
    "cardId": 2,
    "cardProductId": 200,
    "cardCompany": "KB",
    "cardName": "KB국민카드 노리 체크카드",
    "imageUrl": null,
    "expectedBenefit": 1000,
    "rewardUnit": "KRW",
    "benefitRatePercent": 10.0,
    "performance": { "monthSpendKrw": 260000, "nextTierKrw": 300000, "remainingKrw": 40000 },
    "planImpact": { "category": "CAFE", "targetKrw": 130000, "remainingBeforeKrw": 80000,
                    "remainingAfterKrw": 50000, "overTargetKrw": 0 },
    "reasons": [
      "이번 결제로 늘어나는 예상 혜택이 가장 커요.",
      "월 혜택 한도가 남아 있어요.",
      "다음 실적 구간까지 40,000원 남았어요."
    ],
    "confirmedOnly": true,
    "notes": [],
    "ruleEvidence": []
  },
  "alternatives": [
    { "cardId": 5, "cardProductId": 500, "cardCompany": "SHINHAN", "cardName": "신한카드 Deep Dream",
      "imageUrl": null, "expectedBenefit": 500 }
  ],
  "ranges": [],
  "followUp": null,
  "calculationScope": "카드 혜택 규칙 중 업종과 월간 사용액으로 계산할 수 있는 비율 혜택만 비교했어요. 전월 실적은 수집한 거래로 계산한 추정값이에요.",
  "planRecommendation": {
    "cardId": 5, "cardProductId": 500, "cardCompany": "SHINHAN", "cardName": "신한카드 Deep Dream", "imageUrl": null,
    "expectedBenefit": 500, "benefitRatePercent": 5.0, "confirmedOnly": true,
    "planImpact": { "category": "CAFE", "targetKrw": 100000, "remainingBeforeKrw": 80000,
                    "remainingAfterKrw": 70000, "overTargetKrw": 0 },
    "message": "현재 플랜을 기준으로는 '신한카드 Deep Dream' 카드를 추천해요. 이번 할인만 보면 'KB국민카드 노리 체크카드' 카드의 혜택이 더 커요.",
    "reasons": [ "이번 달 플랜에서 이 업종 목표가 80,000원 남은 카드예요.", "이 카드로 결제해도 플랜 목표 안에서 쓸 수 있어요." ]
  }
}
```

- `planRecommendation`: **이번 달 플랜을 따를 때 쓸 카드**입니다. 후보 카드 중 이 업종의 남은 목표(목표 - 이번 달 이미 쓴 금액)가 가장 큰 카드이고, 같으면 목표가 큰 카드, 그다음은 `cardId`가 작은 카드입니다.
  - `type=CARD`에만 있습니다. 이번 달 플랜이 없거나, 남은 목표가 있는 후보가 없거나, 그 카드가 `card`와 같으면 `null`입니다. 이때 화면은 `card` 한 장만 보여 줍니다.
  - 분석 대상에서 제외한 카드는 플랜에 배분이 남아 있어도 고르지 않습니다.
  - 이번 결제의 혜택이 없는 카드도 고를 수 있고, 그때 `expectedBenefit`은 0입니다.

- `card`: 가장 유리한 카드. `benefitRatePercent`는 이번 결제 금액 대비 예상 혜택의 비율(%)이라 한도 때문에 줄어든 만큼 반영됩니다. 화면은 **업종 이름과 합쳐 "카페 10% 혜택"처럼** 씁니다. (서버는 할인·적립·캐시백을 구분해 내려주지 않습니다)
- `performance`: 이번 결제를 반영한 이번 달 사용 금액(`monthSpendKrw`)과 아직 채우지 못한 가장 낮은 실적 구간(`nextTierKrw`), 남은 금액(`remainingKrw`). 모두 채웠으면 두 값이 `null`이고, 카드의 실적 구간을 알 수 없으면 `performance` 자체가 `null`입니다. 화면의 "실적까지 40,000원 남음"은 `remainingKrw`로 만듭니다. 실적 제외 조건은 문장으로만 있어 금액에서 뺄 수 없어서 사용 금액 그대로입니다.
- `reasons`: 체크 표시와 함께 보여줄 추천 이유. 서버가 정한 고정 문구입니다.
- `alternatives`: 나머지 후보 카드 중 **늘어나는 혜택이 양수인 카드**(최대 10장)입니다. 혜택이 큰 순서이고, 계산 가능한 다른 카드가 없으면 빈 목록입니다. (추천 채팅 `/chat`도 이 목록으로 "다른 카드가 있는지"를 판단합니다)
- `planImpact`: 이 카드로 이번 결제를 한 뒤 **이번 달 월간 플랜의 그 카드·업종 목표**가 어떻게 바뀌는지입니다. 플랜의 목표(`targetKrw`)에서 이번 달 이미 쓴 금액을 뺀 "남은 목표"가 결제 전(`remainingBeforeKrw`)과 결제 후(`remainingAfterKrw`)에 얼마인지 줍니다. 화면은 "카페 목표 130,000원 → 50,000원 남음"처럼 이 숫자로 문구를 만듭니다.
  - 이번 결제로 목표를 넘기면 `remainingAfterKrw`는 0이고 넘긴 금액이 `overTargetKrw`에 들어갑니다. (예: 목표 20,000원에 이미 10,000원 썼는데 30,000원을 결제하면 남은 목표 10,000원 → 0원, 20,000원 초과)
  - 플랜에 그 카드·업종 배분이 없으면 `targetKrw`가 0이고 이번 결제 전액이 `overTargetKrw`입니다. (플랜이 그 카드로 그 업종에 쓰기로 하지 않았다는 뜻)
  - **이번 달 플랜이 없으면 `planImpact`는 `null`입니다.** 이때 화면은 그 칸을 숨깁니다. 다른 달 플랜은 보지 않습니다.
  - 이미 쓴 금액은 승인일 기준으로 취소·환불을 뺀 그 카드·업종의 순사용액이고, 플랜 화면의 "사용 금액"과 같은 값입니다. 읽기 전용이라 플랜을 바꾸지 않습니다. 대안 카드와 구간별 추천(`RANGE`)에는 없고 **가장 유리한 카드에만** 있습니다.

### `RANGE`: 금액을 모를 때 (RECOMMEND-03)
```json
{
  "type": "RANGE",
  "message": "결제 금액을 아직 모른다면 금액 구간별로 가장 유리한 카드를 알려드릴게요.",
  "parsed": { "category": "CAFE", "amount": null },
  "card": null,
  "alternatives": [],
  "ranges": [
    { "label": "10,000원 이하", "amount": 5000, "best": true,
      "card": { "cardId": 2, "cardProductId": 200, "cardCompany": "KB", "cardName": "KB국민카드 노리 체크카드",
                "imageUrl": null, "expectedBenefit": 500 } },
    { "label": "10,000원 초과 ~ 30,000원", "amount": 20000, "best": false, "card": { "...": "..." } },
    { "label": "30,000원 초과", "amount": 50000, "best": false, "card": { "...": "..." } }
  ],
  "followUp": "정확한 금액을 입력하면 카드 한 장과 예상 혜택을 바로 추천해 드려요.",
  "calculationScope": "..."
}
```

- 대표 금액 5,000원, 20,000원, 50,000원으로 각각 계산해 구간마다 가장 유리한 카드를 줍니다. 유리한 카드가 없는 구간은 목록에서 빠집니다.
- `best`: 평소 결제 금액이 든 구간입니다. 최근 3개월 그 업종의 **결제 한 건 평균**으로 정하고, 거래가 없으면 모든 구간이 `false`입니다.

### `TEXT`: 계산할 수 있는 혜택이 없을 때

늘어나는 혜택이 양수인 카드가 없습니다. `card`는 `null`이고 `alternatives`와 `ranges`는 빈 목록이며 `message`는 "현재 확인된 혜택 규칙으로는 이번 결제의 추가 혜택을 확인하지 못했어요."입니다. **`TEXT`는 카드에 혜택이 없다는 뜻이 아니라 현재 확인된 규칙으로 계산할 수 있는 혜택이 없다는 뜻**입니다. 화면의 `TextReply`로 보여주면 됩니다.

### 공통 필드

- `cardId`는 보유카드 ID(`GET /api/cards`의 `cardId`)이고 `cardProductId`는 카드 상품 ID입니다. 혜택 상세(`GET /api/cards/{cardId}/benefits`)에는 상품 ID를 씁니다. `imageUrl`은 모르면 `null`입니다.
- `expectedBenefit`: **이번 결제 1건으로 늘어나는 예상 혜택**입니다. `rewardUnit=KRW`면 원, `POINT`면 P로 표시합니다. `MIXED`면 원화와 포인트를 합친 숫자를 표시하지 않습니다. 현재 카드 간 정렬은 원과 포인트의 명목 숫자를 비교하는 시연용 정책이며 포인트의 현금 환산율을 뜻하지 않습니다. 월 한도와 전월 실적 조건이 반영됩니다.
- `confirmedOnly`: 사람이 원문과 대조해 확인한 규칙만 썼는지. `false`이면 확인 전 규칙이 섞여 있어 **참고용**이고 `calculationScope`와 `reasons`에 그 안내가 붙습니다. `notes`는 계산에서 빼거나 단순화한 내용입니다.
- `ruleEvidence`: 추천 전후 계산값이 달라진 규칙을 같은 카드의 `source_scope_id`로 찾아 수집 원문과 연결합니다. `SOURCE_FOUND`는 원문 블록을 찾았다는 뜻이며 현재 유효한 약관 조항임을 보증하지 않습니다. `sourceSnapshotDate`는 수집일이고 문서 버전이 확인되지 않으면 `documentVersion=null`입니다. `SOURCE_NOT_FOUND`는 원문 누락입니다. 상세 구조는 [추천 AI 연결 문서](recommendation-chat.md)를 참고하세요.
- 이번 달 사용액은 승인일 기준으로 취소·환불을 뺀 값이고, 전월 실적은 수집한 지난달 거래로 계산한 **추정값**입니다. 가맹점명과 매장 직접 결제가 확인된 경우 지정 대형마트 혜택을 계산합니다. 거래에서 결제 경로가 확인되지 않으면 매장 전용 혜택은 확정하지 않습니다.

### 후보 카드와 오류

**후보 카드**: 로그인 사용자의 보유카드 중 **분석 대상으로 고르고(`selected=true`) 카드 상품에 매칭된** 카드만입니다. 수집한 331종 카드 상품 전체와 비교하지 않습니다.

**오류**: 400 `RECOMMEND-001` — 업종이 없거나 지원하지 않는 값, 금액이 0 이하이거나 1억 원 초과, 또는 분석 대상으로 고른 카드가 없음. 로그인이 없으면 401입니다.

**⚠️ 지금 실제 카드 데이터로는 `TEXT`가 나올 수 있습니다.** 서버는 기본 설정에서 사람이 원문과 대조해 승인한 혜택 규칙(`rule_engine_ready`)만 계산하고, 규칙의 `merchants`(가맹점) 칸에 값이 있으면 가맹점 지정 혜택으로 보고 계산에서 뺍니다. 시연 카드 12장의 규칙 21개는 대부분 가맹점 지정·정액 캐시백·시간대나 요일 조건부라 계산되지 않고, 전 가맹점 기본 비율 규칙(이지캐시백 0.2% 등)만 원문 확인과 가맹점 칸 정리를 거쳐 쓸 수 있습니다. 그래서 **앱은 `TEXT`를 정상 응답으로 처리해야 합니다.** `BENEFIT_RULE_SELECTION=ALL`은 개발·시연용이고 가맹점 지정 규칙을 계산에 넣어 주지 않으며 **운영에서는 쓰면 안 됩니다.**

## 앱 구현

팀 결정으로 **앱이 질문에서 업종을 읽으면 `/manual`, 못 읽으면 `/chat`**을 씁니다(`ApiRecommendationRepository`).
- 업종을 읽음 → 브랜드마다 혜택이 다른 업종은 앱이 브랜드를 되묻고 → `/manual`에 `category`, 읽은 `amount`, `merchantName`을 보냅니다. 사용자가 오프라인 매장 방문을 명시했을 때만 `inStoreDirect=true`를 보냅니다. 금액을 못 읽으면 `amount` 없이 보내 구간별 추천을 받습니다. 구간별 추천 뒤 금액만 답하면 앞 답변의 업종과 브랜드를 유지합니다.
- 업종을 못 읽음 → `/chat`에 질문과 지금 대화의 이전 말(최근 10개, 500자까지)을 `history`로 보냅니다. 추천이 오면 `reply`를 말풍선 문구로, `recommendation`을 카드 UI로 보여 주고, 되물으면 `reply`만 보여 줍니다.
- 화면 문구: 혜택 "{업종} {benefitRatePercent}% 혜택"(정수면 "10%", 아니면 소수 둘째 자리까지), 실적 "실적까지 {remainingKrw} 남음"(모두 채웠으면 "실적 기준 달성", `performance`가 null이면 숨김), 플랜 변화 "{업종} 남은 목표 {remainingBeforeKrw} → {remainingAfterKrw}"(넘기면 "→ {overTargetKrw} 초과", 플랜에 배분이 없으면 "목표 없음 · {overTargetKrw} 초과", `planImpact`가 null이면 숨김), 구간 "{amount} 결제 시 약 {expectedBenefit} 혜택".
- **플랜 중심 추천 (프론트 #363, 백엔드 #379)**: 앱은 `planRecommendation`을 "플랜 중심 추천", `card`를 "즉시 할인 중심"으로 보여 줍니다. `planRecommendation`이 있으면 말풍선은 그 `message`를 씁니다. 가짜 데이터 모드만 앱이 월간 플랜의 업종 상세(PLAN-03)에서 같은 기준(분석 대상 카드 중 남은 목표가 가장 큰 카드)으로 고릅니다.
- `TEXT`는 일반 답변으로, `RECOMMEND-001`은 서버 문구를 그대로 보여 줍니다. 대화 기록은 서버가 저장하지 않아 앱이 기기에 저장합니다 (최근 30개, 로그아웃·탈퇴 시 삭제).

### 연결 방법

빌드 설정 `USE_FAKE_API=false`로 실제 구현을 선택합니다. 입력 방식에 따라 두 API를 씁니다. `ruleEvidence`를 화면에 표시하려면 프론트 응답 모델과 렌더링 코드를 추가해야 합니다.

1. **자연어 질문 그대로 보내기** → `POST /api/recommendations/chat` ([자세한 내용](recommendation-chat.md)). 서버가 질문에서 금액·업종·가맹점을 읽고 검증한 뒤 이 `/manual` 계산을 호출합니다. 응답의 `recommendation`이 `/manual` 응답과 같은 구조입니다. 금액이나 업종이 없으면 서버가 되묻는 문구를 돌려줍니다.
2. **앱이 업종·금액을 읽어 보내기** → `POST /api/recommendations/manual`. 금액을 못 읽었으면 `amount` 없이 호출하면 금액 구간별 추천(`RANGE`)을 줍니다. `/chat`은 금액이 없으면 구간 추천 대신 되묻기만 하므로, 화면의 구간별 추천(RECOMMEND-03)이 필요하면 이 방식을 함께 씁니다.

응답을 화면 모델로 바꿀 때: `CARD` → `CardRecommendation`(`card`, `expectedBenefit`, `benefitRatePercent`, `reasons`, `alternatives`, `performance`), `RANGE` → `AmountRangeRecommendation`, `TEXT` → `TextReply`. `cardId`로 보유카드 목록(`GET /api/cards`)의 카드를 찾아 카드 이미지와 이름을 씁니다. 브랜드마다 혜택이 다른 업종의 되묻기(FollowUp)는 `/chat`이 가맹점을 읽어 처리하고, `/manual`만 쓰면 앱이 처리해야 합니다.

## 대화 기록 (RECOMMEND-00)

- 서버는 대화를 저장하지 않습니다. 앱이 기기에 저장합니다(최근 30개, 로그아웃·탈퇴하면 삭제). 다른 기기에서는 보이지 않습니다.
- 밀어서 하나씩, "전체 삭제"로 모두 지울 수 있습니다. 대화를 다시 열면 혜택을 새로 계산하지 않고 그때의 답변을 보여줍니다.
- `/chat`에 보내는 이전 대화(`history`)는 지금 화면의 대화에서 앱이 만듭니다.

## 시연용 결제

`POST /api/transactions/demo` (백엔드 #382, 로그인 필요)

```json
{ "cardId": 12, "merchantName": "스타벅스", "amount": 5800, "category": "CAFE", "approvedAt": "2026-11-30T14:20:00" }
```

- 추천 결과 카드의 "이 카드로 결제하기 (시연)"를 누르면 확인 창을 거쳐 거래를 하나 더합니다. 금액을 아는 추천에만 버튼이 보입니다.
- `cardId`는 보유카드 ID, `category`와 `approvedAt`은 생략할 수 있습니다(생략하면 가맹점명으로 분류, 지금 시각). 앱은 `merchantName`에 질문에서 찾은 가맹점·브랜드를, 없으면 업종 이름을 넣습니다.
- 서버는 동기화와 같은 방식으로 저장하고(승인번호 `DEMO-…`) 이번 달 플랜을 다시 계산합니다. 응답은 거래 상세와 같은 형식입니다. 시연 거래는 다시 동기화해도 남고, 카드사 연결을 해제하면 지워집니다.
- 본인 카드가 아니거나 금액·업종·가맹점명이 올바르지 않으면 400입니다.
- **서버 환경변수 `DEMO_PAYMENT_ENABLED=true`일 때만 열립니다(기본 꺼짐).** 켜 두면 로그인한 사용자 누구나 자기 카드에 가짜 거래를 만들 수 있으니 시연 뒤에는 끕니다.
- 앱은 `--dart-define=DEMO_PAYMENT=false`로 버튼을 숨깁니다(기본 표시). 결제 직후와 3초 뒤에 사용 내역·월간 플랜을 다시 불러옵니다. 가짜 데이터 모드는 기기 메모리에만 더합니다(월간 플랜 값은 바뀌지 않음).

## 처음 제안한 형식 (참고)

구현 전에 프론트가 제안한 `POST /api/recommendations` 형식과 백엔드 질문(R1~R8)은 [archive/recommendation-draft.md](archive/recommendation-draft.md)에 남겨 두었습니다. 구현된 API는 위 내용이 기준입니다.
