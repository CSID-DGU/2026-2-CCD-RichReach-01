import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/assets/app_assets.dart';
import 'package:frontend/features/onboarding/domain/card_company.dart';
import 'package:frontend/features/onboarding/domain/owned_card.dart';
import 'package:frontend/features/onboarding/presentation/onboarding_images.dart';

OwnedCard _card({String id = 'SHINHAN-2471', String? imageUrl}) => OwnedCard(
  id: id,
  name: '신한 Deep Dream',
  company: CardCompany.shinhan,
  maskedNumber: '2471',
  type: CardType.check,
  analysisStatus: AnalysisStatus.available,
  imageUrl: imageUrl,
);

Future<void> _pump(WidgetTester tester, OwnedCard card) => tester.pumpWidget(
  MaterialApp(
    home: CardFaceImage(card: card, fallback: const Text('CARD')),
  ),
);

ImageProvider? _provider(WidgetTester tester, Finder finder) =>
    tester.widgetList<Image>(finder).map((i) => i.image).firstOrNull;

void main() {
  testWidgets('이미지 주소가 있으면 주소를 먼저 쓰고, 불러오는 동안·실패하면 앱 그림을 보여준다', (tester) async {
    await _pump(tester, _card(imageUrl: 'https://example.com/card.png'));

    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(images.first.image, isA<NetworkImage>());
    // 테스트에서는 네트워크를 쓸 수 없어 앱에 들어 있는 그림으로 바뀐다.
    await tester.pump();
    final local = tester
        .widgetList<Image>(find.byType(Image))
        .map((i) => i.image)
        .whereType<AssetImage>();
    expect(local.single.assetName, AppAssets.cardShinhanDeepDream);
  });

  testWidgets('이미지 주소가 없으면 앱 그림, 둘 다 없으면 기본 그림', (tester) async {
    await _pump(tester, _card());
    expect(
      (_provider(tester, find.byType(Image)) as AssetImage).assetName,
      AppAssets.cardShinhanDeepDream,
    );

    await _pump(tester, _card(id: 'UNKNOWN-1'));
    expect(find.byType(Image), findsNothing);
    expect(find.text('CARD'), findsOneWidget);
  });
}
