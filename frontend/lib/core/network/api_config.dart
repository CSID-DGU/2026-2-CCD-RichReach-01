/// 백엔드 연동 설정. `--dart-define`으로 바꾼다.
///
/// ```bash
/// # 에뮬레이터에서 내 컴퓨터의 백엔드(8080)로 실제 API 쓰기
/// flutter run --dart-define=USE_FAKE_API=false
/// # 다른 서버 주소
/// flutter run --dart-define=USE_FAKE_API=false --dart-define=API_BASE_URL=http://192.168.0.10:8080
/// ```
///
/// 서버 주소 외의 비밀값(DB 계정, 암호화 키, CODEF 키 등)은 앱에 넣지 않는다.
abstract final class ApiConfig {
  /// 백엔드 주소. 기본값은 Android 에뮬레이터에서 본 내 컴퓨터(localhost)의 8080.
  static const baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8080',
  );

  /// true면 가짜 저장소를 쓴다. 실제 API를 쓰려면 `USE_FAKE_API=false`.
  /// API가 아직 없는 기능은 이 값과 상관없이 가짜 저장소를 쓴다.
  static const useFakeApi = bool.fromEnvironment(
    'USE_FAKE_API',
    defaultValue: true,
  );

  /// 카드 추천 결과에 시연용 "이 카드로 결제하기" 버튼을 보여줄지. 끄려면 `DEMO_PAYMENT=false`.
  static const demoPaymentEnabled = bool.fromEnvironment(
    'DEMO_PAYMENT',
    defaultValue: true,
  );

  static const connectTimeout = Duration(seconds: 10);

  /// 응답을 기다리는 시간. 카드 연결·플랜 생성처럼 오래 걸리는 일은 상태 조회로 나눈다 (API 질문 Q2).
  static const receiveTimeout = Duration(seconds: 20);
}

/// 백엔드 경로. 온보딩 API 문서 기준이며, 바뀌면 여기만 고친다.
abstract final class ApiPaths {
  // 인증 (Q9 답변: `/api/auth/...`)
  static const signup = '/api/auth/signup';
  static const checkId = '/api/auth/check-id';
  static const login = '/api/auth/login';
  static const reissue = '/api/auth/reissue';
  static const logout = '/api/auth/logout';
  // 회원 탈퇴 (#304)
  static const userMe = '/api/users/me';
  // 알림 설정 (#390)
  static const notificationSettings = '/api/users/me/notification-settings';

  // 계정 찾기 (#122)
  static const findEmail = '/api/auth/find-email';
  static const passwordCode = '/api/auth/password/code';
  static const passwordVerify = '/api/auth/password/verify';
  static const password = '/api/auth/password';

  // 카드 연결 준비 (#126, 로그인 필요)
  static const cardCompanies = '/api/card-companies';
  static const connectionAgreements = '/api/connections/agreements';
  static const connections = '/api/connections';
  static const connectionSync = '/api/connections/sync';
  // 보유카드 (#157)
  static const cards = '/api/cards';
  static const cardSelection = '/api/cards/selection';
  // 거래 (#167, #168)
  static const transactions = '/api/transactions';
  static const transactionSummary = '/api/transactions/summary';
  static const reports = '/api/reports';
  static const reportMonths = '/api/reports/months';
  // 혜택 자료 기준일 (#388)
  static const benefitMeta = '/api/benefits/meta';
  // 시연용 결제 (백엔드 요청 중)
  static const demoPayment = '/api/transactions/demo';
  // 소비 분석·예산 추천 (#192)
  static const planAnalysis = '/api/plans/analysis';
  // 플랜 생성 (#204)
  static const plans = '/api/plans';
  // 새 달 예산 초안 (#312)
  static const planMonthDraft = '/api/plans/month-draft';
  // 결제 전 카드 추천 (#278)
  /// 월간 리포트 (백엔드 #422)
  static const reportMonths = '/api/reports/months';
  static const reports = '/api/reports';
  static const recommendationManual = '/api/recommendations/manual';
  static const recommendationChat = '/api/recommendations/chat';
  static const plannedExpenses = '/api/planned-expenses';
  static String plannedExpense(String id) => '/api/planned-expenses/$id';
  static String planJob(String jobId) => '/api/plans/jobs/$jobId';
  static String planCategories(int planId) => '/api/plans/$planId/categories';
  static String planCategory(int planId, String category) =>
      '/api/plans/$planId/categories/$category';
  static const planBudget = '/api/plans/budget';
  static String planChanges(int planId) => '/api/plans/$planId/changes';
  static String planChangeConfirm(int changeId) =>
      '/api/plans/changes/$changeId/confirm';
  static String planCardTargets(int planId) =>
      '/api/plans/$planId/card-targets';
  static String cardBenefits(int productId) => '/api/cards/$productId/benefits';

  static String connection(String connectionId) =>
      '/api/connections/$connectionId';
  static String connectionAutoSync(String connectionId) =>
      '/api/connections/$connectionId/auto-sync';
  static String cardSettings(String cardId) => '/api/cards/$cardId/settings';
  static String connectionSyncJob(String jobId) =>
      '/api/connections/sync/${Uri.encodeComponent(jobId)}';
}
