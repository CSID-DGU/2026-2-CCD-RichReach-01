# API 문서

카드루트 앱과 백엔드가 주고받는 API를 화면 흐름별로 정리한 문서입니다. 필드의 최종 기준은 [API 명세(openapi.json)](openapi.json)와 백엔드 코드이고, 이 문서들은 화면에서 어떻게 쓰는지를 설명합니다.

## 문서 목록

| 문서 | 내용 |
|---|---|
| [공통 약속](common.md) | 응답 형식, 금액·날짜·enum 표기, 인증, API 명세 보기, 실제 서버로 확인하기 |
| [인증](auth.md) | 회원가입, 로그인·토큰 재발급·로그아웃, 인증 오류 (AUTH) |
| [온보딩](onboarding.md) | 카드사 연결, 거래 분석, 첫 월간 플랜 만들기 (ONB-01 ~ 07B) |
| [월간 플랜](plan.md) | 플랜 조회, 변경 안내·자동 재계산, 소비예산 수정, 카드별·업종별 상세, 새 달 예산 초안 (PLAN-01 ~ 03) |
| [홈](home.md) | 홈, 거래내역, 예정지출 (HOME-01 ~ 10) |
| [결제 전 카드 추천](recommendation.md) | 카드 추천, 대화 기록, 시연용 결제 (RECOMMEND-00 ~ 03) |
| [추천 AI](recommendation-chat.md) | 자연어 질문 `/chat`, 카드사 원문 검색 (백엔드) |
| [월 예산 챗봇](plan-chat.md) | 예산 대화 미리보기·확정 (백엔드) |
| [리포트](report.md) | 월간 요약, 놓친 혜택, 과거 비교 (REPORT-01 ~ 03) |
| [설정](settings.md) | 설정 홈, 카드 연결 관리, 카드 정보, 내 정보, 비밀번호 변경, 알림 설정, 로그아웃, 회원 탈퇴 (SETTINGS-01 ~ 08) |
| [백엔드와 정할 것](questions.md) | 남은 질문과 정리된 질문 (Q1 ~ Q22) |
| [API 명세](openapi.json) | 전체 REST API (OpenAPI). 보는 방법은 [공통 약속](common.md#api-명세-보기) |

앱은 `USE_FAKE_API=true`(기본값)면 가짜 데이터로, `false`면 실제 서버로 동작합니다. ([frontend/README.md](../../frontend/README.md))

### 지난 기록 (archive)

현재 기준이 아닌 문서입니다. 결정 과정을 확인할 때만 봅니다.

| 문서 | 내용 |
|---|---|
| [카드 추천 API 처음 제안](archive/recommendation-draft.md) | 구현 전 프론트 제안 형식과 질문 R1 ~ R8 |
| [리포트 API 제안](archive/report-draft.md) | 구현 전 프론트 제안(`missed`, `gap`)과 질문 P1 ~ P5 |
| [리포트 O·B 계산 연결 메모](archive/report-ob-integration.md) | 재배분·기존 방식 계산기를 붙일 때의 백엔드 메모 |
| [리포트 후속 수정 메모](archive/report-postmerge-frontend.md) | `collectedThrough`, 비교 건수 추가 때 프론트 확인 사항 |

## 연동 현황

✅ 연동 완료, 🟡 일부, ⬜ 할 일. "실제 서버 확인"은 실제 서버와 기기로 화면 흐름을 직접 확인했다는 뜻이고, `-`는 따로 확인하지 않은 것입니다. 날짜는 마지막으로 확인한 날(2026년)입니다.

| 영역 | 화면 | API | 앱 연동 | 실제 서버 확인 |
|---|---|---|---|---|
| 인증 | 회원가입 · 로그인 · 토큰 재발급 | `POST /api/auth/signup`, `/check-id`, `/login`, `/reissue` | ✅ | ✅ |
| 인증 | 계정 찾기 · 비밀번호 재설정 | `POST /api/auth/find-email`, `/password/code`, `/password/verify`, `PATCH /api/auth/password` | ✅ | 🟡 이메일 찾기, 비밀번호 재설정은 인증번호 입력 화면까지 (11-30). 서버에 인증번호 발송 기능이 없어 그 뒤는 확인 못 함 |
| 온보딩 | ONB-02 CODEF 동의 · 02A 카드사 선택 | `POST /api/connections/agreements`, `GET /api/card-companies` | ✅ | ✅ (11-30, 카드사 연결 추가) |
| 온보딩 | ONB-02B 카드사 인증 · 03 연결 진행 | `POST /api/connections`, `POST /api/connections/sync`, `GET /api/connections/sync/{jobId}` | ✅ | ✅ 신한·NH·BC |
| 온보딩 | ONB-04 분석할 카드 선택 | `GET /api/cards`, `PUT /api/cards/selection` | ✅ | ✅ |
| 온보딩 | ONB-05 거래내역 · 06 소비패턴·예산 | `GET /api/transactions/summary`, `GET /api/transactions`, `GET /api/plans/analysis` | ✅ | ✅ |
| 온보딩 | ONB-07A·07B 첫 플랜 만들기 | `POST /api/plans`, `GET /api/plans/jobs/{jobId}`, `GET /api/plans?month=` | ✅ | ✅ |
| 공통 | 로그인 뒤 시작 화면 (Q8) | `GET /api/connections`, `GET /api/plans?month=`, `GET /api/plans/month-draft` | ✅ | ✅ 로그인·앱 다시 켜기 (11-30), 새 달 초안 (12-01) |
| 플랜 | PLAN-01 월간 플랜 · 변경 안내 · 예산 수정 | `GET /api/plans?month=`, `/categories`, `/changes`, `PUT /api/plans/budget` | ✅ | ✅ |
| 플랜 | PLAN-02·03 카드별 · 업종별 상세 | `GET /api/plans/{planId}/card-targets`, `/categories/{category}`, `GET /api/cards/{카드상품ID}/benefits` | ✅ | ✅ |
| 플랜 | 새 달 예산 초안 | `GET /api/plans/month-draft` | ✅ | ✅ (12-01, 지난달 예산으로 채운 "12월 소비계획" 화면) |
| 홈 | HOME-01 홈 · 03~05 거래내역 | `GET /api/transactions/summary?month=`, `GET /api/transactions?month=` | ✅ | ✅ |
| 홈 | HOME-06~10 예정지출 | `GET`·`POST /api/planned-expenses`, `PUT`·`DELETE /api/planned-expenses/{expenseId}` | ✅ | ✅ |
| 추천 | RECOMMEND-01~03 카드 추천 | `POST /api/recommendations/manual`, `/chat` | ✅ | ✅ |
| 추천 | 플랜 중심 추천 카드 | `/manual`·`/chat` 응답의 `planRecommendation` | ✅ | ✅ 응답 필드 (11-30, 목표가 남은 다른 카드가 없어 한 장 표시) |
| 추천 | 시연용 결제 | `POST /api/transactions/demo` (서버 설정으로 켬) | ✅ | ✅ (11-30) |
| 설정 | SETTINGS-01 설정 홈 · 07 로그아웃 · 08 회원 탈퇴 | `GET /api/connections`, `POST /api/auth/logout`, `DELETE /api/users/me` | ✅ | ✅ 탈퇴 |
| 설정 | SETTINGS-02 카드 연결 관리 · 05 비밀번호 변경 | `GET /api/connections`, `DELETE /api/connections/{connectionId}`, 비밀번호 재설정 API | ✅ | ✅ 카드 연결 관리 |
| 설정 | SETTINGS-03 카드 정보 | `GET /api/cards/{cardId}/settings`, `PUT /api/connections/{connectionId}/auto-sync`, `PUT /api/cards/selection` | ✅ | ✅ (선택 변경 뒤 서버 재계산·변경 안내 11-30) |
| 설정 | SETTINGS-04 내 정보 · 06 알림 설정 | `GET`·`PATCH /api/users/me`, `GET`·`PUT /api/users/me/notification-settings` | ✅ | ✅ (11-30) |
| 설정 | 혜택 자료 기준일 | `GET /api/benefits/meta` | ✅ | ✅ (11-30) |
| 리포트 | REPORT-01~03 월간 요약·놓친 혜택·과거 비교 | `GET /api/reports/months`, `GET /api/reports?month=` | ✅ | ✅ (12-07, 11·12월 리포트) |

<details>
<summary>실제 계정 확인 기록 (2026-11-15 ~ 16)</summary>

- **실제 계정 확인 (2026-11-15)**: 로컬 백엔드(develop, Docker)와 폰으로 신한·NH·BC 실제 계정을 연결해 회원가입부터 PLAN-01까지 시연 모드 없이 확인했습니다. 흐름은 끝까지 동작하지만, 아래 두 가지로 플랜 결과(예상 혜택)가 매우 작게 나왔고 백엔드에 전달했습니다.
  - ~~신한카드는 보유카드 번호 끝자리가 `*`로 가려져 있어, 승인내역을 카드에 붙이지 못하고 모두 버립니다(저장 0건).~~ → **해결 (백엔드 #256)**: 가려진 자리는 빼고 비교하도록 바뀌어, 2026-11-16 다시 확인했을 때 신한 승인내역 127건이 모두 저장됐습니다(카드 못 찾음 0건).
  - BC 거래 대부분이 카드 상품 정보가 없는 카드(IBK 발급 BC카드)에 붙어 분석·혜택 계산에서 빠집니다. (2026-11-16 확인 때는 BC를 연결하지 않아 다시 확인하지 못함)
- 2026-11-16 확인에서는 신한 카드의 최근 거래가 10·11월에 없어 지난달 실적이 0원이라, 플랜 예산이 NH 카드 한 장에 배정됐습니다(예상 혜택 506원). 데이터대로의 결과입니다.
- 혜택 규칙은 아직 사람이 확인한 규칙이 없어, 확인할 때는 서버를 `BENEFIT_RULE_SELECTION=ALL`로 실행했습니다. Windows에서는 백엔드를 Docker로 실행합니다 ([backend/README.md](../../backend/README.md)).

</details>
