import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../home/application/home_providers.dart';
import '../../onboarding/application/card_connection_providers.dart';
import '../../onboarding/application/onboarding_data_providers.dart';
import '../../onboarding/domain/card_connection.dart';
import '../../plan/application/monthly_plan_providers.dart';
import '../../report/application/report_providers.dart';
import 'settings_providers.dart';

/// 서버가 이미 동기화하고 있음 (`POST /api/connections/sync`의 409).
const syncInProgressCode = 'CONN-007';

/// "지금 동기화" 결과.
sealed class SyncOutcome {
  const SyncOutcome();

  /// 화면에 보여줄 안내
  String get message;
}

/// 연결한 카드사가 없어 동기화할 것이 없음.
class NothingToSync extends SyncOutcome {
  const NothingToSync();

  @override
  String get message => '연결한 카드사가 없어요. 카드 연결 관리에서 카드사를 연결해 주세요.';
}

/// 동기화를 마침. [failed]는 거래를 불러오지 못한 카드사 결과.
class SyncFinished extends SyncOutcome {
  const SyncFinished(this.failed);

  final List<CardConnectionResult> failed;

  @override
  String get message => switch (failed) {
    [] => '거래내역을 새로 불러왔어요.',
    [final one] =>
      '${one.company.name} 거래를 불러오지 못했어요.'
          '${one.failureReason == null ? '' : ' ${one.failureReason}'}',
    _ => '${failed.map((r) => r.company.name).join(', ')} 거래를 불러오지 못했어요.',
  };
}

/// 동기화를 시작하지 못함 (이미 진행 중, 네트워크 오류 등).
class SyncFailed extends SyncOutcome {
  const SyncFailed(this.message);

  @override
  final String message;
}

/// 연결한 카드사 전체의 보유카드와 승인내역을 지금 불러온다 (`POST /api/connections/sync` → 작업 상태 조회).
/// 끝나면 연결 요약·보유카드·사용 내역을 다시 불러오고, 서버가 새 거래로 다시 계산한 월간 플랜을 기다린다.
/// 화면이 닫혀도 끝까지 하도록 [ProviderContainer]로 부른다.
Future<SyncOutcome> syncTransactionsNow(ProviderContainer container) async {
  try {
    final connected = await container.read(connectionListProvider.future);
    final companies = [for (final c in connected) c.company];
    if (companies.isEmpty) return const NothingToSync();

    final last = await container
        .read(cardConnectionRepositoryProvider)
        .connect(companies)
        .last;
    return SyncFinished([
      for (final result in last.results ?? const <CardConnectionResult>[])
        if (!result.isSuccess) result,
    ]);
  } on ApiException catch (e) {
    return SyncFailed(
      e.code == syncInProgressCode
          ? '이미 거래내역을 불러오고 있어요. 잠시 후 다시 확인해 주세요.'
          : e.userMessage,
    );
  } catch (_) {
    return const SyncFailed('거래내역을 불러오지 못했어요. 잠시 후 다시 시도해 주세요.');
  } finally {
    container
      ..invalidate(accountSummaryProvider)
      ..invalidate(connectionListProvider)
      ..invalidate(ownedCardsProvider)
      ..invalidate(currentMonthSpendingProvider)
      // 새로 들어온 거래로 리포트 달 목록과 리포트를 다시 받는다.
      ..invalidate(reportMonthsProvider)
      ..invalidate(monthlyReportProvider);
    // 새 거래가 들어오면 서버가 이번 달 플랜을 다시 계산한다. 다시 불러와 계산이 끝나길 기다린다.
    refreshPlanAfterSelection(container);
  }
}
