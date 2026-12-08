# 카드루트 앱 (Frontend)

카드루트의 Flutter 앱입니다.

| 항목 | 내용 |
|---|---|
| 대상 플랫폼 | Android, iOS (데스크톱·웹 폴더는 쓰지 않아 지웠습니다. 필요하면 `flutter create --platforms=<플랫폼> .`으로 다시 추가) |
| 개발 환경 | Flutter 3.47.6 (stable), Dart 3.13.5 |
| 주요 패키지 | Riverpod(상태), go_router(화면 이동), Dio(HTTP), flutter_secure_storage(토큰 보관) |
| CI | [frontend-ci.yml](../.github/workflows/frontend-ci.yml) (`flutter analyze`, `flutter test`) |

**목차**: [빠른 시작](#빠른-시작) · [실행 옵션](#실행-옵션) · [서버에 연결하기](#서버에-연결하기) · [폴더 구조](#폴더-구조) · [검사](#검사) · [개발용 기능](#개발용-기능) · [화면 목록](#화면-목록)

## 빠른 시작

```bash
cd frontend
flutter pub get
flutter run
```

- 아무 옵션 없이 실행하면 **가짜 데이터**로 동작합니다. 서버 없이 모든 화면을 볼 수 있습니다.
- 가짜 로그인은 이메일 형식이 맞고 비밀번호가 영문·숫자 포함 8자 이상이면 성공합니다.
- Android는 에뮬레이터나 USB 디버깅을 켠 기기, iOS는 macOS와 Xcode가 필요합니다.

## 실행 옵션

모두 `--dart-define=이름=값`으로 넘깁니다. 여러 개를 함께 쓸 수 있습니다.

| 이름 | 기본값 | 설명 |
|---|---|---|
| `USE_FAKE_API` | `true` | `false`면 실제 서버에 연결합니다 |
| `API_BASE_URL` | `http://10.0.2.2:8080` | 서버 주소. 기본값은 Android 에뮬레이터에서 본 내 PC의 8080 포트 |
| `DEMO_PAYMENT` | `true` | 카드 추천 결과의 시연용 "이 카드로 결제하기" 버튼. `false`면 숨깁니다 |
| `INITIAL_ROUTE` | 없음 | 시작 화면 지정 (debug 빌드 전용). [특정 화면부터 실행](#특정-화면부터-실행) |
| `FAKE_FAIL_COMPANIES` | 없음 | 가짜 카드 연결에서 실패시킬 카드사. [카드 연결 실패 흉내](#카드-연결-실패-흉내) |
| `FAKE_RESTRICTED_COMPANIES` | 없음 | 가짜 카드 연결에서 계정 일시 제한으로 실패시킬 카드사 |
| `FAKE_NO_TRANSACTIONS` | `false` | `true`면 거래내역이 없는 경우(ONB-05A)를 보여 줍니다 |
| `DEMO_MODE` | `false` | 중간 발표용 시연 모드 (debug 빌드 전용). [시연 모드](#시연-모드) |

설정 코드는 [lib/core/network/api_config.dart](lib/core/network/api_config.dart)에 있습니다.

## 서버에 연결하기

```bash
flutter run --dart-define=USE_FAKE_API=false
```

### 실행 환경별 명령

`USE_FAKE_API=false`에 아래 주소 설정을 더합니다.

| 실행 환경 | 준비 | `API_BASE_URL` |
|---|---|---|
| Android 에뮬레이터 + 로컬 백엔드 | - | 생략 (기본값) |
| iOS 시뮬레이터 + 로컬 백엔드 | - | `http://localhost:8080` |
| Android 실기기 (USB) + 로컬 백엔드 | `adb reverse tcp:8080 tcp:8080` | `http://localhost:8080` |
| 실기기 (와이파이) + 로컬 백엔드 | 폰과 PC를 같은 네트워크에 연결, PC 방화벽에서 8080 허용 | `http://<백엔드 PC의 IP>:8080` |
| 개발 서버 | - | `https://<개발 서버 주소>` |

- `adb reverse`는 USB를 다시 연결하면 다시 실행해야 합니다.
- 로컬 백엔드 실행 방법은 [backend/README.md](../backend/README.md)를 참고하세요.

### release APK 만들기

```bash
flutter build apk --release --dart-define=USE_FAKE_API=false --dart-define=API_BASE_URL=https://<개발 서버 주소>
```

- 결과물: `build/app/outputs/flutter-apk/app-release.apk`
- 설치: `adb install -r build/app/outputs/flutter-apk/app-release.apk`
- release 빌드는 `https://` 서버에만 연결할 수 있습니다.

### 알아 둘 점

- **`http://` 허용 범위**
  - Android: debug 빌드에서만 허용 (`android/app/src/debug/AndroidManifest.xml`)
  - iOS: 로컬 네트워크(localhost, 내부 IP, `.local`)만 허용 (`Info.plist`의 `NSAllowsLocalNetworking`)
- **앱에는 서버 주소만 넣습니다.** 공용 DB 접속 정보, 암호화 키, CODEF 키는 백엔드 실행용 `.env`, `.env.shared`에만 두고 git에 올리지 않습니다.
- **로그인 토큰**은 기기의 안전한 저장소에 둡니다. 만료되면 재발급한 뒤 다시 요청하고, 재발급도 실패하면 세션 만료 화면(AUTH-04)으로 갑니다.
- **인증번호**: 휴대폰 인증은 SMS API가 없어 번호 형식만 확인합니다. 로컬 백엔드(`local` 프로파일)가 돌려주는 개발용 인증번호는 debug 빌드의 인증번호 화면에 표시됩니다.
- **거래가 있는 계정 만들기(로컬)**: 백엔드의 시연용 시드(`DEMO_SEED_ON_STARTUP=true`, `DEMO_SEED_USER_EMAIL=가입한 이메일`)로 보유카드와 거래를 만든 뒤 그 계정으로 로그인합니다. 로컬 DB에서만 동작합니다.
- **시연용 결제**: 서버 설정(`DEMO_PAYMENT_ENABLED=true`)이 켜져 있어야 동작합니다. 결제한 거래는 실제 거래처럼 저장되고 그 달 플랜이 다시 계산됩니다.

화면별 API와 연동 현황은 [API 문서](../docs/api/README.md)에 있습니다.

## 폴더 구조

```
frontend/
├── lib/
│   ├── main.dart
│   ├── app/                 앱 시작, 화면 경로(AppRoute), 라우터, 하단 탭
│   ├── core/
│   │   ├── network/         API 클라이언트, 실행 옵션(ApiConfig), 토큰 저장
│   │   ├── theme/           색, 글자 모양, 간격
│   │   ├── widgets/         여러 화면에서 쓰는 위젯
│   │   ├── formatters/      금액, 날짜, 전화번호, 조사
│   │   ├── assets/          이미지 경로(AppAssets)
│   │   └── demo/            시연 모드
│   └── features/            auth, onboarding, home, plan, recommendation, report, settings
├── test/                    lib과 같은 구조의 테스트
├── assets/                  fonts, images, demo(시연 자료, git에 올리지 않음)
├── tool/demo_fixture/       시연 자료 만드는 스크립트
├── android/, ios/           플랫폼 프로젝트
└── pubspec.yaml
```

기능 폴더(`features/<기능>`)는 네 층으로 나눕니다.

| 폴더 | 역할 |
|---|---|
| `domain/` | 화면과 저장소가 주고받는 데이터 모델 |
| `data/` | 저장소. 실제 서버용(`Api...Repository`)과 가짜 데이터용(`Fake...Repository`) |
| `application/` | Riverpod provider. `USE_FAKE_API`에 따라 저장소를 고르고 화면 상태를 관리 |
| `presentation/` | 화면과 위젯 |

## 검사

CI와 같은 검사입니다. PR을 올리기 전에 실행합니다.

```bash
flutter analyze
flutter test
```

## 개발용 기능

### 특정 화면부터 실행

로딩창과 회원가입을 거치지 않고 원하는 화면에서 바로 시작합니다. **debug 빌드에서만** 동작하고, release 빌드는 항상 로딩창부터 시작합니다.

```bash
flutter run --dart-define=INITIAL_ROUTE=/onboarding/codef-consent
flutter run --dart-define=INITIAL_ROUTE=codefConsent
```

- 경로나 화면 이름을 넣습니다. 값은 아래 [화면 목록](#화면-목록)에 있습니다.
- 없는 값을 넣으면 로그에 경고를 남기고 로딩창부터 시작합니다.
- 앞 화면의 데이터가 필요한 화면(연결 결과, 카드 확인, 거래내역, 예산, 플랜 완료 등)을 바로 열면 예시 데이터(KB·우리·신한 카드, 예산 820,000원)를 보여 줍니다.
- Android Studio에서는 실행 설정(Run → Edit Configurations)의 **Additional run args**에 넣고, 화면별로 설정을 복사해 두면 편합니다.

### 가짜 데이터의 특수 값

`USE_FAKE_API=true`(기본)일 때 아래 값을 넣으면 오류 화면을 확인할 수 있습니다.

| 화면 | 입력 | 결과 |
|---|---|---|
| 로그인 | 형식에 맞지 않는 이메일·비밀번호 | 로그인 오류 (AUTH-00A) |
| 로그인 | `locked@example.com` | 연속 실패로 잠긴 계정 (`AUTH-003`) |
| 회원가입 | `taken@example.com` | 이미 가입된 이메일 |
| 회원가입 | `010-1111-1111` | 이미 가입된 전화번호 |
| 이메일 찾기 (AUTH-02) | `010-0000-0000` | 일치하는 계정 없음. 그 밖의 번호는 결과 팝업(AUTH-02A) |
| 비밀번호 찾기 (AUTH-03) | `unknown@example.com` | 가입되지 않은 이메일 |
| 인증번호 확인 (AUTH-03A) | `123456` | 성공 |
| 인증번호 확인 (AUTH-03A) | `111111` | 만료된 인증번호 |
| 인증번호 확인 (AUTH-03A) | `999999` | 여러 번 틀려 폐기된 인증번호 |
| 카드사 인증 팝업 (ONB-02B) | 비밀번호 `wrong1234` | 인증 오류 (ONB-02B-E) |
| 카드사 인증 팝업 (ONB-02B) | 비밀번호 `locked1234` | 계정 일시 제한 (`CONN-008`) |
| 카드사 인증 팝업 (ONB-02B) | 비밀번호 `otp1234` | 추가 인증 필요 (`CONN-009`) |

### 카드 연결 실패 흉내

가짜 카드 연결은 기본으로 모든 카드사가 성공합니다. 실패 화면은 아래처럼 확인합니다.

```bash
flutter run --dart-define=INITIAL_ROUTE=cardCompanySelect --dart-define=FAKE_FAIL_COMPANIES=WOORI
```

| 옵션 | 결과 |
|---|---|
| `FAKE_FAIL_COMPANIES=WOORI` | 지정한 카드사 연결 실패 → 일부 실패 화면(ONB-03C). 고른 카드사가 모두 실패하면 전체 실패 화면(ONB-03D) |
| `FAKE_RESTRICTED_COMPANIES=WOORI` | 지정한 카드사를 계정 일시 제한(`ACCOUNT_RESTRICTED`)으로 실패. 제한된 카드사는 다시 연결 대상에서 빠지고, 모두 제한되면 "다시 연결하기"가 막힘 |
| `FAKE_NO_TRANSACTIONS=true` | 거래내역이 없는 경우(ONB-05A) |

- 카드사 코드: `KB`, `HYUNDAI`, `NH`, `CITI`, `WOORI`, `BC`, `SHINHAN` (쉼표로 여러 개 지정)

### 시연 모드

중간 발표 시연 영상용으로, 카드 선택(ONB-04)부터 월간 플랜(PLAN-01)까지 시연 자료의 값을 서버 응답처럼 보여 주는 실행 방법입니다. **debug 빌드에서만** 켜집니다. 자료를 만드는 방법과 촬영할 때 주의할 점은 [tool/demo_fixture/README.md](tool/demo_fixture/README.md)를 보세요.

## 화면 목록

경로와 화면 이름은 [lib/app/app_route.dart](lib/app/app_route.dart)에 정의돼 있고, 둘 다 `INITIAL_ROUTE`에 넣을 수 있습니다. 하단 탭 화면(홈·월간 플랜·카드 추천·리포트·설정)은 하단 네비게이션과 함께 열립니다.

### 로그인 · 계정 찾기

| 화면 ID | 화면 | 경로 | 화면 이름 |
|---|---|---|---|
| - | 로딩창 | `/` | `splash` |
| - | 로그인 | `/login` | `login` |
| AUTH-01 | 회원가입 | `/signup` | `signup` |
| AUTH-02 | 이메일 찾기 (결과는 AUTH-02A 팝업) | `/find-email` | `findEmail` |
| AUTH-03 | 비밀번호 찾기 | `/reset-password` | `resetPassword` |
| AUTH-03A | 인증번호 확인 | `/reset-password/code` | `resetPasswordCode` |
| AUTH-03B | 새 비밀번호 설정 | `/reset-password/new` | `newPassword` |
| AUTH-04 | 세션 만료 | `/session-expired` | `sessionExpired` |

### 온보딩

| 화면 ID | 화면 | 경로 | 화면 이름 |
|---|---|---|---|
| ONB-01 | 서비스 안내 | `/onboarding/intro` | `serviceIntro` |
| ONB-02 | CODEF 연결 안내 | `/onboarding/codef-consent` | `codefConsent` |
| ONB-02A | 연결할 카드사 선택 | `/onboarding/card-companies` | `cardCompanySelect` |
| ONB-03A | 카드 연결 진행 | `/onboarding/connecting` | `connecting` |
| ONB-03B | 카드 연결 완료 | `/onboarding/connect-complete` | `connectComplete` |
| ONB-03C | 일부 연결 실패 | `/onboarding/connect-partial-failure` | `connectPartialFailure` |
| ONB-03D | 전체 연결 실패 | `/onboarding/connect-failure` | `connectFailure` |
| ONB-04 | 분석 대상 카드 확인 | `/onboarding/cards` | `cardSelect` |
| ONB-05 | 거래내역 연결·확인 | `/onboarding/transactions` | `transactions` |
| ONB-06 | 소비패턴·월간 예산 | `/onboarding/budget` | `budget` |
| ONB-07A | 최초 플랜 생성 중 | `/onboarding/plan-generating` | `planGenerating` |
| ONB-07B | 최초 플랜 생성 완료 | `/onboarding/plan-ready` | `planReady` |

- ONB-02B 카드사 계정 인증은 화면이 아니라 ONB-02A에서 띄우는 팝업이라 경로가 없습니다. 카드사를 선택하고 연결하기를 누르면 나타납니다.

### 홈

| 화면 ID | 화면 | 경로 | 화면 이름 |
|---|---|---|---|
| HOME-01 | 홈 (하단 탭) | `/home` | `home` |
| HOME-03 | 거래내역 (전체·카드별·카테고리, HOME-03~05) | `/home/transactions` | `transactionHistory` |
| HOME-07 | 예정지출 관리 (수정·삭제 시트 HOME-08, 삭제 확인 HOME-10 포함) | `/planned-expenses` | `plannedExpenses` |
| HOME-06 | 예정지출 추가 | `/planned-expenses/new` | `plannedExpenseNew` |
| HOME-09 | 예정지출 수정 | `/planned-expenses/:expenseId/edit` (예: `/planned-expenses/sample-1/edit`) | `plannedExpenseEdit` |
| PLAN-02 | 카드별 플랜 상세 (홈의 카드별 목표 사용금액에서) | `/home/cards/:cardId` | `homeCardDetail` |
| SETTINGS-03 | 카드 정보 (홈에서 연 PLAN-02의 카드 설정 버튼) | `/home/cards/:cardId/settings` | `homeCardSettings` |

### 월간 플랜

| 화면 ID | 화면 | 경로 | 화면 이름 |
|---|---|---|---|
| PLAN-01 | 월간 플랜 대시보드 (하단 탭) | `/plan` | `monthlyPlan` |
| PLAN-02 | 카드별 플랜 상세 | `/plan/cards/:cardId` (예: `/plan/cards/SHINHAN-2471`) | `cardPlanDetail` |
| PLAN-03 | 업종별 플랜 상세 | `/plan/categories/:category` (예: `/plan/categories/DINING`) | `categoryPlanDetail` |
| SETTINGS-03 | 카드 정보 (PLAN-02의 카드 설정 버튼) | `/plan/cards/:cardId/settings` | `cardSettings` |

### 카드 추천

| 화면 ID | 화면 | 경로 | 화면 이름 |
|---|---|---|---|
| RECOMMEND-01 | 카드 추천 (하단 탭) | `/recommendation` | `cardRecommendation` |
| RECOMMEND-00 | 카드 추천 대화 기록 | `/recommendation/history` | `recommendationHistory` |
| PLAN-02 | 카드별 플랜 상세 ("다른 카드와 비교"에서) | `/recommendation/cards/:cardId` | `recommendationCardDetail` |
| SETTINGS-03 | 카드 정보 (카드 추천에서 연 PLAN-02의 카드 설정 버튼) | `/recommendation/cards/:cardId/settings` | `recommendationCardSettings` |

### 리포트

| 화면 ID | 화면 | 경로 | 화면 이름 |
|---|---|---|---|
| REPORT-01~03 | 리포트 (하단 탭). 월간 요약·놓친 혜택·과거 비교는 한 화면 안의 탭 | `/report` | `report` |

### 설정

| 화면 ID | 화면 | 경로 | 화면 이름 |
|---|---|---|---|
| SETTINGS-01 | 설정 홈 (하단 탭) | `/settings` | `settings` |
| SETTINGS-02 | 카드 연결 관리 | `/settings/connections` | `connectionManagement` |
| SETTINGS-03 | 카드 정보 (카드 연결 관리의 분석 대상 카드) | `/settings/cards/:cardId` | `settingsCardSettings` |
| SETTINGS-04 | 내 정보 | `/settings/profile` | `profile` |
| SETTINGS-06 | 알림 설정 | `/settings/notifications` | `notificationSettings` |
| SETTINGS-08 | 회원 탈퇴 | `/settings/withdraw` | `withdraw` |
