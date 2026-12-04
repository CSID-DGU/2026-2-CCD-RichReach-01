# 월간 리포트 O·B 계산 연결 메모

이 코드는 PR #422 (`back/feature/419-report-summary`)의 `ReportInput`, `AssignmentResult` 및 A 계산기 위에 추가한다. PR #422를 먼저 병합한다.

- O: `ReallocationCalculator.calculate(input, Duration.ofSeconds(3))`를 호출한다. 분석 대상 카드 사이에서 거래를 옮기되, `fixed` 또는 업종 미확인 거래는 실제 카드에 남긴다. CP-SAT은 탐색용 건별 점수를 사용하고 최종 금액은 기존 `BenefitCalculator.calculatePurchases`로 월 전체를 다시 계산한다. 복수 카드 결과는 `FEASIBLE`이며 **최적 보장 금액이 아니다**.
- B: `HabitBenefitCalculator.calculate(input)`은 명세의 “실제로 쓴 카드 그대로”를 A 계산기와 같은 방식으로 돌려준다. 사용 전 습관을 별도 시점에서 추정하는 기능은 이 입력에 없으며, B를 다른 뜻으로 정의하면 이 클래스를 사용하면 안 된다.
- 결과가 없는 `FAILED`/`NO_BASELINE` 상태에는 금액을 0원으로 대신 표시하지 않는다. `AssignmentStatus.hasResult()` 확인 후 `null`로 전달한다.

## 남은 연결 작업

`MonthlyReportService`는 현재 A만 호출하며 응답의 `summary.expectedBenefit`은 `null`이다. REPORT-02 `missed`와 REPORT-03 `gap`도 응답에 없다. 서비스 담당자가 O·B 계산을 API 응답에 연결해야 한다. 현재 `ReportTransaction`에는 가맹점명이 없고 `TransactionAssignment`의 실적 미충족·한도 소진 플래그를 계산기가 제공하지 않아, 놓친 거래의 가맹점명과 원인별 금액은 정확히 만들 수 없다. 원천 거래와 계산기의 규칙별 차단 이유를 연결하기 전에는 이를 추정해 채우지 않는다.

프론트는 `FakeReportRepository`를 사용 중이다. 실제 API 교체와 `FEASIBLE`/계산 불가 상태 표시는 별도 연결이 필요하다. 이 브랜치만 병합해도 REPORT-01~03 전체 기능은 완성되지 않는다.

## 확인한 테스트

- Docker MySQL Testcontainers: `ReportApiTest`, `ReportInputLoaderTest`, `ReportDtoTest` 통과.
- 로컬 OR-Tools: `ReallocationCalculatorTest`의 월 한도, 고정 거래, 업종 미확인, 단일 후보 카드 사례와 기존 `SimpleBenefitCalculator`의 실제 규칙 재생 사례 통과.
- `HabitBenefitCalculatorTest`: 기존 방식 B가 실제로 사용한 카드와 전월실적 기준을 유지하는 사례 통과.
- 기존 `ForecastCpSatPlannerTest`, `CpSatPlanStrategyRunnerTest` 통과.
- Flutter SDK가 이 PC에서 확인되지 않아 앱 테스트는 실행하지 못했다.

노션 원본 페이지는 현재 연결된 Notion 계정에서 `object_not_found`였고 브라우저 제어 도구는 `Transport closed`여서 직접 열람하지 못했다. 여기 적은 기능 대조는 저장소 `docs/api/report.md`와 #419 코드 기준이다.
