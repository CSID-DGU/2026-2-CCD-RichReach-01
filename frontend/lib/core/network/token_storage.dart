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

  /// 이 계정에 대해 기기에만 두는 값 (예: 이름·휴대폰 번호, 알림 설정). 서버 API가 생기기 전까지 쓴다.
  Future<String?> readValue(String key);
  Future<void> writeValue(String key, String value);

  /// 토큰·이메일과 계정 값을 모두 지운다 (로그아웃·탈퇴).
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

  /// 계정 값 키 앞에 붙여, 로그아웃할 때 함께 지운다.
  static const _valuePrefix = 'account.';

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
  Future<String?> readValue(String key) =>
      _storage.read(key: '$_valuePrefix$key');

  @override
  Future<void> writeValue(String key, String value) =>
      _storage.write(key: '$_valuePrefix$key', value: value);

  @override
  Future<void> clear() async {
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
    await _storage.delete(key: _emailKey);
    final all = await _storage.readAll();
    for (final key in all.keys) {
      if (key.startsWith(_valuePrefix)) await _storage.delete(key: key);
    }
  }
}

/// 메모리에만 두는 저장소 (테스트용).
class MemoryTokenStorage implements TokenStorage {
  MemoryTokenStorage([this._tokens, this._email]);

  AuthTokens? _tokens;
  String? _email;
  final _values = <String, String>{};

  @override
  Future<AuthTokens?> read() async => _tokens;

  @override
  Future<void> write(AuthTokens tokens) async => _tokens = tokens;

  @override
  Future<String?> readEmail() async => _email;

  @override
  Future<void> writeEmail(String email) async => _email = email;

  @override
  Future<String?> readValue(String key) async => _values[key];

  @override
  Future<void> writeValue(String key, String value) async =>
      _values[key] = value;

  @override
  Future<void> clear() async {
    _tokens = null;
    _email = null;
    _values.clear();
  }
}
