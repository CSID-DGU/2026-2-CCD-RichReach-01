import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';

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

/// 회원 정보 조회·수정.
abstract interface class ProfileRepository {
  Future<Profile> fetch();

  /// 이름을 바꾼다.
  Future<void> saveName(String name);
}

/// 백엔드 #386: `GET /api/users/me`(이름·이메일·휴대폰 번호), `PATCH /api/users/me`(이름).
class ApiProfileRepository implements ProfileRepository {
  const ApiProfileRepository(this._api);

  final ApiClient _api;

  @override
  Future<Profile> fetch() => _api.get(ApiPaths.userMe, parse: _profileOf);

  @override
  Future<void> saveName(String name) =>
      _api.patch(ApiPaths.userMe, body: {'name': name.trim()}, parse: (_) {});

  static Profile _profileOf(Object? data) {
    final json = data as Map;
    String? text(String key) => switch (json[key]) {
      final String v when v.trim().isNotEmpty => v.trim(),
      _ => null,
    };
    return Profile(
      name: text('name'),
      email: text('email'),
      phoneNumber: switch (text('phoneNumber')) {
        final phone? => phone.replaceAll(RegExp(r'[^0-9]'), ''),
        null => null,
      },
    );
  }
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
