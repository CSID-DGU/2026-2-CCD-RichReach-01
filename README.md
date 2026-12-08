# 카드루트 (CardRoute)

> 카드 혜택과 거래 내역을 바탕으로 **월간 소비 계획**을 세우고, **결제 전에 유리한 카드**를 추천하는 서비스
>
> **Team RichReach**

[프로젝트 소개](#프로젝트-소개) · [주요 기능](#주요-기능) · [화면](#화면) · [시스템 구성](#시스템-구성) · [기술 스택](#기술-스택) · [디렉터리 구조](#디렉터리-구조) · [실행 방법](#실행-방법) · [문서](#문서) · [협업 규칙](#협업-규칙) · [팀](#팀-richreach)

## 프로젝트 소개

카드마다 혜택 조건, 전월 실적, 월 한도가 달라서 어떤 카드로 결제해야 유리한지 판단하기 어렵습니다. 카드루트는 보유카드와 거래 내역을 연동해 세 가지를 돕습니다.

| | 무엇을 | 어떻게 |
|---|---|---|
| **월간 플랜** | 이번 달 업종별 예산을 어떤 카드에 얼마씩 쓸지 정리 | 지난 소비를 분석해 예산을 만들고, 예상 혜택이 최대가 되도록 카드에 배분 |
| **결제 전 카드 추천** | "카페에서 3만 원"처럼 물으면 혜택이 가장 크게 늘어나는 카드를 안내 | 이번 달 사용 내역 위에 결제 한 건을 더해 카드별로 늘어나는 혜택을 비교 |
| **월간 리포트** | 지난달 받은 혜택과 놓친 혜택, 더 받을 수 있었던 혜택을 확인 | 같은 거래를 카드에 다시 배분한 결과와 실제 사용을 비교 |

**지키는 원칙**

- **계산은 서버, 설명은 AI**: 카드 순위와 혜택 금액은 서버의 규칙 계산이 정하고, AI는 질문 해석과 설명만 맡습니다.
- **승인한 규칙만 사용**: 카드사 공개 자료에서 만든 혜택 규칙 중 사람이 확인한 규칙만 계산에 씁니다.
- **같은 입력, 같은 결과**: 같은 조건이면 항상 같은 추천이 나옵니다.

## 주요 기능

| 영역 | 기능 | 설명 |
|---|---|---|
| 계정 | 회원가입·로그인 | 이메일 가입, JWT 로그인과 토큰 재발급, 이메일 찾기, 비밀번호 재설정 |
| 카드 연동 | 카드사 연결·동기화 | CODEF로 카드사를 연결해 보유카드와 승인내역을 가져오고, 분석할 카드를 선택 |
| | 자동 동기화 | 자동 동기화를 켠 사용자의 거래를 매일 수집 (서버 설정 기본값은 꺼짐) |
| 월간 플랜 | 플랜 생성 | 업종별 예산을 카드에 배분(OR-Tools CP-SAT)하고 카드별·업종별 목표를 표시 |
| | 자동 재계산 | 새 거래, 업종 수정, 예정지출, 분석할 카드 변경, 카드사 연결 해제 때 이번 달 남은 기간의 플랜을 다시 계산하고 변경 내용을 안내 |
| | 예산 챗봇 | 대화로 업종별 예산을 조정하고 미리 본 뒤 확정 (서버 API 제공, 앱 화면은 없음) |
| | 새 달 예산 초안 | 이번 달 플랜이 없으면 지난달 예산으로 채운 초안 제공 |
| 홈·거래 | 거래내역 | 업종 자동 분류와 수정, 기간·카드·업종별 요약, 거래별 예상 혜택 |
| | 예정지출 | 예정된 지출을 추가·수정·삭제하면 플랜에 반영 |
| 카드 추천 | 카드 추천 | 업종과 금액으로 카드별 추가 혜택을 비교하고, 대안 카드와 결제 후 플랜 변화를 표시. 금액을 모르면 금액 구간별로 추천 |
| | 플랜 중심 추천 | 즉시 혜택이 가장 큰 카드와, 이번 달 플랜에서 그 업종 목표가 가장 많이 남은 카드를 함께 추천 |
| | 추천 채팅 | 자연어 질문에서 업종·금액·가맹점을 읽어 같은 계산을 호출. 브랜드가 필요한 업종은 브랜드를 되물음 |
| | 혜택 근거 | 계산에 쓴 규칙의 카드사 상품 페이지 원문을 발췌해 표시 |
| | 대화 기록 | 지난 추천 대화를 다시 보고 삭제 (기기에 저장) |
| | 시연용 결제 | 추천 카드로 결제한 거래를 거래내역에 더해 플랜 변화를 확인 (서버 설정으로 켬) |
| 리포트 | 월간 요약 | 그 달 받은 혜택, 플랜 대비 달성률, 가장 잘 활용한 카드·업종, 카드별 혜택 |
| | 놓친 혜택 | 다른 카드로 결제했다면 더 받았을 혜택과 원인, 해당 거래 목록 |
| | 과거 비교 | 기존 사용 방식과 최적 배분의 혜택 차이(Benefit Gap), 업종별 카드 변경 효과 |
| 설정 | 카드 연결 관리 | 카드사 연결 추가·해제, 카드별 정보, 자동 동기화, 플랜 분석 포함 여부 |
| | 계정·알림 | 내 정보와 이름 수정, 비밀번호 변경, 알림 설정, 로그아웃, 회원 탈퇴 |

> **혜택 금액은 예상값입니다.** 카드사가 지급을 확정한 금액이 아니라 승인된 규칙으로 계산한 값입니다. 정액·횟수·리터당·마일리지 혜택처럼 계산하지 않는 혜택이 있고, 계산할 수 있는 혜택이 없으면 안내 문구를 보여 줍니다.

## 화면

<table>
  <tr>
    <th width="25%">소비 분석·예산</th>
    <th width="25%">홈</th>
    <th width="25%">월간 플랜</th>
    <th width="25%">카드별 플랜 상세</th>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/screens/onboarding-budget.png" width="100%" alt="소비 분석·예산"></td>
    <td align="center"><img src="docs/images/screens/home.png" width="100%" alt="홈"></td>
    <td align="center"><img src="docs/images/screens/plan.png" width="100%" alt="월간 플랜"></td>
    <td align="center"><img src="docs/images/screens/plan-card.png" width="100%" alt="카드별 플랜 상세"></td>
  </tr>
  <tr>
    <td align="center">지난 소비로<br>업종별 예산 제안</td>
    <td align="center">이번 달 사용 현황과<br>최근 거래</td>
    <td align="center">카드별 목표와<br>업종별 권장 카드</td>
    <td align="center">목표 사용금액과<br>권장 업종</td>
  </tr>
  <tr>
    <th width="25%">카드 추천 · 질문</th>
    <th width="25%">카드 추천 · 결과</th>
    <th width="25%">리포트 · 월간 요약</th>
    <th width="25%">리포트 · 놓친 혜택</th>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/screens/recommend-chat.png" width="100%" alt="카드 추천 · 질문"></td>
    <td align="center"><img src="docs/images/screens/recommend-result.png" width="100%" alt="카드 추천 · 결과"></td>
    <td align="center"><img src="docs/images/screens/report-summary.png" width="100%" alt="리포트 · 월간 요약"></td>
    <td align="center"><img src="docs/images/screens/report-missed.png" width="100%" alt="리포트 · 놓친 혜택"></td>
  </tr>
  <tr>
    <td align="center">브랜드를 되묻고<br>금액 구간별로 추천</td>
    <td align="center">추천 카드, 예상 혜택,<br>추천 이유</td>
    <td align="center">받은 혜택과<br>카드별 혜택</td>
    <td align="center">놓친 원인과<br>해당 거래</td>
  </tr>
</table>

> 화면의 카드와 금액은 예시 데이터입니다.

## 시스템 구성

![시스템 구성도](docs/architecture/system-architecture.png)

```
Flutter 앱 ──HTTPS·JWT──▶ Nginx ──▶ Spring Boot API ──▶ MySQL
                                        ├──▶ CODEF      (카드사 연결, 보유카드·승인내역 수집)
                                        └──▶ OpenAI API (질문 해석, 결과 설명, 원문 검색)
```

| 구성 | 내용 |
|---|---|
| 서버 | AWS EC2에서 Docker Compose로 실행. EC2의 Nginx가 HTTPS를 받아 API 서버로 전달 |
| 데이터베이스 | AWS RDS (MySQL 8.4). 스키마는 Flyway로 관리 |
| AI | 별도 서버 없이 Spring 백엔드 안에서 OpenAI API 호출. 기본 모델은 `gpt-5-nano`(`OPENAI_MODEL`로 변경). [ai/README.md](ai/README.md) |
| CI | 빌드·테스트(JaCoCo 커버리지), OpenAPI 변경 비교, CodeQL, gitleaks, Trivy, 프론트 `flutter analyze`·`flutter test` |
| 배포 | `develop`에 머지되면 개발 서버에 자동 배포, 헬스체크 실패 시 롤백 |

패키지 구조와 데이터 흐름, ERD는 [백엔드 구조](docs/architecture/backend-structure.md)에 있습니다.

## 기술 스택

| 파트 | 기술 |
|---|---|
| 프론트엔드 | <img src="https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white"> <img src="https://img.shields.io/badge/Dart-0175C2?style=flat-square&logo=dart&logoColor=white"><br/><img src="https://img.shields.io/badge/Riverpod-0553B1?style=flat-square"> <img src="https://img.shields.io/badge/go__router-02569B?style=flat-square"> <img src="https://img.shields.io/badge/Dio-0175C2?style=flat-square"> <img src="https://img.shields.io/badge/flutter__secure__storage-455A64?style=flat-square"> <img src="https://img.shields.io/badge/flutter__svg-FFB13B?style=flat-square&logo=svg&logoColor=black"> |
| 백엔드 | <img src="https://img.shields.io/badge/Java_21-007396?style=flat-square&logo=openjdk&logoColor=white"> <img src="https://img.shields.io/badge/Spring_Boot_4-6DB33F?style=flat-square&logo=springboot&logoColor=white"> <img src="https://img.shields.io/badge/Gradle-02303A?style=flat-square&logo=gradle&logoColor=white"><br/><img src="https://img.shields.io/badge/Spring_Security-6DB33F?style=flat-square&logo=springsecurity&logoColor=white"> <img src="https://img.shields.io/badge/JWT-000000?style=flat-square&logo=jsonwebtokens&logoColor=white"> <img src="https://img.shields.io/badge/Spring_Data_JPA-6DB33F?style=flat-square&logo=spring&logoColor=white"> <img src="https://img.shields.io/badge/Lombok-BC4521?style=flat-square"> <img src="https://img.shields.io/badge/springdoc--openapi-85EA2D?style=flat-square&logo=swagger&logoColor=black"> <img src="https://img.shields.io/badge/Google_OR--Tools-4285F4?style=flat-square&logo=google&logoColor=white"> |
| 데이터베이스 | <img src="https://img.shields.io/badge/MySQL_8.4-4479A1?style=flat-square&logo=mysql&logoColor=white"> <img src="https://img.shields.io/badge/Flyway-CC0200?style=flat-square&logo=flyway&logoColor=white"> |
| 외부 API | <img src="https://img.shields.io/badge/CODEF-0064FF?style=flat-square"> <img src="https://img.shields.io/badge/OpenAI_API-412991?style=flat-square"> |
| 인프라·CI | <img src="https://img.shields.io/badge/AWS_EC2-FF9900?style=flat-square"> <img src="https://img.shields.io/badge/AWS_RDS-527FFF?style=flat-square"> <img src="https://img.shields.io/badge/Docker-2496ED?style=flat-square&logo=docker&logoColor=white"> <img src="https://img.shields.io/badge/Docker_Compose-2496ED?style=flat-square&logo=docker&logoColor=white"> <img src="https://img.shields.io/badge/Nginx-009639?style=flat-square&logo=nginx&logoColor=white"> <img src="https://img.shields.io/badge/GitHub_Actions-2088FF?style=flat-square&logo=githubactions&logoColor=white"> <img src="https://img.shields.io/badge/CodeRabbit-FF570A?style=flat-square&logo=coderabbit&logoColor=white"><br/><img src="https://img.shields.io/badge/CodeQL-2F4F8F?style=flat-square&logo=github&logoColor=white"> <img src="https://img.shields.io/badge/Gitleaks-8A2BE2?style=flat-square"> <img src="https://img.shields.io/badge/Trivy-1904DA?style=flat-square&logo=trivy&logoColor=white"> <img src="https://img.shields.io/badge/Dependabot-025E8C?style=flat-square&logo=dependabot&logoColor=white"> |
| 테스트 | <img src="https://img.shields.io/badge/JUnit_5-25A162?style=flat-square&logo=junit5&logoColor=white"> <img src="https://img.shields.io/badge/Testcontainers-291A3F?style=flat-square"> <img src="https://img.shields.io/badge/JaCoCo-C2185B?style=flat-square"> <img src="https://img.shields.io/badge/flutter_test-02569B?style=flat-square&logo=flutter&logoColor=white"> |
| 디자인 | <img src="https://img.shields.io/badge/Figma-F24E1E?style=flat-square&logo=figma&logoColor=white"> |
| 협업 도구 | <img src="https://img.shields.io/badge/GitHub-181717?style=flat-square&logo=github&logoColor=white"> <img src="https://img.shields.io/badge/Notion-000000?style=flat-square&logo=notion&logoColor=white"> <img src="https://img.shields.io/badge/Discord-5865F2?style=flat-square&logo=discord&logoColor=white"> <img src="https://img.shields.io/badge/Google_Drive-4285F4?style=flat-square&logo=googledrive&logoColor=white"> |

## 디렉터리 구조

```
.
├── frontend/                  Flutter 앱 (Android, iOS)
│   └── lib/
│       ├── app/               라우팅, 앱 설정
│       ├── core/              네트워크, 테마, 공통 위젯
│       └── features/          auth, onboarding, home, plan, recommendation, report, settings
├── backend/                   Spring Boot API 서버
│   └── src/main/java/com/richreach/
│       ├── auth/  user/       계정, 인증, 내 정보, 알림 설정, 탈퇴
│       ├── codef/             카드사 연동, 동기화
│       ├── card/  benefit/    카드 상품, 혜택 규칙, 혜택 계산
│       ├── transaction/       거래내역, 업종 분류
│       ├── plan/              월간 플랜, 배분 최적화
│       ├── plannedexpense/    예정지출
│       ├── recommendation/    결제 전 추천, 추천 채팅
│       ├── report/            월간 리포트
│       ├── demo/              시연용 카드·거래 데이터 (로컬 DB)
│       └── global/            보안, 예외, 공통 응답, 로깅
├── ai/                        AI 연동 안내
├── docs/                      API 문서, 구조, 알고리즘, 협업 규칙
├── ops/                       서버 운영 스크립트 (알림, 디스크 점검)
├── .github/                   이슈·PR 템플릿, CI
├── docker-compose.yml         로컬 실행 (MySQL, backend)
└── docker-compose.dev.yml     AWS 개발 서버
```

## 실행 방법

### 사전 준비

| 대상 | 필요한 것 |
|---|---|
| 백엔드 | Docker Desktop |
| 프론트엔드 | Flutter 3.47.6 (stable), Dart 3.13.5 |
| 기기 | Android Studio 에뮬레이터 또는 실기기 (iOS는 macOS와 Xcode) |

### 1. 백엔드

처음 실행하기 전의 설정(환경 변수 등)은 [backend/README.md](backend/README.md)를 따라 준비합니다.

```bash
docker compose up -d --build
```

- 헬스체크: http://localhost:8080/actuator/health
- Swagger UI: http://localhost:8080/swagger-ui.html
- Windows에서는 OR-Tools 문제 때문에 Docker로 실행합니다.

### 2. 프론트엔드

```bash
cd frontend
flutter pub get
flutter run                                  # 가짜 데이터로 실행 (기본, 서버 필요 없음)
flutter run --dart-define=USE_FAKE_API=false # 로컬 백엔드에 연결
```

서버 주소 변경, 실기기 연결, APK 빌드는 [frontend/README.md](frontend/README.md)를 참고하세요.

### 3. 테스트

```bash
cd backend && ./gradlew test          # Docker 필요 (Testcontainers)
cd frontend && flutter analyze && flutter test
```

- Windows에서는 OR-Tools 문제로 백엔드의 CP-SAT 관련 테스트가 실패합니다. 백엔드 테스트는 Linux에서 도는 CI가 기준입니다.

## 문서

| 문서 | 내용 |
|---|---|
| [문서 안내](docs/README.md) | `docs` 폴더 구성과 찾는 문서 바로가기 |
| [API 문서](docs/api/README.md) | 화면 흐름별 API 문서 목록과 연동 현황 |
| [API 명세 (OpenAPI)](docs/api/openapi.json) | 전체 REST API |
| [백엔드 구조](docs/architecture/backend-structure.md) | 패키지 역할, 의존 방향, 데이터가 추천으로 이어지는 흐름, 시스템 구성도와 ERD |
| [카드 배분 알고리즘](docs/algorithm/card-allocation.md) | 월간 플랜 최적화(CP-SAT)와 결제 한 건 추천 계산 |
| [백엔드 안내](backend/README.md) | 로컬 실행, 개발 서버(AWS) 배포, 테스트 |
| [프론트엔드 안내](frontend/README.md) | 실행 옵션, 서버 연결, 폴더 구조, 개발용 기능, 화면 목록 |
| [AI 연결](ai/README.md) | 백엔드 안의 AI 호출 코드와 범위 |
| [서버 운영](ops/README.md) | 알림과 디스크 점검 스크립트 |

## 협업 규칙

| 규칙 | 요약 |
|---|---|
| [브랜치](docs/convention/branch.md) | `{파트}/{종류}/{이슈번호}-{요약}` (예: `front/feature/8-login-screen`) |
| [커밋 메시지](docs/convention/commit.md) | `<type>: <제목>` (예: `feat: 카드 등록 API 추가`) |
| [이슈·PR](docs/convention/issue-pr.md) | `[종류] 제목`, 파트 라벨 + 종류 라벨, 담당자 등록 |

```
main      운영/배포 기준 브랜치 (develop에서 PR로만 반영)
└ develop 개발 통합 브랜치 (기본 브랜치)
   └ back/feature/*, front/fix/*, ai/* ... 작업 브랜치 (파트 접두어 필수)
```

## 팀 RichReach

| [어수빈](https://github.com/EoSubeen) | [강서현](https://github.com/seohyunk09) | [박지현](https://github.com/jihyeonpark5) | [이영민](https://github.com/0min22) |
|:---:|:---:|:---:|:---:|
| [<img src="https://avatars.githubusercontent.com/u/165251165?v=4" width="150"><br/>](https://github.com/EoSubeen) | [<img src="https://avatars.githubusercontent.com/u/180945392?v=4" width="150"><br/>](https://github.com/seohyunk09) | [<img src="https://avatars.githubusercontent.com/u/144185782?v=4" width="150"><br/>](https://github.com/jihyeonpark5) | [<img src="https://avatars.githubusercontent.com/u/190470391?v=4" width="150"><br/>](https://github.com/0min22) |
| 팀장 | 팀원 | 팀원 | 팀원 |
