import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_config.dart';
import '../../../core/network/api_providers.dart';
import '../data/benefit_meta_repository.dart';

/// 카드 혜택 자료 기준일 저장소. `USE_FAKE_API=false`면 백엔드 API를 쓴다.
final benefitMetaRepositoryProvider = Provider<BenefitMetaRepository>(
  (ref) => ApiConfig.useFakeApi
      ? const FakeBenefitMetaRepository()
      : ApiBenefitMetaRepository(ref.watch(apiClientProvider)),
);

/// 혜택 계산 기준 문구 (예: "2026.10. 기준"). 모르거나 불러오지 못하면 null.
final benefitBasisLabelProvider = FutureProvider<String?>((ref) async {
  try {
    return benefitBasisLabel(
      await ref.watch(benefitMetaRepositoryProvider).fetchSourceDate(),
    );
  } catch (_) {
    return null;
  }
});
