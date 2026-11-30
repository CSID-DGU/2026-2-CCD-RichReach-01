import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_restart.dart';
import '../../../app/app_route.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/labeled_text_field.dart';
import '../../../core/widgets/onboarding_scaffold.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/step_header.dart';
import '../../settings/application/settings_providers.dart';
import '../application/auth_providers.dart';
import '../data/auth_repository.dart';
import '../domain/signup_validator.dart';
import 'auth_page_title.dart';

/// AUTH-03B 새 비밀번호 설정. 바꾸면 로그인 화면으로 돌아간다.
class NewPasswordScreen extends ConsumerStatefulWidget {
  const NewPasswordScreen({super.key});

  static const doneMessage = '비밀번호를 바꿨어요. 새 비밀번호로 로그인해 주세요.';

  /// 설정에서 바꿨을 때 (서버가 모든 기기의 로그인을 끊는다)
  static const changedMessage = '보안을 위해 모든 기기에서 로그아웃했어요. 새 비밀번호로 다시 로그인해 주세요.';

  /// 재설정 토큰이 만료됐거나 이미 썼을 때
  static const tokenExpiredMessage = '인증 시간이 지났어요. 인증번호를 다시 받아 주세요.';

  @override
  ConsumerState<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends ConsumerState<NewPasswordScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;

  /// 화면을 바로 열었을 때(debug 빌드) 쓸 예시 토큰
  static const _devSampleToken = 'dev-reset-token';

  String? get _token =>
      ref.read(passwordResetProvider).resetToken ??
      (kDebugMode ? _devSampleToken : null);

  String? get _passwordError =>
      _password.text.isEmpty ? null : SignupValidator.password(_password.text);

  String? get _confirmError => _confirm.text.isEmpty
      ? null
      : SignupValidator.passwordConfirm(_password.text, _confirm.text);

  bool get _canSave =>
      !_saving &&
      SignupValidator.password(_password.text) == null &&
      SignupValidator.passwordConfirm(_password.text, _confirm.text) == null;

  @override
  void initState() {
    super.initState();
    if (_token == null) {
      // 인증 없이 들어오면 처음부터 다시 한다.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => context.go(AppRoute.resetPassword.path),
      );
    }
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final token = _token;
    if (token == null) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(authRepositoryProvider)
          .resetPassword(resetToken: token, newPassword: _password.text);
    } on ResetTokenExpiredException {
      // 인증한 지 10분이 지났거나 이미 바꿨다. 처음부터 다시 인증한다.
      if (!mounted) return;
      // 설정에서 바꾸던 중이면 그 흐름(제목·이메일)을 이어 간다.
      final reset = ref.read(passwordResetProvider);
      final notifier = ref.read(passwordResetProvider.notifier);
      reset.changing ? notifier.startChange(reset.email) : notifier.clear();
      _showMessage(NewPasswordScreen.tokenExpiredMessage);
      context.go(AppRoute.resetPassword.path);
      return;
    } on ApiException catch (e) {
      _showMessage(e.fieldMessage('newPassword') ?? e.userMessage);
      return;
    } catch (_) {
      _showMessage('비밀번호를 바꾸지 못했어요. 잠시 후 다시 시도해 주세요.');
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return;
    final changing = ref.read(passwordResetProvider).changing;
    ref.read(passwordResetProvider.notifier).clear();
    if (changing) return _finishChange();
    final messenger = ScaffoldMessenger.of(context);
    context.go(AppRoute.login.path);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text(NewPasswordScreen.doneMessage)),
      );
  }

  /// 설정에서 바꿨을 때(SETTINGS-05): 서버가 모든 기기의 로그인을 끊었으니 안내한 뒤 로그아웃하고
  /// 앱을 처음부터 다시 시작한다 (로그인 화면).
  Future<void> _finishChange() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('비밀번호를 바꿨어요'),
        content: const Text(NewPasswordScreen.changedMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('확인'),
          ),
        ],
      ),
    );
    await ref.read(accountRepositoryProvider).logout();
    if (!mounted) return;
    if (!AppRestart.restart(context)) context.go(AppRoute.login.path);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      header: const StepHeader(title: '새 비밀번호 설정'),
      body: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AuthPageTitle(title: '새 비밀번호를 입력해 주세요'),
            const SizedBox(height: 16),
            LabeledTextField(
              label: '새 비밀번호',
              hint: '영문·숫자 포함 8자 이상',
              controller: _password,
              obscureText: true,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              errorText: _passwordError,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            LabeledTextField(
              label: '새 비밀번호 확인',
              hint: '비밀번호를 다시 입력해 주세요',
              controller: _confirm,
              obscureText: true,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
              errorText: _confirmError,
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      bottom: PrimaryButton(
        label: '비밀번호 변경하기',
        loading: _saving,
        onPressed: _canSave ? _save : null,
      ),
    );
  }
}
