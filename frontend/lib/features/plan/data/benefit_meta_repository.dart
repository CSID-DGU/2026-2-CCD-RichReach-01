import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';

/// 혜택 계산에 쓰는 카드 혜택 자료의 기준일.
abstract interface class BenefitMetaRepository {
  /// 혜택 원문을 수집한 날짜 중 가장 오래된 날짜. 카드 상품이 없으면 null.
  Future<DateTime?> fetchSourceDate();
}

/// 백엔드 #388: `GET /api/benefits/meta`의 `sourceSnapshotDate`.
/// 실제보다 최신으로 보이지 않게 가장 오래된 수집일을 준다 (검토 수정값을 반영한 날과는 다르다).
class ApiBenefitMetaRepository implements BenefitMetaRepository {
  const ApiBenefitMetaRepository(this._api);

  final ApiClient _api;

  @override
  Future<DateTime?> fetchSourceDate() => _api.get(
    ApiPaths.benefitMeta,
    parse: (data) => switch ((data as Map?)?['sourceSnapshotDate']) {
      final String date => DateTime.tryParse(date),
      _ => null,
    },
  );
}

/// 가짜 데이터: 고정 기준일.
class FakeBenefitMetaRepository implements BenefitMetaRepository {
  const FakeBenefitMetaRepository({this.date});

  final DateTime? date;

  @override
  Future<DateTime?> fetchSourceDate() async => date ?? DateTime(2026, 10, 15);
}

/// "2026.10. 기준" (월까지). 날짜를 모르면 null.
String? benefitBasisLabel(DateTime? date) => date == null
    ? null
    : '${date.year}.${date.month.toString().padLeft(2, '0')}. 기준';
