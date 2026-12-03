import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/tab_page_title.dart';

/// 리포트 탭 (REPORT-01~03). 월간 요약·놓친 혜택·과거 비교 화면은 후속 작업이라 지금은 준비 중 안내를 보여준다.
class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TabPageTitle('리포트'),
            Expanded(
              child: Center(
                child: Text(
                  '리포트 화면은 준비 중이에요.',
                  style: AppTextStyles.description,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
