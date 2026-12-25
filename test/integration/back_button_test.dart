import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/models/file_item.dart';
import 'package:katchi/core/models/transfer.dart';
import 'package:katchi/features/home/home_guide.dart';
import 'package:katchi/features/transfers/transfers_state.dart';
import 'package:material_ui/material_ui.dart';

import '../../catalogue/samples.dart';
import '../test_app.dart';

class _Scripted extends TransferController {
  @override
  TransfersState build() => const TransfersState();

  void show(TransfersState next) => state = next;
}

void main() {
  setUpAll(loadFonts);

  final calls = <MethodCall>[];
  int exits() => calls.where((c) => c.method == 'SystemNavigator.pop').length;

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          calls.add(call);
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  Future<void> open(WidgetTester tester, String section) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(section),
      ),
    );
    await settle(tester);
  }

  const hint = 'Appuyez encore sur Retour pour quitter';

  testWidgets('retour rouvre les sections précédentes, puis l’accueil', (
    tester,
  ) async {
    await pumpKatchi(tester, size: phone);
    await open(tester, 'Envoyer');
    await open(tester, 'Transferts');
    await open(tester, 'Réglages');
    await tester.tap(find.text('Appareils autour de vous'));
    await settle(tester);
    expect(find.text('Autour de vous'), findsOneWidget);

    await back(tester);
    expect(find.text('Sons'), findsOneWidget);
    await back(tester);
    expect(find.text('Rien ici pour l’instant'), findsOneWidget);
    await back(tester);
    expect(find.text('Que voulez-vous envoyer\u00A0?'), findsOneWidget);
    await back(tester);
    expect(find.byType(HomeGuide), findsOneWidget);
    expect(find.text(hint), findsNothing);
    expect(exits(), 0);
  });

  testWidgets('aller et venir n’allonge pas le retour', (tester) async {
    await pumpKatchi(tester, size: phone);
    for (var i = 0; i < 3; i++) {
      await open(tester, 'Envoyer');
      await open(tester, 'Réglages');
    }
    await back(tester);
    expect(find.text('Que voulez-vous envoyer\u00A0?'), findsOneWidget);
    await back(tester);
    expect(find.byType(HomeGuide), findsOneWidget);
  });

  testWidgets('une sous-page se ferme avant de changer de section', (
    tester,
  ) async {
    await pumpKatchi(
      tester,
      size: phone,
      overrides: scenario('destinataire').allOverrides,
    );
    await tester.tap(find.text('Besoin d’aide\u00A0?'));
    await settle(tester);
    expect(find.text('Son code de secours'), findsOneWidget);
    await back(tester);
    expect(find.text('À qui l’envoyer\u00A0?'), findsOneWidget);
    // La section garde sa sous-page quand on la quitte puis qu'on y revient.
    await open(tester, 'Réglages');
    await back(tester);
    expect(find.text('À qui l’envoyer\u00A0?'), findsOneWidget);
    await back(tester);
    expect(find.text('Votre sacoche'), findsOneWidget);
    await back(tester);
    expect(find.text('Que voulez-vous envoyer\u00A0?'), findsOneWidget);
    await back(tester);
    expect(find.byType(HomeGuide), findsOneWidget);
  });

  testWidgets('une question ouverte se ferme d’abord', (tester) async {
    await pumpKatchi(
      tester,
      size: phone,
      overrides: scenario('historique').allOverrides,
    );
    await tester.tap(find.byTooltip('Effacer la liste'));
    await settle(tester);
    expect(find.text('Effacer la liste\u00A0?'), findsOneWidget);
    await back(tester);
    expect(find.text('Effacer la liste\u00A0?'), findsNothing);
    expect(find.byTooltip('Effacer la liste'), findsOneWidget);
  });

  testWidgets('accueil : deux appuis rapprochés quittent, pas un seul', (
    tester,
  ) async {
    await pumpKatchi(tester, size: phone);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(hint), findsOneWidget);
    expect(exits(), 0);

    // Trop tard : c'est de nouveau un premier appui.
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.text(hint), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 400));
    expect(exits(), 0);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(exits(), 1);
  });

  testWidgets('partage : retour à l’accueil, et question avant de quitter', (
    tester,
  ) async {
    const peer = Device(id: 'x', name: 'Mac', platform: DevicePlatform.macos);
    final controller = _Scripted();
    await pumpKatchi(
      tester,
      size: phone,
      overrides: [transferControllerProvider.overrideWith(() => controller)],
    );
    await open(tester, 'Envoyer');
    controller.show(
      TransfersState(
        active: ActiveTransfer(
          direction: TransferDirection.send,
          peer: peer,
          status: TransferStatus.running,
          items: [FileItem.file(id: 'a', name: 'a.pdf', bytes: 10)],
          transferredBytes: 5,
          totalBytes: 10,
        ),
      ),
    );
    await settle(tester);
    expect(find.text('Envoi à Mac'), findsOneWidget);
    await back(tester);
    expect(find.byType(HomeGuide), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 300));
    await back(tester);
    expect(find.text('Quitter pendant le partage\u00A0?'), findsOneWidget);
    await tester.tap(find.text('Continuer'));
    await settle(tester);
    expect(exits(), 0);
  });

  testWidgets('Android confie toujours le bouton retour à KATCHI', (
    tester,
  ) async {
    await pumpKatchi(tester, size: phone);
    for (final section in ['Envoyer', 'Recevoir', 'Transferts', 'Accueil']) {
      await open(tester, section);
      final asked = calls.where(
        (c) => c.method == 'SystemNavigator.setFrameworkHandlesBack',
      );
      expect(asked, isNotEmpty);
      expect(asked.map((c) => c.arguments), everyElement(isTrue));
    }
  });
}
