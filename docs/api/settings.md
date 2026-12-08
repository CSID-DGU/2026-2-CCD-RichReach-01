# 설정 (SETTINGS-01 ~ 08)

> 공통 형식(응답 감싸기, 금액·날짜·enum 표기, 인증)은 [공통 약속](common.md)을 따릅니다. 예시 JSON은 `ApiResponse`의 `data` 부분만 적었고, 필드의 최종 기준은 [API 명세](openapi.json)와 백엔드 코드입니다.

설정 탭의 화면과 API입니다. 모두 로그인이 필요합니다.

| 화면 | API | 앱 동작 |
|---|---|---|
| SETTINGS-01 설정 홈 | `GET /api/users/me`(이름·이메일), `GET /api/connections`(카드사·카드 수, 마지막 동기화), `GET /api/benefits/meta`(혜택 자료 기준일) | 프로필, 연결 요약, 동기화 시각, "혜택 계산 기준" |
| SETTINGS-02 카드 연결 관리 | `GET /api/connections` + `GET /api/cards`, `DELETE /api/connections/{connectionId}` | 카드사별 연결 상태·보유카드, 연결 해제, 카드사 연결 추가 |
| SETTINGS-03 카드 정보 | `GET /api/cards/{cardId}/settings`, `PUT /api/connections/{connectionId}/auto-sync`, `PUT /api/cards/selection`, `DELETE /api/connections/{connectionId}` | 아래 참고 |
| SETTINGS-04 내 정보 | `GET`·`PATCH /api/users/me` | 이름·이메일·휴대폰 번호, 이름 수정 |
| SETTINGS-05 비밀번호 변경 | `POST /api/auth/password/code`, `/password/verify`, `PATCH /api/auth/password` | 비밀번호 찾기 흐름을 이어 씀 |
| SETTINGS-06 알림 설정 | `GET`·`PUT /api/users/me/notification-settings` | 알림 종류 4개 저장 (푸시 발송은 아직 없음) |
| SETTINGS-07 로그아웃 | `POST /api/auth/logout` | 토큰·이메일을 지우고 앱을 처음부터 다시 시작 |
| SETTINGS-08 회원 탈퇴 | `DELETE /api/users/me` | 안내 확인 스위치를 켜야 탈퇴, 성공하면 앱을 처음부터 다시 시작 |

## SETTINGS-01 설정 홈

- 프로필의 이름·이메일은 `GET /api/users/me`로 보여줍니다. 이메일은 서버 값이 없으면 로그인할 때 기기에 저장한 이메일을 씁니다. (프론트 #398)
- "거래내역 동기화"는 `GET /api/connections`의 가장 최근 `lastSyncedAt`입니다. 오른쪽 "지금 동기화"를 누르면 연결한 카드사 전체를 동기화합니다(`POST /api/connections/sync` → `GET /api/connections/sync/{jobId}`, 온보딩 연결과 같은 API). 끝나면 사용 내역·보유카드를 다시 불러오고, 새 거래로 서버가 다시 계산한 월간 플랜을 기다립니다. 일부 카드사가 실패하면 그 카드사를, 이미 동기화 중(409 `CONN-007`)이면 잠시 뒤 확인하라고 안내합니다. (프론트 #414)
  - 앱은 카드사를 연결할 때와 이 버튼으로만 거래를 불러옵니다. 서버 자동 동기화(매일 06시)는 `CODEF_AUTO_SYNC_ENABLED=true`인 서버에서만 동작합니다.
- "혜택 계산 기준"은 아래 [혜택 자료 기준일](#혜택-자료-기준일)로 "카드사 공개 혜택 자료 · 2026.10. 기준"처럼 보여주고, 날짜를 모르면 "카드사 공개 혜택 자료 기준"입니다. (프론트 #400)

### 혜택 자료 기준일

`GET /api/benefits/meta` (백엔드 #388)

```json
{ "sourceSnapshotDate": "2026-10-15" }
```

- 카드 상품 혜택 원문을 수집한 날짜 중 **가장 오래된 날짜**입니다. 실제보다 최신으로 보이지 않게 하려는 값이고, 검토 수정값을 반영한 날과는 다릅니다.
- 내 카드가 아니라 전체 카드 상품 기준이고, 카드 상품이 없으면 `null`입니다.
- 앱은 월까지만 "yyyy.MM. 기준"으로 보여줍니다. 플랜 완성 화면(ONB-07B)의 "혜택 계산 기준" 안내에도 같은 값을 씁니다.

## SETTINGS-02 카드 연결 관리

- 카드사별 연결 상태와 보유카드(펼치기)를 보여주고, 분석 대상 카드는 카드 정보(SETTINGS-03)로 이동합니다. (프론트 #357)
- **연결 해제**는 카드사 계정 단위입니다. 그 계정에서 가져온 카드가 모두 함께 지워지므로, 확인창에 "지워지는 카드 N장"을 보여줍니다. API는 아래 [연결 해제](#카드-정보연결-관리-api-275)를 참고하세요.
- **"+ 카드사 연결 추가"**: 연결 단계(ONB-02A → 02B → 연결 중 → 완료)를 다시 쓰고, 완료 뒤 분석할 카드 확인(ONB-04, 설정 모드)에서 새 카드를 넣을지 고른 다음 카드 연결 관리로 돌아옵니다. 이미 연결한 카드사는 고를 수 없고, 연결 동의는 처음 한 번 받은 것을 씁니다. 새 카드는 서버가 분석 대상으로 선택한 채 저장합니다.

## SETTINGS-03 카드 정보 · 연결 관리

PLAN-02 카드 이미지의 톱니 버튼으로 엽니다 (`/plan/cards/:cardId/settings`, 카드 추천에서 연 PLAN-02는 `/recommendation/cards/:cardId/settings`). 월간 플랜 탭 안에서 열려 하단 네비게이션은 "월간 플랜"이 선택된 채이고, 뒤로가기는 PLAN-02로 돌아갑니다. (프론트 #258)

| 화면 요소 | 필요한 데이터 | API | 상태 |
|---|---|---|---|
| 카드 이미지, 혜택 요약 보기 | PLAN-02와 같음 | PLAN-02와 같음 | 🟡 PLAN-02와 같음 |
| 카드 정보: 실적 기준, 이번 달 인정금액 | 카드 전월 실적 기준, 이번 달 실적 인정 금액 | `GET /api/plans/{planId}/card-targets`의 `performance` (#273, 인정 금액은 정확하지 않음) | ✅ 연동 (#293, 모르면 "-") |
| 카드 정보: 결제일, 이용기간, 연결 계정 | 결제일(예: 매월 14일), 실적 이용기간(전월 1일~말일), 가린 카드사 아이디 | `GET /api/cards/{cardId}/settings` → `paymentDay`(모르면 null, "-"), `performancePeriod`, `account.maskedLoginId` | ✅ 연동 (#318). 이용기간은 "10월 1일–말일"처럼, 값이 없거나 불러오지 못하면 "-" |
| 거래내역 자동 동기화 (토글) | 카드사별 자동 동기화 설정 | `PUT /api/connections/{connectionId}/auto-sync` (아래 참고), 현재 값은 `account.autoSyncEnabled` 또는 `GET /api/connections` | ✅ 연동 (#318, 저장 실패 시 되돌리고 안내) |
| 플랜 분석에 포함 (토글) | 분석 대상 카드 여부 | `GET /api/cards` → `selected`, `PUT /api/cards/selection` | ✅ 연동됨 (실패하면 되돌리고 안내) |
| 카드 연결 해제 | 카드사 연결 끊기 | `DELETE /api/connections/{connectionId}` (아래 참고) | ✅ 연동 (#318). "○○ 연결을 해제할까요?" 확인창 → 해제 → 플랜 다시 불러오기 → 시작 화면 규칙(Q8)으로 이동(연결이 남아 있으면 월간 플랜, 없으면 ONB-01). 실패하면 서버 안내 문구를 보여주고 화면에 남음 |

### 카드 정보·연결 관리 API (#275)

모두 로그인이 필요합니다. 공통 응답 형식은 `{ success, code, message, data }`입니다.

**카드 정보 `GET /api/cards/{cardId}/settings`** — `cardId`는 `GET /api/cards`의 보유카드 ID입니다.

```json
{
  "cardId": 12, "cardCompany": "KB", "cardName": "KB 국민 노리2", "maskedNumber": "1111", "selected": true,
  "paymentDay": null,
  "performancePeriod": { "from": "2026-10-01", "to": "2026-10-31" },
  "account": {
    "connectionId": 3, "cardCompany": "KB", "maskedLoginId": "ab***", "status": "ACTIVE",
    "autoSyncEnabled": true, "lastSyncedAt": "2026-11-18T09:30:00+09:00"
  }
}
```

- `paymentDay`(결제일, 1~31)는 카드 동기화 때 CODEF 청구내역의 결제예정일에서 '일'만 가져옵니다(#426). **모르면 `null`**이고 화면은 "-"로 보여주세요.
  - 카드사 계정 단위의 값이라 같은 계정의 카드는 같은 결제일을 보여줍니다. 명세서마다 결제일이 다르면 `null`입니다.
  - 결제"예정"일이라 주말·공휴일에는 평소 결제일과 다를 수 있습니다.
  - 승인내역 수집이 모두 성공한 동기화에서만 확인하며, 알고 있으면 30일, 모르면 1일이 지난 뒤에 다시 확인합니다.
  - 현대카드는 카드번호와 카드 비밀번호가 필요해 조회하지 않습니다. 다른 카드사도 추가 인증을 요구하면 `null`일 수 있습니다.
  - 청구 금액, 결제계좌, 이용 내역은 저장하지 않습니다.
- `performancePeriod`는 모든 카드를 "전월 1일부터 말일까지"로 본 기본 기간입니다. 카드사별로 다른 기준(결제 주기 등)은 반영하지 않습니다.
- `account.maskedLoginId`는 연결(재연결)할 때 앞 2자만 남기고 가려 저장한 값입니다(예: `ab***`). **이 기능이 생기기 전에 연결한 계정은 `null`**이고, 다시 연결하면 채워집니다. 카드사 아이디 원문은 저장하지 않습니다.
- 내 카드가 아니거나 없는 카드(또는 동기화에서 사라진 카드)는 404 `CARD-001`입니다.

**자동 동기화 `PUT /api/connections/{connectionId}/auto-sync`** — 본문 `{ "enabled": true }`. 응답 `data`는 `{ "connectionId": 3, "autoSyncEnabled": false }`입니다.

- 이 API는 설정 값만 저장합니다. 기본값은 켬입니다. 서버가 이 값에 따라 매일 새벽(기본 06:00 KST) 동기화하는 기능(#311)은 **서버에서 `CODEF_AUTO_SYNC_ENABLED=true`로 켠 환경에서만** 동작합니다. 꺼진 환경에서는 켜도 자동으로 동기화되지 않으니 앱에서 `POST /api/connections/sync`로 시작합니다. 정상(ACTIVE) 연결만 대상이고, 최근 20시간 안에 수집을 시도한 계정(직접 동기화 포함)과 일시 제한 중인 계정은 건너뜁니다. 사용자는 한 명씩 차례로 처리합니다.
- 현재 값은 `GET /api/connections`의 각 항목(`autoSyncEnabled`, `maskedLoginId`)과 카드 정보의 `account`에 있습니다.
- `connectionId`는 `GET /api/connections`의 `connectionId`(카드사 계정 ID)입니다. 없거나 해제했거나 남의 연결이면 404 `CONN-001`, `enabled`가 없으면 400 `COMMON-400`입니다.

**연결 해제 `DELETE /api/connections/{connectionId}`** — 성공하면 `data` 없이 성공 응답만 줍니다.

- CODEF에서 그 카드사 계정을 지우고, **그 카드사에서 수집한 카드와 거래, 플랜 배분을 모두 지웁니다.** 다른 카드사는 그대로입니다. 이미 만든 월간 플랜과 변경 기록은 남습니다.
- 해제하면 이번 달 플랜이 남은 카드로 **자동으로 다시 계산**됩니다(변경 기록의 `reasonCode`는 `CARD_DISCONNECTED`). 분석 대상 카드가 하나도 남지 않으면 재계산은 실패하고 이전 플랜이 그대로 남습니다. 이때는 카드 연결 화면으로 안내하세요.
- 같은 카드사는 `POST /api/connections`로 다시 연결할 수 있습니다. (새 계정으로 만들어집니다)
- 오류: 없거나 이미 해제했거나 남의 연결이면 404 `CONN-001`, 동기화가 진행 중이면 409 `CONN-007`(끝난 뒤 다시), **CODEF에서 지우지 못하면 502 `CONN-005`이고 이때 데이터는 그대로이니 다시 시도하면 됩니다.**
- 해제 전에 **되돌릴 수 없다는 확인창**을 띄워 주세요. 카드와 거래 데이터가 지워집니다.
- CODEF의 연결 해제 호출은 아직 실제 응답으로 확인하지 못했습니다. 실패하면 위 502로 안내됩니다.

## SETTINGS-04 내 정보

**조회** `GET /api/users/me` (백엔드 #386)

```json
{ "name": "김리치", "email": "rich@example.com", "phoneNumber": "01012345678" }
```

**이름 수정** `PATCH /api/users/me` — 본문 `{ "name": "박리치" }`, 응답은 조회와 같은 모양입니다.

- 이름 규칙은 회원가입과 같고, 서버가 앞뒤 공백을 지웁니다.
- 앱은 휴대폰 번호 일부를 가려 "010-12**-56**"처럼 보여줍니다.
- 이메일 찾기는 이름과 휴대폰 번호로 조회하므로, 이름을 바꾸면 새 이름으로 찾아야 합니다.
- 삭제된 계정의 토큰이면 401 `AUTH-001`입니다.

## SETTINGS-05 비밀번호 변경

- 비밀번호 찾기 흐름(AUTH-03 → 03A → 03B)을 제목 "비밀번호 변경"으로, 로그인 이메일을 채워 이어 씁니다. API는 계정 찾기·비밀번호 재설정(`/api/auth/password/code`, `/password/verify`, `PATCH /api/auth/password`)과 같습니다.
- 바꾸면 서버가 모든 로그인을 끊으므로, 안내 뒤 로그아웃하고 앱을 처음부터 다시 시작합니다. (프론트 #357)

## SETTINGS-06 알림 설정

**조회** `GET /api/users/me/notification-settings`, **저장** `PUT /api/users/me/notification-settings` (백엔드 #390)

```json
{ "planChange": true, "benefitAchieved": true, "limitNearing": false, "syncFailed": true }
```

| 항목 | 화면 |
|---|---|
| `planChange` | 플랜 변경 알림 (거래 반영 후 플랜이 달라질 때) |
| `benefitAchieved` | 혜택 달성률 알림 (목표 구간을 달성할 때) |
| `limitNearing` | 혜택 한도 임박 (월 한도의 80%를 넘을 때) |
| `syncFailed` | 거래 동기화 실패 (카드사 연결 확인이 필요할 때) |

- 저장한 적이 없으면 모두 `true`입니다. 저장할 때는 네 항목을 모두 보냅니다.
- **설정만 저장하고 푸시 발송은 아직 없습니다.**
- 기기의 앱 알림 권한 상태와 "기기 설정 열기"는 Android 플랫폼 채널(`cardroute/notifications`)로 처리합니다.
- 회원 탈퇴하면 함께 지워집니다.

## SETTINGS-07 로그아웃

`POST /api/auth/logout` — [인증의 AUTH-02](auth.md#auth-02-로그인--토큰)를 참고하세요. 앱은 응답과 상관없이 토큰·이메일을 지우고 앱을 처음부터 다시 시작합니다.

## SETTINGS-08 회원 탈퇴

`DELETE /api/users/me` (백엔드 #304) — 로그인이 필요합니다. 본문은 `{ "agreed": true }`(삭제 내용을 안내받고 동의함)이고 **비밀번호는 받지 않습니다.** 성공하면 `data`는 `null`(HTTP 200)이고 **앱은 저장된 토큰을 바로 지웁니다.**

- **즉시 완전 삭제**입니다. 소프트 삭제와 복구 기간이 없고 되돌릴 수 없습니다. 계정, 연결한 카드사 연동(CODEF 계정 포함), 보유카드, 거래내역, 월간 플랜과 변경 기록, 예정지출, 약관 동의, 로그인 토큰이 모두 지워집니다. 서버 DB에서는 모두 삭제하고 따로 남기는 항목을 두지 않았습니다. (법적 보관 기준은 팀 확인 전입니다. 이미 만들어진 DB 백업과 서버 로그는 이 API가 지우지 않습니다. 로그에는 이메일·이름·카드 정보를 남기지 않습니다) 화면의 삭제·보관 안내 문구는 이 기준으로 씁니다.
- 탈퇴한 이메일과 휴대폰 번호로 **다시 가입할 수 있습니다.**
- **재인증 화면은 서버가 요구하지 않습니다.** (기능 명세의 재인증은 서버 구현에 넣지 않았고, 최종 확인 화면과 `agreed`로 대신합니다. 앱에서 별도 재인증이 필요하면 팀에서 정해 주세요.)
- 오류: 400 `COMMON-400`(본문이 없거나 `agreed`가 `true`가 아님), 409 `CONN-007`(카드 동기화가 진행 중이라 끝난 뒤 다시 시도), 502 `CONN-005` 등(CODEF에서 카드사 계정을 지우지 못함). **실패하면 아무것도 지워지지 않으므로** 같은 요청으로 다시 시도할 수 있습니다. 앱은 요청이 끝날 때까지 버튼을 막아 중복 요청을 피합니다.
- 알려진 한계: 이미 발급된 access 토큰(최대 30분)은 서버가 요청마다 사용자를 조회하지 않아 만료 전까지 인증을 통과합니다. 탈퇴한 사용자의 요청은 빈 결과나 오류로 끝나고, refresh 토큰은 같이 지워져 더는 갱신되지 않습니다. 카드사 계정이 여러 개일 때 CODEF 삭제가 중간에 실패하면 앞의 계정은 CODEF에서 이미 지워진 채 이쪽은 되돌아갈 수 있고, 다시 시도할 때 CODEF가 이미 삭제된 계정에 주는 응답은 아직 확인하지 못했습니다.
