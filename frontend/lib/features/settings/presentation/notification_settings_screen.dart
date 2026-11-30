import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/primary_button.dart';
import '../application/settings_providers.dart';
import '../data/notification_settings_repository.dart';
import 'settings_widgets.dart';

/// SETTINGS-06 알림 설정. 서버에 알림 설정 API와 푸시 발송이 없어, 값은 기기에 둔다.
class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends ConsumerState<NotificationSettingsScreen>
    with WidgetsBindingObserver {
  /// 저장된 값과, 화면에서 바꾼 값. 불러오기 전이면 null.
  Map<NotificationKind, bool>? _saved;
  Map<NotificationKind, bool>? _settings;
  bool? _deviceEnabled;
  bool _saving = false;

  bool get _changed {
    final saved = _saved;
    final settings = _settings;
    if (saved == null || settings == null) return false;
    return NotificationKind.values.any((k) => saved[k] != settings[k]);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 기기 설정에서 돌아오면 알림 권한을 다시 확인한다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkDevice();
  }

  Future<void> _load() async {
    final settings = await ref
        .read(notificationSettingsRepositoryProvider)
        .fetch();
    if (!mounted) return;
    setState(() {
      _saved = settings;
      _settings = {...settings};
    });
    await _checkDevice();
  }

  Future<void> _checkDevice() async {
    final enabled = await ref.read(deviceNotificationsProvider).areEnabled();
    if (mounted) setState(() => _deviceEnabled = enabled);
  }

  Future<void> _save() async {
    final settings = _settings;
    if (settings == null) return;
    setState(() => _saving = true);
    try {
      await ref.read(notificationSettingsRepositoryProvider).save(settings);
      if (!mounted) return;
      setState(() => _saved = {...settings});
      _showMessage('알림 설정을 저장했어요.');
    } catch (_) {
      _showMessage('저장하지 못했어요. 잠시 후 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openDeviceSettings() async {
    final opened = await ref.read(deviceNotificationsProvider).openSettings();
    if (!opened) _showMessage('기기 설정 앱의 알림 메뉴에서 변경해 주세요.');
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    return SettingsScaffold(
      title: '알림 설정',
      body: settings == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              children: [
                SettingsCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  child: Column(
                    children: [
                      for (final kind in NotificationKind.values)
                        SettingsToggleRow(
                          title: kind.title,
                          description: kind.description,
                          value: settings[kind] ?? true,
                          onChanged: _saving
                              ? null
                              : (on) => setState(() => settings[kind] = on),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _DevicePermission(
                  enabled: _deviceEnabled,
                  onOpenSettings: _openDeviceSettings,
                ),
                const SizedBox(height: 10),
                PrimaryButton(
                  label: '변경사항 저장하기',
                  loading: _saving,
                  onPressed: _changed && !_saving ? _save : null,
                ),
              ],
            ),
    );
  }
}

/// 기기 알림 권한 안내와 기기 설정 열기.
class _DevicePermission extends StatelessWidget {
  const _DevicePermission({
    required this.enabled,
    required this.onOpenSettings,
  });

  /// 모르면 null (확인할 수 없는 기기)
  final bool? enabled;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final status = switch (enabled) {
      true => '현재 허용됨 · 기기 설정에서도 변경할 수 있어요.',
      false => '현재 꺼져 있어요 · 알림을 받으려면 기기 설정에서 허용해 주세요.',
      null => '기기 설정에서 앱 알림을 변경할 수 있어요.',
    };
    return SettingsCard(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '기기 알림 권한',
            style: AppTextStyles.body.copyWith(
              fontSize: 13,
              height: 1.45,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            status,
            style: AppTextStyles.caption.copyWith(
              fontSize: 10,
              height: 1.45,
              color: enabled == false
                  ? AppColors.error
                  : AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          InkWell(
            onTap: onOpenSettings,
            child: Text(
              '기기 설정 열기 ›',
              style: AppTextStyles.caption.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
