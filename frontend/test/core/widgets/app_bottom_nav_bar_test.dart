import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app/app_route.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/app_bottom_nav_bar.dart';
import 'package:frontend/core/assets/app_assets.dart';

Future<void> _pump(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        bottomNavigationBar: AppBottomNavBar(
          items: [
            for (final tab in AppRoute.tabs)
              BottomNavItem(label: tab.title, icon: AppAssets.navigationHome),
          ],
          currentIndex: 3,
          onTap: (_) {},
        ),
      ),
    ),
  );
}

void main() {
  test('하단 탭은 홈·월간 플랜·카드 추천·리포트·설정 5개', () {
    expect(
      [for (final t in AppRoute.tabs) t.title],
      ['홈', '월간 플랜', '카드 추천', '리포트', '설정'],
    );
  });

  for (final width in [414.0, 360.0, 320.0]) {
    testWidgets('너비 ${width.toInt()}에서도 5개 탭이 넘치지 않는다', (tester) async {
      await _pump(tester, width);
      expect(tester.takeException(), isNull);
      for (final tab in AppRoute.tabs) {
        expect(find.text(tab.title), findsOneWidget);
      }
    });
  }
}
