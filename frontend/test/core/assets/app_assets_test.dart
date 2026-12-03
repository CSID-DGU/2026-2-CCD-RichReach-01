import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/assets/app_assets.dart';
import 'package:frontend/features/onboarding/data/card_repository.dart';
import 'package:frontend/features/onboarding/domain/card_company.dart';
import 'package:frontend/features/onboarding/domain/owned_card.dart';
import 'package:frontend/features/onboarding/presentation/onboarding_images.dart';

void main() {
  test('AppAssets의 모든 파일이 있다', () {
    for (final path in AppAssets.all) {
      expect(File(path).existsSync(), isTrue, reason: path);
    }
  });

  test('assets/images의 파일은 모두 AppAssets에 등록돼 있다 (쓰지 않는 파일 방지)', () {
    final files = Directory('assets/images')
        .listSync(recursive: true)
        .whereType<File>()
        .map((f) => f.path.replaceAll(r'\', '/'))
        .where((path) => !path.split('/').last.startsWith('.'))
        .toSet();
    expect(files, AppAssets.all.toSet());
  });

  test('pubspec.yaml에 그림 폴더가 모두 등록돼 있다', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final folders = AppAssets.all
        .map((path) => path.substring(0, path.lastIndexOf('/') + 1))
        .toSet();
    for (final folder in folders) {
      expect(pubspec, contains('- $folder'), reason: folder);
    }
  });

  test('모든 카드사에 로고가 있고 서로 다르다', () {
    final logos = CardCompany.values.map(companyLogoAsset).toSet();
    expect(logos, hasLength(CardCompany.values.length));
    expect(AppAssets.all, containsAll(logos));
  });

  test('가짜 데이터의 카드 3장은 카드 이미지가 있고, 그 외 카드는 없다', () {
    final cards = FakeCardRepository.sampleCards(CardCompany.values);
    final withImage = cards.where((c) => cardImageAsset(c) != null);
    expect(withImage.map((c) => c.name), [
      'KB My WE:SH',
      '우리 카드의정석',
      '신한 Deep Dream',
    ]);
  });

  test('실제 상품 카드는 카드사와 이름에 든 상품명으로 이미지를 찾는다', () {
    OwnedCard card(CardCompany company, String name) => OwnedCard(
      id: '1',
      name: name,
      company: company,
      maskedNumber: '0001',
      type: CardType.check,
      analysisStatus: AnalysisStatus.available,
    );

    expect(
      cardImageAsset(card(CardCompany.shinhan, '신한카드 Hey Young 체크')),
      AppAssets.cardShinhanHeyYoung,
    );
    expect(
      largeCardImageAsset(card(CardCompany.nh, '올바른NEW HAVE체크카드')),
      AppAssets.cardNhAllbareunNewHaveLarge,
    );
    expect(
      cardImageAsset(card(CardCompany.bc, 'BC 이지캐시백 체크')),
      AppAssets.cardBcEasyCashback,
    );
    expect(
      largeCardImageAsset(card(CardCompany.woori, '우리 K-패스 쿠키 체크')),
      AppAssets.cardWooriKpassCookieLarge,
    );
    expect(
      cardImageAsset(
        card(CardCompany.bc, cardDisplayName('IBK포인트(3.8)|IBK기업은행')),
      ),
      AppAssets.cardBcIbkPoint38,
    );
    expect(
      cardImageAsset(card(CardCompany.nh, '전남청년 문화복지카드(체크)')),
      AppAssets.cardNhJeonnamYouthCulture,
    );
    expect(
      largeCardImageAsset(card(CardCompany.nh, '화순사랑 체크카드')),
      AppAssets.cardNhHwasunLoveLarge,
    );
    // 카드사가 다르면 이름이 같아도 쓰지 않는다.
    expect(cardImageAsset(card(CardCompany.kb, 'Hey Young')), isNull);
  });

  testWidgets('디자인 그림이 없는 카드는 서버 이미지 주소를 쓰고, 불러오지 못하면 기본 그림을 보여준다', (
    tester,
  ) async {
    const withUrl = OwnedCard(
      id: '9',
      name: '이미지 주소만 있는 카드',
      company: CardCompany.hyundai,
      maskedNumber: '0009',
      type: CardType.check,
      analysisStatus: AnalysisStatus.available,
      imageUrl: 'https://img.example.com/card.png',
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: CardImage(card: withUrl)),
      ),
    );
    expect(find.byType(Image), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<NetworkImage>());
    // 테스트 환경에서는 주소를 불러오지 못해 기본 그림("CARD")을 보여준다.
    await tester.pumpAndSettle();
    expect(find.text('CARD'), findsOneWidget);

    const noImage = OwnedCard(
      id: '10',
      name: '그림 없는 카드',
      company: CardCompany.hyundai,
      maskedNumber: '0010',
      type: CardType.check,
      analysisStatus: AnalysisStatus.available,
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: CardImage(card: noImage)),
      ),
    );
    expect(find.byType(Image), findsNothing);
    expect(find.text('CARD'), findsOneWidget);
  });

  testWidgets('브랜드 SVG를 오류 없이 그린다', (tester) async {
    for (final path in [
      AppAssets.brandHeaderSymbol,
      AppAssets.brandPrimaryLockup,
      AppAssets.brandPrimarySymbol,
    ]) {
      await tester.pumpWidget(
        MaterialApp(home: Center(child: SvgPicture.asset(path, height: 40))),
      );
      // SVG는 비동기로 읽으므로 실제 파일 읽기를 기다린다.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: path);
    }
  });

  testWidgets('업종 SVG를 오류 없이 그린다', (tester) async {
    for (final path in [
      AppAssets.iconRestaurant,
      AppAssets.iconCafe,
      AppAssets.iconConvenienceStore,
      AppAssets.iconShopping,
      AppAssets.iconTransportation,
      AppAssets.iconFuelAutomotive,
      AppAssets.iconLifeHealth,
      AppAssets.iconTelecomRecurring,
      AppAssets.iconCultureTravel,
      AppAssets.iconEducationBooks,
      AppAssets.iconEtc,
    ]) {
      await tester.pumpWidget(
        MaterialApp(home: Center(child: SvgPicture.asset(path, width: 24))),
      );
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: path);
    }
  });

  testWidgets('네비게이션 SVG를 오류 없이 그린다', (tester) async {
    for (final path in [
      AppAssets.navigationHome,
      AppAssets.navigationMonthlyPlan,
      AppAssets.navigationCardRecommendation,
      AppAssets.navigationReport,
      AppAssets.navigationSettings,
      AppAssets.iconNavigateNext,
    ]) {
      await tester.pumpWidget(
        MaterialApp(home: Center(child: SvgPicture.asset(path, width: 24))),
      );
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: path);
    }
  });
}
