import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app/app_route.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/network/api_config.dart';
import 'package:frontend/core/network/token_storage.dart';
import 'package:frontend/features/plan/data/benefit_meta_repository.dart';

import '../../helpers/finders.dart';
import '../../helpers/pump_app.dart';

/// 정해 둔 `data`로 답하는 가짜 서버.
class _FakeServer implements HttpClientAdapter {
  _FakeServer(this.data);

  final Object? data;
  final paths = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add(options.uri.path);
    return ResponseBody.fromString(
      jsonEncode({
        'success': true,
        'code': 'SUCCESS',
        'message': '',
        'data': data,
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

ApiBenefitMetaRepository _repository(_FakeServer server) =>
    ApiBenefitMetaRepository(
      ApiClient.create(
        baseUrl: 'http://test',
        tokens: MemoryTokenStorage(
          const AuthTokens(accessToken: 'access', refreshToken: 'refresh'),
        ),
        onSessionExpired: () {},
        adapter: server,
      ),
    );

void main() {
  test('GET /api/benefits/meta의 sourceSnapshotDate를 읽고, 없으면 null', () async {
    final server = _FakeServer({'sourceSnapshotDate': '2026-09-03'});
    expect(await _repository(server).fetchSourceDate(), DateTime(2026, 9, 3));
    expect(server.paths, [ApiPaths.benefitMeta]);

    expect(
      await _repository(_FakeServer({'sourceSnapshotDate': null}))
          .fetchSourceDate(),
      isNull,
    );
  });

  test('기준 문구는 월까지 보여준다', () {
    expect(benefitBasisLabel(DateTime(2026, 9, 3)), '2026.09. 기준');
    expect(benefitBasisLabel(null), isNull);
  });

  testWidgets('설정 홈의 혜택 계산 기준에 자료 기준월을 보여준다', (tester) async {
    await pumpAppAt(tester, AppRoute.settings);

    expect(findText('카드사 공개 혜택 자료 · 2026.10. 기준'), findsOneWidget);
  });
}
