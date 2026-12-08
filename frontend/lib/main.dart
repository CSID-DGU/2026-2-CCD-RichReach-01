import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/app_restart.dart';
import 'app/provider_retry.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 로그아웃·탈퇴하면 ProviderScope째 새로 만들어 이전 계정의 화면 데이터를 지운다.
  runApp(
    AppRestart(
      builder: (_) =>
          const ProviderScope(retry: noProviderRetry, child: RichReachApp()),
    ),
  );
}
