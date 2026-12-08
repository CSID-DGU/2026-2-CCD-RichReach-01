# 백엔드 구조

처음 이 저장소를 보는 사람이 코드를 읽기 전에 전체 그림을 잡도록 돕는 문서입니다. 패키지가 무엇을 맡는지, 서로 어느 방향으로 의존하는지, 추천이 어떻게 만들어지는지를 순서대로 설명합니다.

- 시스템 구성: [system-architecture.png](system-architecture.png)
- 데이터 모델: [erd.png](erd.png) (Flyway V1~V36 기준)
- 카드 배분 계산의 세부: [../algorithm/card-allocation.md](../algorithm/card-allocation.md)
- API 명세: [../api/README.md](../api/README.md)

## 1. 시스템 구성

![시스템 구성](system-architecture.png)

| 구성 | 역할 |
|---|---|
| Flutter 앱 | 사용자 화면. 토큰은 `flutter_secure_storage`에 저장하고 API는 Bearer JWT로 호출합니다. |
| Spring Boot 4 / Java 21 | API 서버. Docker 컨테이너 하나로 AWS EC2에서 Docker Compose로 실행합니다. |
| AWS RDS (MySQL 8) | 데이터 저장소. SSL 연결이 필수이고 스키마는 Flyway가 관리합니다. |
| CODEF | 카드사 승인 거래 조회 (개발 서버). |
| OpenAI | 채팅 질문 해석과 플랜 설명. 카드와 금액은 정하지 않습니다. |
| Gmail SMTP | 인증 메일 발송. |
| Discord | 배포 결과, 디스크 점검, 프론트 CI 실패 알림. |

## 2. 패키지 구조

소스는 `backend/src/main/java/com/richreach/` 아래에 도메인 단위로 나뉩니다. 도메인 패키지는 대개 `controller`, `service`, `repository`, `entity`, `dto`로 구성됩니다.

| 패키지 | 맡는 일 |
|---|---|
| `auth` | 회원가입, 로그인, 토큰 발급·재발급, 비밀번호 재설정, 이메일 찾기 |
| `user` | 내 정보, 알림 설정, 회원 탈퇴 |
| `codef` | 카드사 연결, 승인 거래 수집·동기화, 자동 동기화 스케줄러, 연결 해제 |
| `card` | 보유 카드, 카드 상품, 혜택 규칙 조회, 전월실적, 분석 대상 카드 선택 |
| `benefit` | 혜택 계산기. 규칙과 소비를 받아 혜택 금액을 계산합니다. |
| `transaction` | 거래 저장, 업종 분류, 거래 요약, 거래별 혜택 미리보기 |
| `plan` | 월간 플랜 생성·재계산·조회, 배분 최적화(CP-SAT), 플랜 채팅 |
| `plannedexpense` | 예정지출 등록·조회 |
| `recommendation` | 결제 전 추천, 추천 채팅 |
| `report` | 월간 리포트. 실제 혜택, 습관 대비, 재배분 시뮬레이션 |
| `demo` | 시연용 카드·거래 데이터. 로컬 환경에서만 동작합니다. |
| `global` | 보안, 예외, 공통 응답, 로깅, OpenAI 클라이언트, 도메인 이벤트 |

### 의존 방향

```
              ┌───────────────────────────────────────┐
              │  recommendation   report   plan       │   ← 결과를 만드는 층
              └───────────────┬───────────────────────┘
                              ▼
        ┌──────────────────────────────────────────┐
        │  transaction        benefit        card  │   ← 계산·데이터 층
        └───────────────┬──────────────────────────┘
                        ▼
              ┌──────────────────────┐
              │  codef   auth   user │              ← 외부 연동·계정 층
              └──────────┬───────────┘
                         ▼
                      global                          ← 모두가 쓰는 공통
```

- 위쪽 패키지가 아래쪽 패키지를 씁니다. 반대 방향 참조는 만들지 않는 것이 원칙입니다.
- `global/event`의 도메인 이벤트(`TransactionsChangedEvent`, `PlannedExpensesChangedEvent`, `CardSelectionChangedEvent`)는 의도적으로 `global`에 있습니다. 거래·예정지출·카드 선택을 바꾸는 쪽이 `plan`을 몰라도 되도록, 발행하는 쪽과 받는 쪽(`plan`) 사이를 이벤트로 끊어 둔 것입니다.
- 현재 `card ↔ codef`, `transaction ↔ codef`, `user → codef`에는 서로를 참조하는 부분이 남아 있습니다. 정리 계획은 [6. 알려진 구조 부채](#6-알려진-구조-부채)를 보세요.

## 3. 데이터 흐름

카드사에서 거래를 가져와 추천으로 이어지는 큰 흐름입니다.

```mermaid
flowchart TD
    codef["CODEF"]
    collect["승인 거래 수집"]
    save["거래 저장 · 업종 분류<br/>(transaction)"]
    table[("card_transactions")]
    plan["월간 플랜 재계산<br/>(plan)"]

    codef -->|"① 연결 · 동기화 (codef)"| collect
    collect --> save
    save --> table
    table -->|"거래 변경 이벤트 (global/event)"| plan
```

1. **연결·동기화 (`codef`):** 사용자가 카드사를 연결하면 승인 거래를 수집합니다. 매일 06:00 자동 동기화는 기본으로 꺼져 있고 환경변수로 켭니다.
2. **저장·분류 (`transaction`):** 가맹점 이름을 업종으로 분류해 `card_transactions`에 저장합니다. 사용자가 업종을 고치면 `category_override`에 남습니다.
3. **재계산 알림:** 거래, 예정지출, 카드 선택이 바뀌면 이벤트가 발행되고, `plan`이 이번 달 플랜만 다시 계산합니다.

## 4. 추천은 어떻게 만들어지는가

```mermaid
flowchart LR
    subgraph prepare["① 데이터 준비 (재료를 모은다)"]
        tx["CODEF 카드 거래<br/>(승인 내역 수집)"]
        rule["카드 혜택 규칙<br/>(원문 → 검토 → 승인)"]
    end

    subgraph calc["② 혜택 계산 (소비를 업종으로 나눠 카드별 혜택을 계산)"]
        classify["업종 분류<br/>(가맹점 → 업종)"]
        engine["혜택 계산 엔진<br/>· 승인된 규칙만 사용<br/>· 건별 최소금액<br/>· 월 한도, 전월실적"]
    end

    subgraph recommend["③ 사용자에게 추천 (두 가지 방식)"]
        pay["A. 결제 전 추천<br/>지금 이 결제, 어느 카드가 유리?"]
        monthly["B. 월간 플랜<br/>이번 달 업종별로 어느 카드를 쓸까?"]
    end

    tx --> classify
    rule --> classify
    classify --> engine
    engine --> pay
    engine --> monthly
```

### ① 데이터 준비

- **소비:** CODEF로 수집한 승인 거래를 업종으로 분류해 저장합니다.
- **혜택 규칙:** 카드사 원문을 `stg_*` 테이블에 모으고, 사람이 원문과 대조해 승인한 규칙만 최종 `benefit_rules`에서 계산에 씁니다. 설정 `richreach.benefit.rule-selection`의 기본값 `READY_ONLY`가 승인된 규칙만 쓰게 합니다. `ALL`은 개발·시연용이며, 이때 결과는 참고용(`confirmedOnly=false`)으로 표시됩니다.

### ② 혜택 계산

- 구현은 `benefit` 패키지의 `BenefitCalculator`(인터페이스)와 `SimpleBenefitCalculator`(기본 구현)입니다. 계산식은 `BenefitMath`, 거래 단위 계산은 `PurchaseBenefitMath`에 있습니다.
- 카드 상품의 규칙에서 해당 업종의 혜택률을 적용하고, 건별 최소금액, 월 한도(공유 한도 포함), 전월실적 구간을 반영합니다.
- 같은 입력이면 항상 같은 결과를 내고, DB를 바꾸지 않습니다.
- 계산하지 않는 혜택이 있습니다(정액, 횟수, 리터당, 마일리지 등). 이런 경우 결과의 `notes`에 남깁니다.

### ③-A 결제 전 추천 (`recommendation`)

- 입력은 업종과 금액입니다. 분석 대상으로 고른 보유 카드마다, 이번 달 승인 거래를 순서대로 재생한 뒤 이번 결제 한 건을 더해 늘어나는 혜택을 계산합니다.
- 늘어나는 혜택이 큰 순으로 정렬하고, 같으면 보유 카드 ID가 작은 쪽이 먼저입니다.
- 금액 없이 물으면 5천원, 2만원, 5만원 세 구간별 최적 카드를 보여 줍니다.
- 양수 혜택이 있는 카드가 없으면 "현재 확인된 규칙으로 계산할 수 있는 혜택이 없다"는 안내를 줍니다.
- 채팅 추천은 OpenAI가 질문에서 업종과 금액만 읽습니다. **카드와 순위, 문구는 서버가 정하고, 모델은 결정에 관여하지 않습니다.**

### ③-B 월간 플랜 (`plan`)

1. 지난 소비로 업종별 소비 프로필을 만들고, 예산을 업종별로 나눕니다(최대 잔여법).
2. OR-Tools CP-SAT이 결제를 여러 카드로 쪼개지 않는 조건에서 총 예상 혜택이 최대가 되도록 업종별 카드 배분을 풉니다.
3. 결과를 다시 `BenefitCalculator`로 검산한 뒤 `monthly_plans`, `plan_card_allocations`에 저장합니다.
4. 생성은 비동기입니다. 요청하면 `jobId`를 받고 상태를 조회합니다. 같은 요청이 진행 중이면 같은 `jobId`를 돌려줍니다.
5. 이후 거래가 바뀌면 이번 달 플랜의 남은 기간만 다시 계산하고, 실패해도 이전 플랜은 그대로 남습니다.

### 이 프로젝트가 지키는 원칙

1. 추천은 규칙 계산이 정합니다. AI는 문장을 해석하는 데만 씁니다.
2. 사람이 승인한 혜택 규칙만 계산에 씁니다.
3. 같은 입력이면 같은 추천이 나옵니다.
4. 소비 금액은 로그에 남기지 않습니다.

## 5. 인증과 보안

- Spring Security와 JWT(액세스 30분, 리프레시 14일), 비밀번호는 BCrypt입니다.
- 리프레시 토큰은 해시만 저장하고(`refresh_tokens`), 로그인 실패가 쌓이면 잠금 처리합니다.
- CODEF 연결 ID는 암호화해 저장합니다.
- 설정과 비밀값은 환경변수로만 주입하고 저장소에 두지 않습니다. 저장소에는 gitleaks와 CodeQL 검사가 돌아가고, 배포 이미지는 Trivy로 취약점을 검사합니다.

## 6. 알려진 구조 부채

기능은 정상이지만 유지보수를 위해 다듬을 곳입니다.

| 항목 | 현재 | 방향 |
|---|---|---|
| 패키지 순환 | `card ↔ codef`(카드사 enum `CardCompany`와 조회 서비스), `transaction ↔ codef`, `user → codef`(탈퇴 시 연결 해제) | enum은 공용 위치로 옮기고, 나머지는 이벤트나 작은 인터페이스로 끊기 |
| 인자 많은 메서드 | `TransactionBenefitService.preview(...)` 오버로드가 4단 | 요청 객체 하나로 묶기 |
| 큰 서비스 | `ManualRecommendationService` 432줄 | 후보 선정·순위와 문구 생성 분리 |
| 큰 패키지 | `plan` 72개 파일, `plan/service`에 23개 | 생성·재계산·조회·채팅 하위 패키지로 분리 |

## 7. 테스트와 CI

- 테스트는 JUnit 5, 통합 테스트는 Testcontainers(MySQL)를 씁니다. Docker가 실행 중이어야 합니다.
- OR-Tools 네이티브 라이브러리 문제로 **Windows에서는 CP-SAT 관련 테스트가 실패합니다.** 이 부분은 Linux에서 도는 CI가 기준입니다.
- CI는 빌드·테스트(JaCoCo 커버리지 측정 포함), OpenAPI 변경 비교(oasdiff), CodeQL, gitleaks, Trivy(이미지 취약점)를 실행합니다. `develop`에 머지되면 EC2에서 자동 배포하고, 헬스체크가 실패하면 롤백하며, 결과는 Discord로 알립니다.
- 테스트 커버리지는 JaCoCo로 측정합니다. CI 실행 요약에 표가 나오고, 상세 리포트는 `jacoco-report` 아티팩트로 받을 수 있습니다. 2026-12-08 기준 라인 93.9%, 분기 80.8%, 메서드 95.9%입니다. 수치는 현황 파악용이며 기준 미달로 빌드를 실패시키지는 않습니다. 비율이 상대적으로 낮은 곳은 계획 최적화(`plan.optimizer`)의 예외·경계 분기와 스테이징 CSV 적재(`card.staging`)입니다.
