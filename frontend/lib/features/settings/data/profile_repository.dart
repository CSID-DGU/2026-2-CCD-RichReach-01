import '../../../core/network/token_storage.dart';

/// 기기에 둔 회원 정보 키 ([TokenStorage.readValue]).
abstract final class ProfileKeys {
  static const name = 'profile.name';

  /// 숫자만 (예: 01012345678)
  static const phoneNumber = 'profile.phoneNumber';
}

/// 내 정보 (SETTINGS-04).
class Profile {
  const Profile({
    required this.name,
    required this.email,
    required this.phoneNumber,
  });

  /// 모르면 null (회원가입을 이 기능 전에 했거나 다른 기기에서 했을 때)
  final String? name;
  final String? email;

  /// 숫자만. 모르면 null.
  final String? phoneNumber;

  /// 휴대폰 번호 일부를 가린다: 01012345678 → "010-12**-56**"
  static String? maskPhone(String? digits) {
    if (digits == null || digits.length < 10) return null;
    final first = digits.substring(0, 3);
    final middle = digits.substring(3, digits.length - 4);
    final last = digits.substring(digits.length - 4);
    String keep2(String part) =>
        '${part.substring(0, 2)}${'*' * (part.length - 2)}';
    return '$first-${keep2(middle)}-${keep2(last)}';
  }
}

/// 회원 정보 조회·수정. 서버에 회원 정보 API가 없어 지금은 기기에 둔 값을 쓴다 ([LocalProfileRepository]).
/// API가 생기면 이 인터페이스의 서버 구현으로 바꾼다.
abstract interface class ProfileRepository {
  Future<Profile> fetch();

  /// 이름을 바꾼다.
  Future<void> saveName(String name);
}

/// 기기에 저장한 값 (회원가입·로그인할 때 저장). 로그아웃·탈퇴하면 지워진다.
class LocalProfileRepository implements ProfileRepository {
  const LocalProfileRepository(this._storage);

  final TokenStorage _storage;

  @override
  Future<Profile> fetch() async => Profile(
    name: await _storage.readValue(ProfileKeys.name),
    email: await _storage.readEmail(),
    phoneNumber: await _storage.readValue(ProfileKeys.phoneNumber),
  );

  @override
  Future<void> saveName(String name) =>
      _storage.writeValue(ProfileKeys.name, name.trim());
}

/// 가짜 데이터 (Figma SETTINGS-04 예시 값). 바꾼 이름은 이 객체 안에서만 유지된다.
class FakeProfileRepository implements ProfileRepository {
  FakeProfileRepository({this.delay = const Duration(milliseconds: 200)});

  final Duration delay;
  var _name = '김리치';

  @override
  Future<Profile> fetch() async {
    await Future<void>.delayed(delay);
    return Profile(
      name: _name,
      email: 'rich@cardroute.kr',
      phoneNumber: '01012345678',
    );
  }

  @override
  Future<void> saveName(String name) async {
    await Future<void>.delayed(delay);
    _name = name.trim();
  }
}
