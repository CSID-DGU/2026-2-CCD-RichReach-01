import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 로그인 토큰 한 쌍.
class AuthTokens {
  const AuthTokens({required this.accessToken, required this.refreshToken});

  final String accessToken;
  final String refreshToken;

  /// 서버 응답 `{ "accessToken": "...", "refreshToken": "..." }`
  static AuthTokens? fromJson(Object? json) {
    if (json is! Map) return null;
    final access = json['accessToken'];
    final refresh = json['refreshToken'];
    if (access is! String || refresh is! String) return null;
    return AuthTokens(accessToken: access, refreshToken: refresh);
  }
}

/// 로그인 토큰 저장소. 토큰은 로그에 남기지 않는다.
abstract interface class TokenStorage {
  Future<AuthTokens?> read();
  Future<void> write(AuthTokens tokens);

  /// 로그인할 때 입력한 이메일 (설정 홈 프로필). 서버에 회원 정보 조회 API가 없어 기기에 둔다.
  Future<String?> readEmail();
  Future<void> writeEmail(String email);

  /// 토큰과 이메일을 모두 지운다 (로그아웃·탈퇴).
  Future<void> clear();
}

/// 기기의 안전한 저장소(Android Keystore, iOS Keychain)에 토큰을 둔다.
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _accessKey = 'auth.accessToken';
  static const _refreshKey = 'auth.refreshToken';
  static const _emailKey = 'auth.email';

  @override
  Future<AuthTokens?> read() async {
    final access = await _storage.read(key: _accessKey);
    final refresh = await _storage.read(key: _refreshKey);
    if (access == null || refresh == null) return null;
    return AuthTokens(accessToken: access, refreshToken: refresh);
  }

  @override
  Future<void> write(AuthTokens tokens) async {
    await _storage.write(key: _accessKey, value: tokens.accessToken);
    await _storage.write(key: _refreshKey, value: tokens.refreshToken);
  }

  @override
  Future<String?> readEmail() => _storage.read(key: _emailKey);

  @override
  Future<void> writeEmail(String email) =>
      _storage.write(key: _emailKey, value: email);

  @override
  Future<void> clear() async {
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
    await _storage.delete(key: _emailKey);
  }
}

/// 메모리에만 두는 저장소 (테스트용).
class MemoryTokenStorage implements TokenStorage {
  MemoryTokenStorage([this._tokens, this._email]);

  AuthTokens? _tokens;
  String? _email;

  @override
  Future<AuthTokens?> read() async => _tokens;

  @override
  Future<void> write(AuthTokens tokens) async => _tokens = tokens;

  @override
  Future<String?> readEmail() async => _email;

  @override
  Future<void> writeEmail(String email) async => _email = email;

  @override
  Future<void> clear() async {
    _tokens = null;
    _email = null;
  }
}
