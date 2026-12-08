# 문서

카드루트 저장소의 문서 모음입니다. 실행 방법은 각 파트의 README([backend](../backend/README.md), [frontend](../frontend/README.md), [ai](../ai/README.md))에 있습니다.

## 폴더

```
docs/
├── api/            화면 흐름별 API 문서, OpenAPI 명세
│   └── archive/    지난 제안과 작업 메모 (현재 기준 아님)
├── architecture/   백엔드 구조, 시스템 구성도, ERD
├── algorithm/      카드 배분 알고리즘
└── convention/     브랜치·커밋·이슈·PR 규칙
```

## 무엇을 찾나요?

| 찾는 것 | 문서 |
|---|---|
| 화면이 어떤 API를 쓰는지, 연동이 어디까지 됐는지 | [API 문서 목록과 연동 현황](api/README.md) |
| 응답 형식, 금액·날짜·enum 표기, 인증 | [공통 약속](api/common.md) |
| 전체 REST API의 정확한 필드 | [openapi.json](api/openapi.json) ([보는 방법](api/common.md#api-명세-보기)) |
| 백엔드 패키지 구조와 데이터 흐름 | [백엔드 구조](architecture/backend-structure.md) |
| 시스템 구성도, ERD | [system-architecture.png](architecture/system-architecture.png), [erd.png](architecture/erd.png) |
| 월간 플랜 배분(CP-SAT)과 결제 한 건 추천 계산 | [카드 배분 알고리즘](algorithm/card-allocation.md) |
| 브랜치 이름, 커밋 메시지, 이슈·PR 제목과 라벨 | [브랜치](convention/branch.md), [커밋](convention/commit.md), [이슈·PR](convention/issue-pr.md) |

## API 문서

| 영역 | 문서 | 화면 |
|---|---|---|
| 공통 | [공통 약속](api/common.md) | - |
| 인증 | [인증](api/auth.md) | AUTH |
| 온보딩 | [온보딩](api/onboarding.md) | ONB-01 ~ 07B |
| 월간 플랜 | [월간 플랜](api/plan.md), [월 예산 챗봇](api/plan-chat.md) | PLAN-01 ~ 03 |
| 홈 | [홈](api/home.md) | HOME-01 ~ 10 |
| 카드 추천 | [결제 전 카드 추천](api/recommendation.md), [추천 AI](api/recommendation-chat.md) | RECOMMEND-00 ~ 03 |
| 리포트 | [리포트](api/report.md) | REPORT-01 ~ 03 |
| 설정 | [설정](api/settings.md) | SETTINGS-01 ~ 08 |
| 질문 | [백엔드와 정할 것](api/questions.md) | Q1 ~ Q22 |

## 문서를 고칠 때

- **API를 바꾸면** `docs/api/openapi.json`을 함께 갱신합니다. CI가 PR의 명세와 비교하므로 파일 위치와 이름을 바꾸지 않습니다. 갱신 방법은 [공통 약속](api/common.md#api-명세-보기)에 있습니다.
- **현재 기준이 아닌 문서**(구현 전 제안, 한 번 쓰고 끝난 작업 메모)는 지우지 않고 `api/archive/`로 옮기고, 맨 위에 지난 기록임을 적습니다.
- 문서를 옮기거나 이름을 바꾸면 이 문서, [API 문서 목록](api/README.md), [루트 README](../README.md)의 링크를 함께 고칩니다.
- 접속 정보(호스트, 계정, 비밀번호, 암호화 키)는 문서에 적지 않습니다.
