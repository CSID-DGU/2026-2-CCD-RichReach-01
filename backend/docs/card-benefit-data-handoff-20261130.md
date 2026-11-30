# 카드 혜택 데이터 반영 인수인계 (2026-11-30)

## 두 CSV의 역할

| 파일 | 대상 | 이번 반영 방식 |
| --- | --- | --- |
| `card_benefits_all.csv` | 카드 혜택 원본 3,709행, 기존 46개 컬럼 | 58개 `benefit_id`의 검토 수정값을 기존 행에 반영한다. 전체 CSV를 다시 적재하지 않는다. |
| `card_conditions_all.csv` | 원문에서 추출한 조건 11,188행 | 이번 버전에서 변경이 없는 참조본이다. 재적재하지 않는다. |

두 CSV는 각각 `stg_card_benefit`, `stg_card_condition`에 대응한다. 실제 추천 계산은 `stg_*`가 아니라 `card_products`, `benefit_rules`, `performance_tiers`를 조회한다. 따라서 혜택 CSV를 스테이징에 다시 넣는 것만으로 서비스 계산이 갱신되지는 않는다.

## GitHub SQL과 전달 ZIP

이 PR의 `backend/src/main/resources/db/migration/manual_20261130__reviewed_card_benefits.sql`은 기존 DB 담당자 전달본의 `sql/02_apply.sql`과 SQL 내용이 동일하다. `manual_` 파일명은 Flyway의 `V...__` 형식이 아니므로 **서버 시작 시 자동 실행되지 않는다**. DB 담당자가 개발 DB에서 사전 점검 후 직접 실행한다. 별도의 스키마 변경은 #342의 `V32__add_per_transaction_max_to_benefit_rules.sql`에 이미 포함되어 있다.

전체 자료는 `DB_담당자_전달용.zip`에 있다. ZIP에는 두 CSV, 변경 내역, 사전 점검·백업·적용·검증·복구 SQL과 상세 안내문이 들어 있다. GitHub PR은 실행할 SQL을 찾기 쉽게 보관한 것이며, ZIP의 나머지 절차를 대신하지 않는다.

## DB 담당자 실행 순서

1. 개발 DB인지 확인하고 Flyway V32 적용 여부를 확인한다.
2. ZIP의 `sql/05_적용전_활성현황.sql`, `sql/00_precheck.sql`을 실행한다. 예상값 3,709, 58, 82, 6이 맞지 않으면 중단한다.
3. ZIP의 `sql/01_backup_once.sql`을 **한 번만** 실행해 원본을 보존한다.
4. 이 PR의 `manual_20261130__reviewed_card_benefits.sql`을 직접 실행한다. ZIP의 `sql/02_apply.sql`과 같은 파일이므로 둘 중 하나만 실행한다.
5. ZIP의 `sql/03_verify.sql`, `sql/06_적용후_활성현황.sql`로 결과를 확인한다. 문제 발생 시 ZIP의 `sql/04_rollback.sql`을 검토하여 복구한다.

적용 SQL은 검토 수정 58개 ID를 기존 키로 갱신하고, 기존 로컬 검토에서 승인한 6개 일반 가맹점 규칙만 명시적으로 활성화한다. 폐기 438행, 독립 계산 대상이 아닌 구성행 1,745행, 검수 완료지만 계산 불가인 59행은 기록을 보존한 채 계산만 비활성화한다. 미검증 82행의 기존 값과 계산 활성 상태는 유지한다. BC 추가 9행은 이번 SQL과 3,709행 CSV에 포함되지 않는다.

현재 공용 DB에서 이 SQL을 직접 실행해 확인하지 않았다. 적용 전후 카드사별 활성 규칙·카드 수는 위 조회 SQL의 실제 결과를 기록한다. 기존 8개 CSV 전체 적재기를 다시 실행하면 미검증 82행을 포함한 기존 활성 상태가 달라질 수 있으므로 사용하지 않는다.
