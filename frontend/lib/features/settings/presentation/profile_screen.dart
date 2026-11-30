import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_route.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/primary_button.dart';
import '../../auth/application/auth_providers.dart';
import '../../onboarding/presentation/load_failure_view.dart';
import '../application/settings_providers.dart';
import '../data/profile_repository.dart';
import 'settings_widgets.dart';

/// 비밀번호 변경(SETTINGS-05)을 시작한다: 비밀번호 찾기 흐름을 설정 모드로 연다.
void startPasswordChange(BuildContext context, WidgetRef ref, String? email) {
  ref.read(passwordResetProvider.notifier).startChange(email);
  context.push(AppRoute.resetPassword.path);
}

/// SETTINGS-04 내 정보. 이름을 고쳐 저장할 수 있고, 비밀번호는 비밀번호 변경으로 간다.
/// 서버에 회원 정보 API가 없어 값은 기기에 둔다 (회원가입할 때 입력한 이름·휴대폰 번호).
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  /// 고쳤지만 아직 저장하지 않은 이름. 고치지 않았으면 null.
  String? _editedName;
  bool _saving = false;

  Future<void> _editName(String? current) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _NameDialog(initial: _editedName ?? current ?? ''),
    );
    if (name != null && mounted) setState(() => _editedName = name);
  }

  Future<void> _save() async {
    final name = _editedName;
    if (name == null) return;
    setState(() => _saving = true);
    try {
      await ref.read(profileRepositoryProvider).saveName(name);
      ref
        ..invalidate(profileProvider)
        ..invalidate(accountSummaryProvider);
      if (!mounted) return;
      setState(() => _editedName = null);
      _showMessage('내 정보를 저장했어요.');
    } catch (_) {
      _showMessage('저장하지 못했어요. 잠시 후 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    return SettingsScaffold(
      title: '내 정보',
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => LoadFailureView(
          message: '내 정보를 불러오지 못했어요.',
          onRetry: () => ref.invalidate(profileProvider),
        ),
        data: (profile) {
          final name = _editedName ?? profile.name;
          return ListView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            children: [
              SettingsProfileCard(name: name, email: profile.email),
              const SizedBox(height: 12),
              _Field(
                label: '이름',
                value: name,
                action: '수정',
                onAction: () => _editName(profile.name),
              ),
              const SizedBox(height: 12),
              _Field(label: '이메일', value: profile.email),
              const SizedBox(height: 12),
              _Field(
                label: '현재 비밀번호',
                value: '••••••••',
                action: '변경',
                onAction: () =>
                    startPasswordChange(context, ref, profile.email),
              ),
              const SizedBox(height: 12),
              _Field(
                label: '휴대폰 번호',
                value: Profile.maskPhone(profile.phoneNumber),
              ),
              const SizedBox(height: 12),
              PrimaryButton(
                label: '변경사항 저장',
                loading: _saving,
                onPressed: _editedName == null || _saving ? null : _save,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 이름표와 값 한 칸 (높이 62). [action]이 있으면 오른쪽 보라 글자 버튼.
class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.value,
    this.action,
    this.onAction,
  });

  final String label;

  /// 모르면 "-"
  final String? value;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    return SettingsCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyles.caption.copyWith(
              fontSize: 10,
              height: 1.45,
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          SizedBox(
            height: 25,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    value ?? '-',
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.body.copyWith(
                      fontSize: 13,
                      height: 1.45,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (action != null)
                  TextButton(
                    onPressed: onAction,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(40, 25),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      action,
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 이름 수정 팝업. 저장하면 새 이름, 취소하면 null.
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial});

  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = _controller.text.trim();
    return AlertDialog(
      title: const Text('이름 수정'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 20,
        decoration: const InputDecoration(hintText: '이름을 입력해 주세요'),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('취소'),
        ),
        TextButton(
          onPressed: name.isEmpty
              ? null
              : () => Navigator.of(context).pop(name),
          child: const Text('확인'),
        ),
      ],
    );
  }
}
