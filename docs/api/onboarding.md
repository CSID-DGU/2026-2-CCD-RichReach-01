# 온보딩 (ONB-01 ~ 07B)

> 공통 형식(응답 감싸기, 금액·날짜·enum 표기, 인증)은 [공통 약속](common.md)을 따릅니다. 예시 JSON은 `ApiResponse`의 `data` 부분만 적었고, 필드의 최종 기준은 [API 명세](openapi.json)와 백엔드 코드입니다.

카드사를 연결하고(ONB-01~04), 거래를 분석해 첫 월간 플랜을 만드는(ONB-05~07B) 흐름입니다. 로그인 뒤 어느 화면에서 시작할지는 [질문 Q8](questions.md#정리된-질문)을 따릅니다.

## 카드 연결 (ONB-01 ~ 04)

### ONB-01 서비스 안내

- 고정 문구만 있어 **API가 필요 없습니다.**

### ONB-02 CODEF 연결 안내 · 동의

**요청** `POST /api/connections/agreements`

```json
{ "types": ["CARD_INFO", "TRANSACTION", "PRIVACY"] }
```

**응답**

```json
{ "types": ["CARD_INFO", "TRANSACTION", "PRIVACY"], "termsVersion": "2026-10-01", "agreedAt": "2026-11-09T21:00:00+09:00" }
```

- 필수 동의 3개(카드정보 조회, 거래내역 조회, 개인정보 수집 및 이용)가 모두 있어야 합니다. 하나라도 빠지면 400 `AUTH-008`입니다.
- 약관 본문은 앱에 두고, 약관 버전은 **서버가 현재 버전을 기록**합니다. 앱은 버전을 보내지 않습니다. (Q3)
- 같은 버전에 다시 동의해도 오류 없이 처음 기록된 시각을 돌려줍니다.

### ONB-02A 연결할 카드사 선택

**응답** `GET /api/card-companies`

```json
[
  { "code": "KB", "name": "KB국민카드", "supported": true, "connected": false },
  { "code": "SHINHAN", "name": "신한카드", "supported": true, "connected": true }
]
```

- `supported`가 `false`면 고를 수 없습니다. `connected`는 사용자가 이미 연결한 카드사인지입니다.
- 고른 카드사 목록은 다음 화면(인증)으로 넘기기만 하고 따로 저장하지 않습니다.

### ONB-02B 카드사 계정 인증 팝업

카드사를 여러 개 고르면 **카드사마다 한 번씩, 차례대로** 호출합니다. (Q4, 예: KB → 우리 → 신한)

**요청** `POST /api/connections`

```json
{ "cardCompany": "KB", "loginId": "카드사 아이디", "password": "카드사 비밀번호" }
```

**응답**

```json
{ "connectionId": 11, "cardCompany": "KB", "status": "CONNECTED" }
```

- **카드사 아이디와 비밀번호는 서버도 앱도 저장하거나 로그에 남기지 않습니다.** (CODEF 요청에 쓰고 바로 버림)
- 이미 연결한 카드사를 다시 보내면 재연결로 처리합니다. 앱은 ONB-03C "다시 연결하기"에도 이 API를 다시 부릅니다.
- 오류 (팝업 안에서 바로 안내)

| 코드 | HTTP | 언제 | 앱 동작 |
|---|---|---|---|
| `AUTH-008` | 400 | 카드 연동 동의가 없음 | ONB-02로 돌아가 동의 |
| `CONN-003` | 400 | 카드사 인증 실패 (아이디·비밀번호 오류 등) | 팝업에 안내, 다시 입력 |
| `CONN-009` | 400 | 추가 인증(OTP 등)이 필요한 계정 | 팝업에 안내 |
| `CONN-008` | 409 | 반복 로그인으로 계정이 일시 제한됨 | 그 카드사는 다시 시도할 수 없다고 안내 (최대 1시간) |
| `CONN-005` | 502 | CODEF 서버 문제 | 잠시 후 다시 시도 |

### ONB-03A 카드 연결 진행 → 03B 완료 / 03C 일부 실패 / 03D 전체 실패

진행 화면에 문구 3개가 차례대로 나타납니다: **카드사 인증 중이에요 → 카드사 인증을 완료했어요 → 보유카드와 실적 정보를 확인하고 있어요**

1. 카드사별 인증 `POST /api/connections` (ONB-02B, 카드사 수만큼)
2. 불러오기 시작 `POST /api/connections/sync` (본문 `{ "connectionIds": [11, 12] }`, 생략하면 연결된 카드사 전체) → `{ "jobId": "..." }`
3. 상태 조회 `GET /api/connections/sync/{jobId}` (1~2초 간격, `status`가 `IN_PROGRESS`가 아닐 때까지)

**상태 조회 응답** (03B·03C·03D 결과 화면에도 그대로 사용)

```json
{
  "jobId": "a1b2c3",
  "status": "PARTIAL_SUCCESS",
  "totalCount": 3,
  "completedCount": 3,
  "results": [
    { "connectionId": 11, "cardCompany": "KB", "status": "SUCCESS", "cardCount": 1, "failureCode": null, "failureReason": null,
      "transactions": { "status": "SUCCESS", "savedCount": 214, "unmatchedCount": 0, "collectedFrom": "2026-06-01", "collectedTo": "2026-11-15" } },
    { "connectionId": 12, "cardCompany": "SHINHAN", "status": "SUCCESS", "cardCount": 1, "failureCode": null, "failureReason": null, "transactions": null },
    { "connectionId": 13, "cardCompany": "WOORI", "status": "FAILED", "cardCount": 0, "failureCode": "SYNC_TIMEOUT", "failureReason": "카드사 응답이 늦어 정보를 불러오지 못했어요.", "transactions": null }
  ]
}
```

- `status`: `IN_PROGRESS`, `SUCCESS`(모두 성공), `PARTIAL_SUCCESS`(일부 성공), `FAILED`(모두 실패)
- `failureCode`: `SYNC_TIMEOUT`, `CODEF_UNAVAILABLE`, `ACCOUNT_RESTRICTED`, `SYNC_FAILED`. `failureReason`은 화면에 그대로 보여줍니다.
- `transactions`(승인내역 수집 결과, #232): 카드 저장 뒤 같은 작업에서 **최근 6개월을 월 단위로 수집**하고, 끝나야 `status`가 `SUCCESS`가 됩니다(그래서 6개월치는 카드사당 수 초~수십 초 더 걸릴 수 있어요). 수집이 실패해도 카드 동기화는 `SUCCESS`이고 `transactions.status`만 `FAILED`입니다.
  - `transactions.status`: `SUCCESS`(전부 수집), `PARTIAL`(최근 일부 달만 수집, 다음 동기화가 이어서 채움), `FAILED`(수집 못 함). 카드가 0장이거나 실패한 카드사는 `null`.
  - `savedCount`: 새로 저장·갱신한 거래 수, `unmatchedCount`: 보유카드를 정하지 못해 저장하지 않은 승인내역 수, `collectedFrom`/`collectedTo`: 이 카드사 계정에서 **지금까지 수집을 마친 연속된 기간**(이번 동기화에서 가져온 구간이 아니라 누적 범위).
  - 두 번째 동기화부터는 이미 수집한 달을 건너뛰고 마지막으로 수집한 달부터 이번 달까지만 다시 가져옵니다. (그래서 더 빨라요) 보유카드 구성이 바뀌면 전체 6개월을 다시 수집합니다.
  - 수집한 거래는 `GET /api/transactions`, `GET /api/transactions/summary`(`month` 포함)로 읽습니다. 같은 거래를 다시 수집해도 중복되지 않습니다.
- `ACCOUNT_RESTRICTED`(계정 일시 제한)인 카드사는 서버가 동기화에서 건너뛰어 결과에 없을 수 있습니다. 앱은 요청한 카드사가 결과에 없으면 제한된 카드사로 보고 "다시 연결하기"를 막습니다.
- 동기화가 진행 중이면 409 `CONN-007`, 요청한 카드사가 모두 제한 중이면 409 `CONN-008`입니다.
- 로그인 후 시작 화면을 정할 때는 연결 목록 `GET /api/connections`를 씁니다. (Q8, 연결한 카드사와 최근 동기화 상태)

### ONB-04 분석할 카드 확인

**응답** `GET /api/cards`

```json
[
  {
    "cardId": 1,
    "cardProductId": 101,
    "cardCompany": "SHINHAN",
    "cardName": "신한 Deep Dream",
    "maskedNumber": "2471",
    "cardType": "CREDIT",
    "analysisStatus": "AVAILABLE",
    "selected": true,
    "imageUrl": "https://img1.kbcard.com/.../01664_img.png"
  }
]
```

**요청** `PUT /api/cards/selection` (`{ "cardIds": [1, 2] }`) → 응답은 `GET /api/cards`와 같은 목록

- 선택이 **실제로 바뀌었고 이번 달 플랜이 있으면** 서버가 남은 기간의 플랜을 알아서 다시 계산합니다. 응답은 계산을 기다리지 않고, 진행 중이면 `GET /api/plans`의 `recalculationJobId`가 채워집니다. 변경 기록의 `reasonCode`는 `CARD_SELECTION_CHANGED`입니다. 같은 선택을 다시 보내면 계산하지 않습니다.
- 앱은 선택을 저장한 뒤 플랜을 다시 불러와 재계산 작업을 기다립니다. 선택 뒤 같은 예산을 `PUT /api/plans/budget`으로 다시 보내던 우회는 없앴습니다. (백엔드 #383, 프론트 #394)

- 화면 표시: 카드 이미지, `신한 Deep Dream`, `신용 · 2471`, 분석 가능 여부
- `analysisStatus`가 `UNAVAILABLE`인 카드(카드 상품과 매칭되지 않음)는 고를 수 없습니다.
- `selected`는 선택되어 있고 분석할 수 있는 카드만 `true`입니다. **이후 거래·분석·플랜은 모두 이 분석 대상 카드 기준입니다.**
- 카드 이미지(#308): `imageUrl`은 카드 상품에 매칭됐고 이미지를 아는 카드만 카드사 공식 이미지 주소(https)입니다. **그 밖에는 `null`이라 앱이 기본 이미지(또는 앱에 넣어 둔 이미지)를 보여줘야 합니다.** 카드사 서버의 주소라 카드사가 바꾸면 깨질 수 있어, 불러오지 못할 때도 기본 이미지를 씁니다. 제3자 게시물의 이미지는 사용 권리를 확인하지 못해 `null`로 둡니다.
  - **앱의 표시 순서** (프론트 #320): 앱에 넣어 둔 디자인 카드 그림이 있으면 그것을 먼저 쓰고, 없으면 `imageUrl`(https만), 둘 다 없거나 불러오는 중·실패하면 기본 그림(작은 카드는 회색 "CARD", 큰 카드는 카드 이름이나 회색 바탕)입니다. 카드 목록(ONB-04), 월간 플랜·홈의 카드별 목표, 카드별 상세(PLAN-02)·카드 정보(SETTINGS-03) 카드, 거래내역 카드별(HOME-04, 세로로 돌림), 카드 추천의 카드 그림에 모두 같은 규칙을 씁니다.
- "다른 카드사 연결하기"는 ONB-02A로 돌아갑니다.

## 소비 분석과 첫 플랜 (ONB-05 ~ 07B)

### ONB-05 거래내역 확인

ONB-04에서 고른 **분석 대상 카드**의 거래를 보여줍니다. 요약과 목록 모두 `cardScope` 기본값(`SELECTED`)으로 부릅니다.

**요약** `GET /api/transactions/summary?period=3M` (`1M`, `3M`, `6M`)

```json
{
  "period": "3M",
  "from": "2026-08-09",
  "to": "2026-11-09",
  "collectedFrom": "2026-05-12",
  "partial": false,
  "totalAmount": 10951400,
  "canceledAmount": 52000,
  "transactionCount": 279,
  "categories": [
    { "category": "DINING", "amount": 2400000, "ratio": 0.2191, "transactionCount": 61 }
  ],
  "cards": [
    { "cardId": 3, "cardCompany": "KB", "cardName": "KB국민 샘플 체크카드", "maskedNumber": "0001", "selected": true, "amount": 6100000, "transactionCount": 164 },
    { "cardId": 4, "cardCompany": "SHINHAN", "cardName": "신한 샘플 신용카드", "maskedNumber": "0002", "selected": true, "amount": 4851400, "transactionCount": 115 }
  ]
}
```

**최근 거래** `GET /api/transactions?period=3M&includeCanceled=false&size=5`

- 기간은 `period`(`1M`, `3M`, `6M`) 대신 **`month=yyyy-MM`** 으로도 줄 수 있습니다. 그달 1일부터 말일까지(이번 달은 오늘까지) 승인일 기준이고, `month`가 있으면 `period`는 무시합니다. 형식이 틀리거나 아직 오지 않은 월이면 400 `COMMON-400`입니다. (#269)

```json
{
  "content": [
    {
      "transactionId": 901, "cardId": 3, "approvedAt": "2026-11-08T12:30:00",
      "merchantName": "교촌치킨 역삼점", "amount": 9200, "canceledAmount": 0, "netAmount": 9200,
      "status": "APPROVED", "category": "DINING", "autoCategory": "DINING", "categoryEdited": false,
      "installmentMonths": 0, "overseas": false, "benefitAmount": 92
    }
  ],
  "page": 0, "size": 5, "totalElements": 279, "totalPages": 56, "hasNext": true
}
```

- 금액은 취소·환불을 뺀 값이고, 거래 수는 전액 취소된 거래를 뺍니다. 기간은 승인일 기준입니다.
- 요약의 `categories[].ratio`는 다른 화면과 달리 **0~1 소수**(소수 넷째 자리)입니다. ONB-05 화면에서는 쓰지 않습니다.
- `cardScope`: `SELECTED`(기본, 분석 대상 카드) 또는 `ALL`(모든 카드). 목록에서 `cardId`를 주면 `cardId`가 우선합니다.
- **카드별 조회 결과**: 요약의 `cards`는 `cardScope`와 상관없이 활성 카드 전체를 `selected`와 함께 줍니다. 앱은 `selected`인 카드만 카드사별로 합쳐 "카드 N장"과 "N건 연결 완료"를 보여줍니다. (합계와 숫자가 맞음)
- **`benefitAmount`(#270)**: 이 거래의 **예상 혜택**(원)입니다. 카드사가 실제로 지급한 금액이 아니라 카드 혜택 규칙으로 계산한 추정값이라 화면 문구는 "예상 혜택"으로 씁니다. 목록, 상세, 업종 수정 응답에 모두 들어 있습니다.
  - `null`은 **계산할 수 없는 거래**입니다. 카드 상품과 매칭되지 않은 카드이거나 동기화에서 사라진 카드의 거래예요. 앱은 혜택을 표시하지 않습니다.
  - `0`은 계산했지만 혜택이 없는 거래입니다. 전액 취소된 거래도 0입니다.
  - 같은 카드·같은 달의 거래를 함께 계산해서 나눈 값이라, 한도에 걸리는 달에는 같은 업종 거래들의 혜택이 금액 비율대로 줄어들 수 있습니다. 새 거래가 들어오면 같은 달 같은 업종의 다른 거래 값이 달라질 수 있습니다.
  - 업종을 고치면(`PATCH /api/transactions/{id}/category`) 응답의 `benefitAmount`도 고친 뒤의 값입니다.
- **최근 거래**: 5건을 "업종 · 카드 이름"으로 보여줍니다. 카드 이름은 요약의 `cards`에서 `cardId`로 찾습니다. 가맹점 이름이 비어 있으면 "가맹점 정보 없음"입니다.
- 거래가 없으면 ONB-05A 안내와 "거래내역 없이 계속하기", "다시 불러오기"를 보여줍니다. 불러오지 못했을 때도 같은 모양입니다.
- 지원하지 않는 기간이면 400 `TRANS-002`입니다.

**월 요약** `GET /api/transactions/summary?month=2026-11` (백엔드 #231, PLAN-01의 이번 달 사용 금액용)

```json
{
  "period": null,
  "month": "2026-11",
  "from": "2026-11-01",
  "to": "2026-11-15",
  "collectedFrom": "2026-10-13",
  "partial": false,
  "totalAmount": 238000,
  "canceledAmount": 0,
  "transactionCount": 21,
  "categories": [ { "category": "DINING", "amount": 98000, "ratio": 0.4118, "transactionCount": 9 } ],
  "cards": [ { "cardId": 3, "cardCompany": "KB", "cardName": "KB국민 샘플 체크카드", "maskedNumber": "0001", "selected": true, "amount": 238000, "transactionCount": 21 } ]
}
```

- `month=yyyy-MM`(네 자리 연도, 01~12월)을 보내면 **그달 1일부터 말일까지**를 집계합니다. **이번 달은 오늘까지**이고, 지난 달은 말일까지입니다. 승인일 기준입니다.
- 응답 `from`·`to`가 실제 집계 기간이고, **월 조회는 `period`가 `null`이고 `month`가 채워집니다.** 기간 조회(`period=3M`)는 반대로 `month`가 `null`입니다.
- `month`와 `period`를 같이 보내면 **`month`가 우선**이고 `period`는 무시합니다.
- `categories`, `cards`, `totalAmount`가 모두 같은 월 기간이고, `cardScope`(기본 `SELECTED`)는 기간 조회와 똑같이 동작합니다. `cards`는 범위와 상관없이 활성 카드 전체의 그달 금액입니다.
- `benefitAmount`(#270): 월 조회일 때 그달 거래의 **예상 혜택 합계**(원)입니다. 합계와 같은 카드 범위(`cardScope`)이고, 거래 목록의 `benefitAmount`를 더한 값과 같습니다. 기간 조회(`period=3M`)이거나 계산할 수 있는 카드가 하나도 없으면 `null`입니다. 이번 달은 오늘까지의 거래로 계산합니다.
- `partial`: 거래를 수집한 기간의 시작일(`collectedFrom`)이 **월 시작일(1일)보다 늦으면** `true`입니다. 기간 조회와 같은 기준입니다. (아래 Q18 설명 참고)
- 오류: `month` 형식이 틀리거나 비어 있으면 400 `COMMON-400`, **아직 오지 않은 월**도 400 `COMMON-400`입니다.

### ONB-06 소비패턴 · 월간 예산

**응답** `GET /api/plans/analysis?period=3M` (ONB-05에서 고른 기간)

```json
{
  "analyzedMonths": 3,
  "monthlyAverage": 820000,
  "topCategory": "DINING",
  "hasData": true,
  "partial": false,
  "categoryRatios": [
    { "category": "DINING", "ratio": 26, "amount": 639600, "transactionCount": 41, "rank": 1 },
    { "category": "CAFE", "ratio": 8, "amount": 196800, "transactionCount": 30, "rank": 5 },
    { "category": "CONVENIENCE_STORE", "ratio": 10, "amount": 246000, "transactionCount": 37, "rank": 4 },
    { "category": "SHOPPING", "ratio": 20, "amount": 492000, "transactionCount": 18, "rank": 2 },
    { "category": "TRANSPORT", "ratio": 12, "amount": 295200, "transactionCount": 52, "rank": 3 },
    { "category": "FUEL_VEHICLE", "ratio": 5, "amount": 123000, "transactionCount": 4, "rank": 9 },
    { "category": "LIFE_HEALTH", "ratio": 7, "amount": 172200, "transactionCount": 9, "rank": 6 },
    { "category": "TELECOM_SUBSCRIPTION", "ratio": 6, "amount": 147600, "transactionCount": 6, "rank": 8 },
    { "category": "CULTURE_TRAVEL", "ratio": 0, "amount": 0, "transactionCount": 0, "rank": 10 },
    { "category": "EDUCATION", "ratio": 0, "amount": 0, "transactionCount": 0, "rank": 11 },
    { "category": "ETC", "ratio": 6, "amount": 147600, "transactionCount": 12, "rank": 7 }
  ],
  "suggestedBudget": {
    "total": 820000,
    "byCategory": [
      { "category": "DINING", "amount": 213200 },
      { "category": "CAFE", "amount": 65600 },
      { "category": "CONVENIENCE_STORE", "amount": 82000 },
      { "category": "SHOPPING", "amount": 164000 },
      { "category": "TRANSPORT", "amount": 98400 },
      { "category": "FUEL_VEHICLE", "amount": 41000 },
      { "category": "LIFE_HEALTH", "amount": 57400 },
      { "category": "TELECOM_SUBSCRIPTION", "amount": 49200 },
      { "category": "CULTURE_TRAVEL", "amount": 0 },
      { "category": "EDUCATION", "amount": 0 },
      { "category": "ETC", "amount": 49200 }
    ]
  }
}
```

- **업종 순위 `rank`** (서버가 정함, 백엔드 #207)
  - 금액이 큰 순 → 같으면 건수가 많은 순 → 그래도 같으면 업종 고정 순서. 11개 업종에 1~11을 한 번씩 주고, **기타(ETC)도 순위에 포함**합니다.
  - 위 예시에서 TELECOM_SUBSCRIPTION과 ETC는 금액이 같아 건수가 많은 ETC가 앞 순위입니다.
- **`topCategory`**: 기타를 **뺀** 1위 업종입니다. 소비가 없거나 소비가 기타에만 있으면 `null`입니다.
- **소비패턴 막대**: `rank` 순으로 **5개까지만** 보여 주고 나머지는 숨깁니다. 기타와 비율이 0인 업종은 빼고, 보여 줄 업종이 없으면 영역을 숨깁니다.
- **소비 없음** (`hasData=false`): 비율과 추천 예산이 모두 0입니다. 앱은 "분석할 소비내역이 없어요" 안내를 보여 주고, 업종별 예산을 직접 입력해 총액이 0보다 커야 플랜을 만들 수 있게 합니다.
- `partial=true`는 수집한 기간이 고른 기간보다 짧다는 뜻입니다. 월평균은 수집한 기간만큼으로 나누고, 예산은 참고용입니다. 화면 안내는 아직 정하지 않았습니다. (Q18)
- **예산 수정**: 업종별 예산은 11개 업종을 모두 보여줍니다.
  - 총액을 바꾸면 업종별 예산을 지금 비율대로 다시 나눕니다. (천 원 단위로 나누고, 모자란 천 원은 내림으로 버린 몫이 큰 업종부터 더합니다. 예산이 작은 업종도 0원이 되지 않습니다. 프론트 #322)
  - 업종별 예산을 바꾸면 총액은 업종별 예산의 합이 됩니다.
  - 다시 나누기는 프론트가 하고, 서버는 플랜 생성 때 확정 값을 검증합니다. (Q6)
- 확정한 예산은 따로 저장하지 않고 플랜 생성 요청(`POST /api/plans`)의 `budget`으로 보냅니다. (Q13)
- 지원하지 않는 기간이면 400 `TRANS-002`입니다.
- **분석을 불러오지 못하면** (네트워크·서버 오류) 경고 아이콘, "소비내역을 분석하지 못했어요", 실패 이유(오류 안내 문구, 예: "인터넷 연결을 확인해 주세요.")를 보여주고, 하단 버튼은 "이 예산으로 플랜 만들기" 대신 "다시 시도"입니다. ONB-07A 실패 화면과 같은 모양입니다. (프론트 #266)

### ONB-07A 최초 플랜 생성 중

화면에는 그림, 진행 막대, "가장 유리한 카드 사용계획을 만들고 있어요" 문구만 있습니다.

**요청** `POST /api/plans` → `{ "jobId": "..." }`

```json
{
  "month": "2026-11",
  "budget": {
    "total": 820000,
    "byCategory": [
      { "category": "DINING", "amount": 213200 },
      { "category": "CAFE", "amount": 65600 }
    ]
  }
}
```

**상태 조회** `GET /api/plans/jobs/{jobId}` (앱은 1.5초 간격)

```json
{ "status": "IN_PROGRESS", "progress": 60, "planId": null, "failureCode": null, "failureReason": null }
```

- `month`는 ONB-06 예산의 월(이번 달)이고, `byCategory`는 11개 업종을 모두 보냅니다. 업종 예산의 합은 `total`과 같아야 합니다.
- `status`: `IN_PROGRESS`, `COMPLETED`(완료, `planId` 있음), `FAILED`(실패, `failureCode`·`failureReason` 있음). 서버는 5분이 지나면 `TIMEOUT`으로 실패 처리합니다.
- 진행 막대는 `progress`(0~100)로 채웁니다.
- 진행 중인 **같은 요청**(월과 예산이 같음)을 다시 보내면 같은 `jobId`를 돌려줍니다.
- **실패 화면** (`PLAN-004` 제외): 상단 단계 표시는 그대로 두고, 경고 아이콘, "플랜을 만들지 못했어요", 아래 표의 이유 문구, 하단 "다시 시도" 버튼을 보여줍니다. 아이콘·글자 크기는 AUTH-04(세션 만료)와 같습니다. (프론트 #244)
- 오류

| 코드 | HTTP | 언제 | 앱 동작 |
|---|---|---|---|
| `PLAN-003` | 400 | 예산이 잘못됨 (총액 0 이하, 업종 합 ≠ 총액 등) | 앱이 미리 막아 정상 흐름에서는 생기지 않음 |
| `PLAN-004` | 409 | 그 달의 플랜이 이미 있음 | 완료 아이콘과 "이번 달 플랜이 이미 있어요", "월간 플랜 보기" 버튼 |
| `PLAN-005` | 409 | 다른 플랜 생성이 진행 중 | 안내 후 다시 시도 |
| `PLAN-006` | 400 | 분석 대상 카드가 없음 | "분석할 카드를 선택해야 플랜을 만들 수 있어요" |
| `FAILED` | - | 작업이 실패로 끝남 | `failureReason`을 그대로 보여 주고 다시 시도 |

### ONB-07B 최초 플랜 생성 완료

**응답** `GET /api/plans?month=2026-11` (플랜 생성이 끝나면 앱이 부름)

```json
{
  "planId": 7,
  "month": "2026-11",
  "expectedBenefit": 32400,
  "baselineBenefit": 21600,
  "additionalBenefit": 10800,
  "recommendationPreference": "MONTHLY_PLAN",
  "confirmedBudget": {
    "total": 820000,
    "byCategory": [
      { "category": "DINING", "amount": 200000 },
      { "category": "CAFE", "amount": 60000 },
      { "category": "CONVENIENCE_STORE", "amount": 0 },
      { "category": "SHOPPING", "amount": 0 },
      { "category": "TRANSPORT", "amount": 0 },
      { "category": "FUEL_VEHICLE", "amount": 0 },
      { "category": "LIFE_HEALTH", "amount": 0 },
      { "category": "TELECOM_SUBSCRIPTION", "amount": 0 },
      { "category": "CULTURE_TRAVEL", "amount": 0 },
      { "category": "EDUCATION", "amount": 0 },
      { "category": "ETC", "amount": 560000 }
    ]
  },
  "cardTargets": [
    { "cardId": 1, "cardName": "신한 Deep Dream", "targetAmount": 350000 },
    { "cardId": 2, "cardName": "KB My WE:SH", "targetAmount": 270000 },
    { "cardId": 3, "cardName": "우리 카드의정석", "targetAmount": 200000 }
  ]
}
```

- 한 달에는 전략마다 플랜이 저장되고, 서버가 보여줄 플랜 **한 개**를 골라 줍니다. (CP_SAT → GREEDY → EVEN_SPLIT → HABIT 순, 같은 전략은 최신 version) 지금은 임시 전략 `EVEN_SPLIT`(업종 예산을 카드에 균등 분배)만 있습니다.
- **`baselineBenefit`**("기존 예상")은 지금처럼 쓸 때의 예상 혜택(HABIT 플랜)입니다.
  - HABIT 플랜이 없으면 `baselineBenefit`과 `additionalBenefit`이 모두 `null`입니다. 앱은 이때 "기존 예상"과 "+추가 혜택"을 숨기고 예상 혜택만 보여줍니다.
  - `additionalBenefit`은 음수일 수 있고, 앱은 "－"로 표시합니다.
- **카드별 목표금액**: 목표 금액이 큰 카드부터 옵니다.
  - 막대는 카드별 비중입니다. (Q7) 앱이 가장 큰 목표 금액을 가득 찬 막대로 두고 나머지를 비율대로 그립니다.
  - 카드 이미지·종류·번호는 `GET /api/cards`에서 `cardId`로 찾습니다.
  - 카드가 삭제되어 `cardName`이 `null`이면 보유카드 이름, 그것도 없으면 "카드 정보 없음"을 씁니다.
- **`confirmedBudget`**: 사용자가 확정한 업종별 예산입니다. 실제 응답의 `byCategory`에는 11개 업종이 모두 들어가며, 예산이 없는 업종은 0원입니다. 이 값에는 예정지출(#274)을 아직 얹지 않았습니다. 챗봇 수정안을 만들 때는 이 값을 출발점으로 사용합니다. `cardTargets`나 업종별 목표액은 예정지출을 반영한 결과일 수 있어 역산해 사용하면 중복 반영됩니다.
- **`recommendationPreference`**: 확정된 추천 방향(`MONTHLY_PLAN` 또는 `IMMEDIATE_DISCOUNT`)입니다. 플랜 재계산 자체는 CP-SAT이고, 결제 전 카드 추천(`POST /api/recommendations/manual`)에 이 방향을 적용하는 기능은 아직 연결되지 않았습니다.
- 오류: 그 달의 플랜이 없거나 다른 사용자의 플랜이면 404 `PLAN-001`, `month` 형식이 틀리면 400 `COMMON-400`입니다.
- 마일리지처럼 금액으로 바꾸기 어려운 혜택을 따로 알려줄 필드는 혜택 규칙 확정 후 다룹니다.
