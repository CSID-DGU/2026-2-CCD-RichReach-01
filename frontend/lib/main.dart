import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/app_restart.dart';
import 'app/provider_retry.dart';
import 'core/demo/demo_fixture.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DemoFixture.load();
  // 로그아웃·탈퇴하면 ProviderScope째 새로 만들어 이전 계정의 화면 데이터를 지운다.
  runApp(
    AppRestart(
      builder: (_) =>
          const ProviderScope(retry: noProviderRetry, child: RichReachApp()),
    ),
  );
}
