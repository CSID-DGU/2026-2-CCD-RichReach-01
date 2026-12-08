# 월간 리포트 백엔드 후속 수정: 프론트 확인 사항

> **지난 기록입니다.** 내용은 [리포트](../report.md)에 반영했습니다.

기존 `GET /api/reports?month=yyyy-MM` 경로와 A/B/O·카드 전환 응답 구조는 유지합니다.

- `dataStatus.collectedThrough`가 추가됩니다. 활성 카드사 전체가 공통으로 수집을 마친 마지막 날짜이며, 확인되지 않으면 `null`입니다. 진행 중인 달은 그날까지 수집이 끝났을 때 `collectionState=COMPLETE`가 될 수 있습니다. `dataStatus.partial`은 진행 중인 달에는 계속 `true`입니다.
- 전월실적을 모르는 카드가 있어도, 계산 가능한 다른 카드의 `summary.receivedBenefit`, `summary.cards`, `summary.categories`는 부분 합계로 내려옵니다. 해당 카드의 혜택은 `null`이며, 확인된 0원과 구분해야 합니다. `dataStatus.calculatedCount`는 확인 가능한 거래만 셉니다.
- 비교에 필요한 정보가 부족하면 `comparison.additionalBenefit`, `missedBenefit.amount` 및 원인별 금액은 계속 `null` 또는 빈 목록입니다. 이때 `comparison.actualBenefit`에는 확인 가능한 A 부분 합계가 있을 수 있으므로, 이 값만으로 O와의 차액을 계산하지 마세요.
- `missedBenefit.comparedTransactionCount`(N)와 `betterTransactionCount`(K)가 추가됩니다. 비교 불가일 때 둘 다 `null`입니다.
- `summary.receivedBenefit` 등은 카드사가 지급을 확정한 금액이 아니라 현재 승인된 규칙으로 계산한 예상 혜택입니다.

리포트 외 API와 프론트 화면 코드는 수정하지 않았습니다. 규칙 버전이나 거래별 적용 조건은 현재 서버 자료만으로 확정해 보내지 않았습니다.
