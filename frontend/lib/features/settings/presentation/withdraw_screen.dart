import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_restart.dart';
import '../../../app/app_route.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_button.dart';
import '../application/settings_providers.dart';
import 'settings_widgets.dart';

/// SETTINGS-08 회원 탈퇴. "안내 내용을 확인했어요"를 켜야 탈퇴할 수 있다.
class WithdrawScreen extends ConsumerStatefulWidget {
  const WithdrawScreen({super.key});

  @override
  ConsumerState<WithdrawScreen> createState() => _WithdrawScreenState();
}

class _WithdrawScreenState extends ConsumerState<WithdrawScreen> {
  bool _agreed = false;
  bool _withdrawing = false;

  /// 탈퇴하면 지워지는 데이터 (Figma)
  static const _deleted = [
    ('보유카드 연결', '모든 카드사 계정'),
    ('거래 분석', '분류와 혜택 계산'),
    ('월간 플랜', '예산·추천·예정지출'),
    ('알림 설정', '개인화 알림'),
  ];

  Future<void> _withdraw() async {
    setState(() => _withdrawing = true);
    try {
      await ref.read(accountRepositoryProvider).withdraw();
    } catch (error) {
      if (!mounted) return;
      setState(() => _withdrawing = false);
      // 예: 카드 동기화 중(CONN-007)이면 끝난 뒤 다시 시도하라는 서버 안내
      final message = error is ApiException
          ? error.userMessage
          : '탈퇴하지 못했어요. 잠시 후 다시 시도해 주세요.';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    if (!mounted) return;
    // 이전 계정의 화면 데이터가 남지 않도록 앱을 처음부터 다시 시작한다 (시작 화면 → 로그인).
    if (!AppRestart.restart(context)) context.go(AppRoute.login.path);
  }

  @override
  Widget build(BuildContext context) {
    return SettingsScaffold(
      title: '회원 탈퇴',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        children: [
          const Center(child: WithdrawWarningImage()),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Text(
                  '탈퇴하면 복구할 수 없어요',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.body.copyWith(
                    fontSize: 16,
                    height: 1.45,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '계정과 개인 설정은 즉시 삭제되며,\n법적 보관 기록은 분리 보관돼요.',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 11,
                    height: 1.45,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SettingsCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '삭제되는 데이터',
                  style: AppTextStyles.body.copyWith(
                    fontSize: 14,
                    height: 1.45,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 5),
                for (final (label, value) in _deleted)
                  SizedBox(
                    height: 30,
                    child: Row(
                      children: [
                        Text(
                          label,
                          style: AppTextStyles.caption.copyWith(
                            fontSize: 12,
                            height: 1.45,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          value,
                          style: AppTextStyles.caption.copyWith(
                            fontSize: 12,
                            height: 1.45,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: MergeSemantics(
              child: SizedBox(
                height: 52,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '안내 내용을 확인했어요',
                            style: AppTextStyles.body.copyWith(
                              fontSize: 13,
                              height: 1.45,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            '탈퇴 전 필수 확인',
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 10,
                              height: 1.45,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _agreed,
                      activeThumbColor: AppColors.onPrimary,
                      activeTrackColor: AppColors.primary,
                      onChanged: _withdrawing
                          ? null
                          : (value) => setState(() => _agreed = value),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          AppButton(
            label: '회원 탈퇴',
            loading: _withdrawing,
            onPressed: _agreed ? _withdraw : null,
          ),
          const SizedBox(height: 10),
          AppButton(
            label: '취소하기',
            variant: AppButtonVariant.primary,
            onPressed: _withdrawing ? null : () => context.pop(),
          ),
        ],
      ),
    );
  }
}
