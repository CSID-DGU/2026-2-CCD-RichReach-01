import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_restart.dart';
import '../../../app/app_route.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../auth/application/auth_providers.dart';
import '../application/settings_providers.dart';
import '../data/account_repository.dart';
import 'settings_widgets.dart';

/// SETTINGS-01 설정 홈 (설정 탭 첫 화면).
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();

  /// "오늘 14:30 업데이트", 다른 날이면 "11월 28일 14:30 업데이트", 동기화 전이면 안내.
  static String syncDescription(AccountSummary? summary, DateTime now) {
    final at = summary?.lastSyncedAt;
    if (summary == null) return '마지막 동기화 시각';
    if (at == null) return '아직 동기화하지 않았어요';
    return '${syncTimeOf(at, now)} 업데이트';
  }

  /// 동기화 시각: 오늘이면 "오늘 14:30", 아니면 "11월 28일 14:30".
  static String syncTimeOf(DateTime at, DateTime now) {
    String two(int v) => v.toString().padLeft(2, '0');
    final time = '${two(at.hour)}:${two(at.minute)}';
    final today =
        at.year == now.year && at.month == now.month && at.day == now.day;
    return today ? '오늘 $time' : '${at.month}월 ${at.day}일 $time';
  }
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _loggingOut = false;

  void _comingSoon(String title) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$title 화면은 준비 중이에요.')));
  }

  Future<void> _logout() async {
    if (_loggingOut || await showLogoutDialog(context) != true) return;
    setState(() => _loggingOut = true);
    await ref.read(accountRepositoryProvider).logout();
    if (!mounted) return;
    // 이전 계정의 화면 데이터가 남지 않도록 앱을 처음부터 다시 시작한다 (시작 화면 → 로그인).
    if (!AppRestart.restart(context)) context.go(AppRoute.login.path);
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(accountSummaryProvider).value;
    final now = ref.watch(settingsClockProvider)();
    return SettingsScaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        children: [
          _ProfileCard(email: summary?.email),
          const SizedBox(height: 12),
          const SettingsSectionTitle('카드와 데이터'),
          const SizedBox(height: 12),
          SettingsCard(
            child: Column(
              children: [
                SettingsMenuRow(
                  title: '카드 연결 관리',
                  description: summary == null
                      ? '연결한 카드사와 카드'
                      : '${summary.companyCount}개 카드사 · ${summary.cardCount}개 카드',
                  onTap: () => context.push(AppRoute.connectionManagement.path),
                ),
                const SettingsDivider(),
                SettingsMenuRow(
                  title: '거래내역 동기화',
                  description: SettingsScreen.syncDescription(summary, now),
                ),
                const SettingsDivider(),
                const SettingsMenuRow(
                  title: '혜택 계산 기준',
                  description: '카드사 공개 혜택 자료 기준',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const SettingsSectionTitle('계정과 앱'),
          const SizedBox(height: 12),
          SettingsCard(
            child: Column(
              children: [
                SettingsMenuRow(
                  title: '내 정보',
                  description: '이름·이메일 관리',
                  onTap: () => _comingSoon('내 정보'),
                ),
                const SettingsDivider(),
                SettingsMenuRow(
                  title: '비밀번호 변경',
                  description: '이메일 인증 후 변경',
                  onTap: () {
                    ref
                        .read(passwordResetProvider.notifier)
                        .startChange(summary?.email);
                    context.push(AppRoute.resetPassword.path);
                  },
                ),
                const SettingsDivider(),
                SettingsMenuRow(
                  title: '알림 설정',
                  description: '플랜·혜택 알림',
                  onTap: () => _comingSoon('알림 설정'),
                ),
                const SettingsDivider(),
                SettingsMenuRow(
                  title: '로그아웃',
                  description: '현재 기기에서 로그아웃',
                  showChevron: false,
                  onTap: _logout,
                ),
                const SettingsDivider(),
                SettingsMenuRow(
                  title: '회원 탈퇴',
                  description: '계정과 연결된 정보 삭제',
                  showChevron: false,
                  onTap: () => context.push(AppRoute.withdraw.path),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 프로필: 사람 아이콘과 로그인한 이메일. 이름은 서버 조회 API가 없어 "카드루트 회원"으로 둔다.
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.email});

  final String? email;

  @override
  Widget build(BuildContext context) {
    return SettingsCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: AppColors.primarySubtle,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.account_circle,
              size: 36,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '카드루트 회원',
                  style: AppTextStyles.body.copyWith(
                    fontSize: 15,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (email case final email?)
                  Text(
                    email,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      fontSize: 11,
                      height: 1.45,
                      color: AppColors.textSecondary,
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
