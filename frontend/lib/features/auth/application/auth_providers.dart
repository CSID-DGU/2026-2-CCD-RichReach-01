import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_config.dart';
import '../../../core/network/api_providers.dart';
import '../../onboarding/application/budget_plan_providers.dart';
import '../../plan/application/monthly_plan_providers.dart';
import '../data/auth_repository.dart';
import '../data/signup_repository.dart';
import '../data/start_route_resolver.dart';

/// 로그인·계정 찾기 저장소. `USE_FAKE_API=false`면 로그인은 백엔드 API를 쓴다.
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => ApiConfig.useFakeApi
      ? const FakeAuthRepository()
      : ApiAuthRepository(
          ref.watch(apiClientProvider),
          ref.watch(tokenStorageProvider),
        ),
);

/// 회원가입 저장소. `USE_FAKE_API=false`면 백엔드 API를 쓴다.
final signupRepositoryProvider = Provider<SignupRepository>(
  (ref) => ApiConfig.useFakeApi
      ? const FakeSignupRepository()
      : ApiSignupRepository(
          ref.watch(apiClientProvider),
          ref.watch(tokenStorageProvider),
        ),
);

/// 로그인한 사용자의 시작 화면 (Q8). `USE_FAKE_API=false`면 연결·플랜 API로 정한다.
final startRouteResolverProvider = Provider<StartRouteResolver>(
  (ref) => ApiConfig.useFakeApi
      ? const FakeStartRouteResolver()
      : ApiStartRouteResolver(
          ref.watch(apiClientProvider),
          ref.watch(tokenStorageProvider),
          month: ref.watch(currentMonthProvider),
          drafts: ref.watch(monthDraftRepositoryProvider),
        ),
);

/// 비밀번호 찾기 흐름(AUTH-03 → 03A → 03B)에서 화면 사이에 넘기는 값.
/// [devCode]는 개발 서버가 돌려준 인증번호로, debug 빌드에서만 화면에 보여준다.
/// [changing]이면 로그인한 채 설정에서 비밀번호를 바꾸는 중이다 (SETTINGS-05).
typedef PasswordResetState = ({
  String? email,
  String? devCode,
  String? resetToken,
  bool changing,
});

/// 비밀번호 찾기 진행 상태. 인증번호를 보낸 이메일과, 인증 후 받은 일회용 토큰.
final passwordResetProvider =
    NotifierProvider<PasswordReset, PasswordResetState>(PasswordReset.new);

class PasswordReset extends Notifier<PasswordResetState> {
  @override
  PasswordResetState build() =>
      (email: null, devCode: null, resetToken: null, changing: false);

  /// 설정에서 비밀번호 변경을 시작한다 (SETTINGS-05). [email]은 로그인한 이메일로 미리 채운다.
  void startChange(String? email) =>
      state = (email: email, devCode: null, resetToken: null, changing: true);

  /// 인증번호를 보냈다. 이전 토큰은 버린다.
  void codeSent(String email, {String? devCode}) => state = (
    email: email,
    devCode: devCode,
    resetToken: null,
    changing: state.changing,
  );

  void verified(String resetToken) => state = (
    email: state.email,
    devCode: null,
    resetToken: resetToken,
    changing: state.changing,
  );

  /// 비밀번호를 바꿨거나 흐름을 그만둠
  void clear() =>
      state = (email: null, devCode: null, resetToken: null, changing: false);
}
