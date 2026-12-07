# 공통 약속

모든 API가 따르는 응답 형식·표기·인증과, API 명세를 보는 방법, 실제 서버로 확인하는 방법을 정리합니다.

## 형식과 표기

| 항목 | 약속 | 비고 |
|---|---|---|
| 응답 형식 | `ApiResponse` (`success`, `code`, `message`, `data`) | 아래 예시는 `data` 부분만 적음 |
| 경로 | `/api/...` | 인증 경로도 `/api/auth/...` (Q9) |
| 필드 이름 | camelCase (`cardName`) | |
| 날짜 | `2026-10-11` | |
| 날짜+시간 | `2026-10-11T14:30:00+09:00` | |
| 월 | `2026-10` (`yyyy-MM`) | `?month=2026-10` |
| 전화번호 | 하이픈 없이 숫자만 (`01012345678`) | 화면에는 `010-1234-5678` (Q10) |
| 금액 | 원 단위 정수 (`820000`) | |
| 비율 | 0~100 정수 (`28`) | |
| enum | 대문자 문자열 (`"SHINHAN"`, `"CREDIT"`) | 화면 이름은 프론트가 매핑 |
| 인증 | `Authorization: Bearer <accessToken>` | 회원가입·로그인·계정 찾기 외 모든 API |
| 오래 걸리는 작업 | 작업 시작 → `jobId` → 1~2초마다 상태 조회 | 카드 동기화, 플랜 생성 (Q2) |
| 오류 | `code`로 구분 (`AUTH-xxx`, `CONN-xxx`, `TRANS-xxx`, `PLAN-xxx`, `COMMON-400`) | `message`는 화면에 그대로 보여줘도 되는 문구 |

## API 명세 보기

- **서버 없이 보기**: [openapi.json](openapi.json)에 백엔드의 OpenAPI 명세가 있습니다. (백엔드 #217)
  - [editor.swagger.io](https://editor.swagger.io)나 Postman에 `openapi.json`을 불러옵니다.
  - 또는 `npx serve docs/api`로 띄운 뒤 `index.html`을 엽니다. (파일을 직접 열면 브라우저 보안 때문에 JSON을 읽지 못할 수 있습니다.) 실제 호출(Try it out)은 꺼져 있습니다.
- **서버를 띄웠다면**: `http://localhost:8080/swagger-ui.html`이 항상 최신입니다.
- `openapi.json`은 백엔드가 API를 바꿀 때 PR마다 갱신하는 파일입니다. 그래도 **최신이 아닐 수 있으니** 다르면 서버의 Swagger와 백엔드 코드를 기준으로 합니다.
  - 갱신 방법(백엔드): `backend` 폴더에서 Windows는 `./gradlew.bat test --tests "com.richreach.global.config.SwaggerApiDocsTest"`, Mac·Linux는 `sh ./gradlew test --tests "com.richreach.global.config.SwaggerApiDocsTest"`를 실행한 뒤 `backend/build/openapi/openapi.json`을 `docs/api/openapi.json`에 덮어씁니다. (Docker 필요)
  - 갱신을 빠뜨리면 PR의 Backend CI가 경고하고, base 브랜치 명세와 비교해 호환이 깨지는 변경(필드 삭제, 타입·필수 여부 변경)도 실행 요약에 보여 줍니다. 머지를 막지는 않습니다.

## 실제 서버로 확인하기 (`USE_FAKE_API=false`)

- **공용 DB로 서버를 실행할 때**는 `SPRING_FLYWAY_ENABLED=false`로 실행합니다. (DB 구조 변경은 백엔드 담당이 적용합니다.)
- **내 PC의 로컬 DB로 확인하기**: [backend/README.md](../../backend/README.md)의 **"방법 A"** 를 따릅니다.
  - `.env`에 `MYSQL_PASSWORD`, `MYSQL_ROOT_PASSWORD`, `DATA_ENCRYPTION_KEY`를 채웁니다. (로컬 DB 전용이라 값은 각자 달라도 됩니다.)
  - 로컬 DB에서는 Flyway를 켠 기본값으로 실행합니다. 처음 실행하면 마이그레이션이 자동 적용되어 1~3분 걸립니다.
  - `JWT_SECRET`을 비우면 임시 키로 시작하고, 서버를 다시 켜면 기존 로그인이 풀립니다.
- **카드 연결 없이 거래·분석·플랜 확인하기 (시연 데이터)**: `DEMO_SEED_ON_STARTUP=true`, `DEMO_SEED_USER_EMAIL=<가입한 이메일>`로 실행하면 보유카드와 최근 7개월 거래가 만들어집니다. (로컬 DB 전용, 다시 만들 때 `DEMO_SEED_RESET=true`)
  - 카드 상품 데이터(`STAGING_LOAD_ON_STARTUP`)가 없으면 시연 카드는 **분석할 수 없는 카드**로 만들어져 ONB-04에서 고를 수 없습니다.
  - 확인된 혜택 규칙이 없으면 예상 혜택이 0원입니다. 시연할 때는 `BENEFIT_RULE_SELECTION=ALL`로 실행합니다.
- 서버 주소 기본값은 `http://localhost:8080` (에뮬레이터에서는 `http://10.0.2.2:8080`)입니다.

## enum

**카드사 (`CardCompany`)**: `KB`(KB국민카드), `HYUNDAI`(현대카드), `NH`(NH농협카드), `CITI`(씨티카드), `WOORI`(우리카드), `BC`(BC카드), `SHINHAN`(신한카드)

**카드 종류 (`cardType`)**: `CREDIT`(신용), `CHECK`(체크), `UNKNOWN`(알 수 없음)

**분석 가능 여부 (`analysisStatus`)**: `AVAILABLE`(분석 가능), `UNAVAILABLE`(분석 불가, 카드 상품과 매칭되지 않음)

**업종 (`SpendingCategory`)**: 화면에는 아래 11개를 이 순서로 보여줍니다. (Q5, 백엔드 #190)

| 코드 | 화면 이름 | 포함 업종 예시 |
|---|---|---|
| `DINING` | 음식·배달 | 음식점, 배달앱 |
| `CAFE` | 카페 | 커피전문점, 베이커리 |
| `CONVENIENCE_STORE` | 편의·마트 | 편의점, 슈퍼마켓, 대형마트 |
| `SHOPPING` | 쇼핑 | 온라인쇼핑, 백화점, 의류·잡화 |
| `TRANSPORT` | 교통 | 버스, 지하철, 택시, 철도 |
| `FUEL_VEHICLE` | 주유·차량 | 주유, 충전, 자동차 관련 |
| `LIFE_HEALTH` | 생활·건강 | 병원, 약국, 뷰티, 반려동물 |
| `TELECOM_SUBSCRIPTION` | 정기결제 | 통신, 공과금, 구독, 보험 |
| `CULTURE_TRAVEL` | 문화·여행 | 영화, 공연, 여행, 숙박 |
| `EDUCATION` | 교육·도서 | 학원, 서점 |
| `ETC` | 기타 | 그 밖의 업종, 미분류 |

- 응답의 업종 목록은 항상 이 순서입니다. 앱이 모르는 코드는 "기타"로 보여줍니다.
