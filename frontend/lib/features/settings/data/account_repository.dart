import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/network/token_storage.dart';

/// 설정 홈(SETTINGS-01)에 보여줄 계정 요약.
class AccountSummary {
  const AccountSummary({
    required this.email,
    required this.companyCount,
    required this.cardCount,
    required this.lastSyncedAt,
  });

  /// 로그인한 이메일. 이 기능 전에 로그인해 저장된 값이 없으면 null.
  final String? email;

  /// 연결한 카드사 수와, 카드사들에서 가져온 카드 수
  final int companyCount;
  final int cardCount;

  /// 마지막으로 동기화에 성공한 시각. 한 번도 없으면 null.
  final DateTime? lastSyncedAt;
}

/// 설정의 계정 기능: 요약, 로그아웃, 회원 탈퇴.
abstract interface class AccountRepository {
  Future<AccountSummary> fetchSummary();

  /// 서버의 로그인을 끝내고 기기에 저장한 토큰·이메일을 지운다.
  /// 서버 요청이 실패해도(이미 만료 등) 기기의 로그인 정보는 지운다.
  Future<void> logout();

  /// 계정과 연결된 정보를 모두 지운다. 성공하면 기기의 로그인 정보도 지운다.
  Future<void> withdraw();
}

/// 백엔드 API.
/// - 요약: `GET /api/connections` (카드사별 카드 수, 마지막 동기화 시각)
/// - 로그아웃: `POST /api/auth/logout` (refresh 토큰 폐기)
/// - 회원 탈퇴: `DELETE /api/users/me` (`{"agreed": true}`, 백엔드 #304)
class ApiAccountRepository implements AccountRepository {
  const ApiAccountRepository(this._api, this._tokens);

  final ApiClient _api;
  final TokenStorage _tokens;

  @override
  Future<AccountSummary> fetchSummary() async {
    final email = await _tokens.readEmail();
    final connections = await _api.get(
      ApiPaths.connections,
      parse: (data) => [
        for (final item in data as List? ?? const []) item as Map,
      ],
    );
    final synced = [
      for (final c in connections)
        if (c['lastSyncedAt'] case final String at)
          DateTime.parse(at).toLocal(),
    ]..sort();
    return AccountSummary(
      email: email,
      companyCount: connections.length,
      cardCount: connections.fold(
        0,
        (sum, c) => sum + (c['cardCount'] as int? ?? 0),
      ),
      lastSyncedAt: synced.lastOrNull,
    );
  }

  @override
  Future<void> logout() async {
    final tokens = await _tokens.read();
    try {
      if (tokens != null) {
        await _api.post(
          ApiPaths.logout,
          body: {'refreshToken': tokens.refreshToken},
          authenticated: false,
          parse: (_) {},
        );
      }
    } catch (_) {
      // 서버가 토큰을 이미 모르거나 연결이 안 돼도 기기에서는 로그아웃한다.
    } finally {
      await _tokens.clear();
    }
  }

  @override
  Future<void> withdraw() async {
    await _api.delete(ApiPaths.userMe, body: {'agreed': true}, parse: (_) {});
    await _tokens.clear();
  }
}

/// 가짜 데이터 (Figma SETTINGS-01 예시 값).
class FakeAccountRepository implements AccountRepository {
  FakeAccountRepository({
    this.delay = const Duration(milliseconds: 300),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Duration delay;
  final DateTime Function() _now;

  @override
  Future<AccountSummary> fetchSummary() async {
    await Future<void>.delayed(delay);
    final today = _now();
    return AccountSummary(
      email: 'rich@cardroute.kr',
      companyCount: 3,
      cardCount: 5,
      lastSyncedAt: DateTime(today.year, today.month, today.day, 14, 30),
    );
  }

  @override
  Future<void> logout() => Future<void>.delayed(delay);

  @override
  Future<void> withdraw() => Future<void>.delayed(delay);
}
