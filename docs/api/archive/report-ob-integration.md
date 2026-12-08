# 월간 리포트 O·B 계산 연결 메모

> **지난 기록입니다.** 재배분(O)·기존 방식(B) 계산기를 붙일 때(PR #422 이후)의 백엔드 작업 메모입니다. 지금은 응답에 연결돼 있고, 현재 형식은 [리포트](../report.md)를 따릅니다.

이 코드는 PR #422 (`back/feature/419-report-summary`)의 `ReportInput`, `AssignmentResult` 및 A 계산기 위에 추가한다. PR #422를 먼저 병합한다.

- B: `HabitBenefitCalculator.calculate(input, history)`는 가입 전 최대 3개월 거래의 업종별 최다 사용 카드(동률: 사용액, 카드 ID)를 이번 달 동일 거래에 적용한다. 업종 표본이 3건 미만이면 전체 최다 카드로 대체한다. `HabitHistory`는 백엔드 담당자가 가입 시각, 가입 전 거래, **이번 리포트 거래 ID별 승인 시점 사용 가능 카드 ID**를 채워 넘긴다. 현재 선택된 카드만으로 과거 사용 가능 여부를 추정하지 않는다. 이력·사용 가능 카드 정보가 없으면 `NO_BASELINE`과 `null` 금액을 반환한다.
- O: `ReallocationCalculator.calculate(input, Duration.ofSeconds(3), habit)`을 호출한다. A와 유효한 B의 배정을 모두 월 전체 혜택 계산기로 재검산하고 더 높은 값을 탐색의 시작점으로 쓴다. `fixed` 또는 업종 미확인 거래는 실제 카드에 남긴다. CP-SAT은 탐색용 건별 점수를 사용하고 최종 금액은 기존 혜택 계산기로 월 전체를 다시 계산한다. 복수 카드 결과는 `FEASIBLE`이며 **최적 보장 금액이 아니다**.
- 두 계산은 카드 상품별 규칙을 계산 시작 시 한 번씩 읽고, 계산기의 규칙 목록 인자를 사용한다. 3초 이하 요청에서 거래 수 × 후보 카드 수가 120을 넘으면 O는 최대 800ms 동안 월 전체 재계산으로 개선 배정을 찾고 `FEASIBLE`로 반환한다. 이 경우 CP-SAT을 시작하지 않으며 최적해나 추가 혜택 없음이 증명된 것은 아니다. 규칙 목록 인자를 무시하는 다른 `BenefitCalculator` 구현에서는 DB 조회 1회 보장이 성립하지 않는다.
- 결과가 없는 `FAILED`/`NO_BASELINE` 상태에는 금액을 0원으로 대신 표시하지 않는다. `AssignmentStatus.hasResult()` 확인 후 `null`로 전달한다.

## 남은 연결 작업

`MonthlyReportService`는 현재 A만 호출하며 응답의 `summary.expectedBenefit`은 `null`이다. REPORT-02 `missed`와 REPORT-03 `gap`도 응답에 없다. 서비스 담당자가 O·B 계산을 API 응답에 연결해야 한다. 현재 `ReportTransaction`에는 가맹점명이 없고 `TransactionAssignment`의 실적 미충족·한도 소진 플래그를 계산기가 제공하지 않아, 놓친 거래의 가맹점명과 원인별 금액은 정확히 만들 수 없다. 원천 거래와 계산기의 규칙별 차단 이유를 연결하기 전에는 이를 추정해 채우지 않는다.

프론트는 `FakeReportRepository`를 사용 중이다. 실제 API 교체와 `FEASIBLE`/계산 불가 상태 표시는 별도 연결이 필요하다. 이 브랜치만 병합해도 REPORT-01~03 전체 기능은 완성되지 않는다.

## 확인한 테스트

- Docker MySQL Testcontainers: `ReportApiTest`, `ReportInputLoaderTest`, `ReportDtoTest` 통과.
- 로컬 OR-Tools: `ReallocationCalculatorTest`의 월 한도, 고정 거래, 업종 미확인, 단일 후보 카드 사례와 기존 `SimpleBenefitCalculator`의 실제 규칙 재생 사례 통과.
- `HabitBenefitCalculatorTest`: 가입 전 카드 사용 패턴, 동률, 표본 부족, 차순위 카드, 고정·업종 미확인 거래, 월 한도, 기준 이력 부족 사례를 검사한다.
- `ReallocationCalculatorTest`: B 후보 하한, 카드 상품별 규칙 1회 조회, 시간 제한 문구, 60건·5장 거래의 제한 시간 내 완료를 검사한다. 큰 입력의 빠른 반환은 제한된 탐색 결과이며, 합성 계산기 기준 실행시간은 운영 DB 응답시간 보장이 아니다.
- 기존 `ForecastCpSatPlannerTest`, `CpSatPlanStrategyRunnerTest` 통과.
- Flutter SDK가 이 PC에서 확인되지 않아 앱 테스트는 실행하지 못했다.

노션 「05 report | 월간 리포트 기능 명세」의 공통 계산 기준을 브라우저에서 확인했다. B의 가입 전 패턴 정의와 A·B 배정의 O 후보 포함을 기준으로 했다.
