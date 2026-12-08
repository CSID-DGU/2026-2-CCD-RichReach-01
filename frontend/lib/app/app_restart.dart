import 'package:flutter/widgets.dart';

/// 앱을 처음 켠 상태로 다시 만든다. 로그아웃·회원 탈퇴 뒤 이전 계정의 화면 데이터(플랜, 거래, 카드 등)가
/// 남지 않도록 [ProviderScope]째 새로 만들고, 앱은 시작 화면(스플래시)부터 다시 시작한다.
///
/// `main`에서 앱 전체를 감싼다. 감싸지 않은 곳(위젯 테스트)에서는 [restart]가 false를 돌려준다.
class AppRestart extends StatefulWidget {
  const AppRestart({super.key, required this.builder});

  final WidgetBuilder builder;

  /// 앱을 다시 시작한다. [AppRestart]로 감싸지 않았으면 아무것도 하지 않고 false.
  static bool restart(BuildContext context) {
    final state = context.findAncestorStateOfType<_AppRestartState>();
    state?._restart();
    return state != null;
  }

  @override
  State<AppRestart> createState() => _AppRestartState();
}

class _AppRestartState extends State<AppRestart> {
  var _generation = 0;

  void _restart() => setState(() => _generation++);

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: ValueKey(_generation),
    child: Builder(builder: widget.builder),
  );
}
