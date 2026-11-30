import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../onboarding/data/card_repository.dart';
import '../../onboarding/domain/card_company.dart';
import '../../onboarding/domain/owned_card.dart';

/// 연결한 카드사 하나의 동기화 상태 (`GET /api/connections`의 `status`).
enum ConnectionStatus {
  /// 아직 동기화하지 않았거나 성공했다
  connected('연결 중'),

  /// 동기화하는 중
  syncing('동기화 중'),

  /// 최근 동기화에 실패했다
  failed('확인 필요');

  const ConnectionStatus(this.label);

  final String label;

  static ConnectionStatus fromCode(Object? code) => switch (code) {
    'IN_PROGRESS' => syncing,
    'FAILED' => failed,
    _ => connected,
  };
}

/// SETTINGS-02 카드사 한 곳: 연결 상태와 그 카드사에서 가져온 보유카드.
class ConnectedCompany {
  const ConnectedCompany({
    required this.connectionId,
    required this.company,
    required this.status,
    required this.lastSyncedAt,
    required this.cards,
  });

  /// 카드사 연결 ID. 연결 해제에 쓴다.
  final String connectionId;
  final CardCompany company;
  final ConnectionStatus status;

  /// 마지막으로 동기화에 성공한 시각. 한 번도 없으면 null.
  final DateTime? lastSyncedAt;
  final List<OwnedCard> cards;
}

/// 카드 연결 관리 (SETTINGS-02).
abstract interface class ConnectionManagementRepository {
  /// 연결한 카드사와 카드사별 보유카드. 카드사 목록 순서(예: KB → 우리 → 신한)이다.
  Future<List<ConnectedCompany>> fetchConnections();
}

/// 백엔드 API: `GET /api/connections`(카드사별 연결 상태)와 `GET /api/cards`(보유카드)를 카드사로 묶는다.
/// 앱이 모르는 카드사는 로고·이름이 없어 빼고 보여준다.
class ApiConnectionManagementRepository
    implements ConnectionManagementRepository {
  const ApiConnectionManagementRepository(this._api, this._cards);

  final ApiClient _api;
  final CardRepository _cards;

  @override
  Future<List<ConnectedCompany>> fetchConnections() async {
    final connections = await _api.get(
      ApiPaths.connections,
      parse: (data) => [
        for (final item in data as List? ?? const []) item as Map,
      ],
    );
    final cards = await _cards.fetchCards(const []);
    final companies = {for (final c in CardCompany.values) c.code: c};
    return [
      for (final connection in connections)
        if (companies[connection['cardCompany']] case final company?)
          ConnectedCompany(
            connectionId: '${connection['connectionId']}',
            company: company,
            status: ConnectionStatus.fromCode(connection['status']),
            lastSyncedAt: switch (connection['lastSyncedAt']) {
              final String at => DateTime.parse(at).toLocal(),
              _ => null,
            },
            cards: [
              for (final card in cards)
                if (card.company == company) card,
            ],
          ),
    ]..sort((a, b) => a.company.index.compareTo(b.company.index));
  }
}

/// 가짜 데이터 (Figma SETTINGS-02 예시: 신한·KB·우리).
class FakeConnectionManagementRepository
    implements ConnectionManagementRepository {
  FakeConnectionManagementRepository({
    this.delay = const Duration(milliseconds: 300),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Duration delay;
  final DateTime Function() _now;

  @override
  Future<List<ConnectedCompany>> fetchConnections() async {
    await Future<void>.delayed(delay);
    final today = _now();
    final synced = DateTime(today.year, today.month, today.day, 14, 30);
    return [
      for (final card in FakeCardRepository.sampleCards(const [
        CardCompany.kb,
        CardCompany.woori,
        CardCompany.shinhan,
      ]))
        ConnectedCompany(
          connectionId: 'fake-${card.company.code}',
          company: card.company,
          status: ConnectionStatus.connected,
          lastSyncedAt: synced,
          cards: [card],
        ),
    ];
  }
}
