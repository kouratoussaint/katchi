import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/models/file_item.dart';
import 'package:katchi/features/devices/devices_state.dart';
import 'package:katchi/features/send/send_state.dart';
import 'package:katchi/features/transfers/transfers_state.dart';
import 'package:material_ui/material_ui.dart';

import '../../catalogue/samples.dart';
import '../test_app.dart';

void main() {
  setUpAll(loadFonts);

  for (final scenario in scenarios) {
    group(scenario.title, () {
      for (final (name, size, scale) in formats) {
        testWidgets('sans débordement : $name', (tester) async {
          await pumpKatchi(
            tester,
            size: size,
            textScale: scale,
            overrides: scenario.allOverrides,
            media: scenario.media,
            apps: scenario.apps,
          );
          expect(tester.takeException(), isNull);
          expect(find.textContaining('pas encore disponible'), findsNothing);
        });
      }

      for (final size in [phone, desktop]) {
        testWidgets('accessible : ${size.width.round()} px', (tester) async {
          final semantics = tester.ensureSemantics();
          await pumpKatchi(
            tester,
            size: size,
            overrides: scenario.allOverrides,
            media: scenario.media,
            apps: scenario.apps,
          );
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          semantics.dispose();
        });
      }
    });
  }

  testWidgets('envoi : choisir, changer d’onglet et continuer', (tester) async {
    final calls = <String>[];
    await pumpKatchi(
      tester,
      size: phone,
      overrides: scenario('envoi').withSend(
        SendActions(
          add: (tab) => calls.add('ajouter ${tab.label}'),
          toggle: (item) => calls.add(item.name),
          sendTo: (device) => calls.add('envoyer à ${device.name}'),
        ),
      ),
    );
    // « Tout » montre tous les types ensemble.
    expect(find.bySemanticsLabel(RegExp('^Rapport.pdf')), findsOneWidget);
    await tester.tap(find.text('Choisir des fichiers'));
    await tester.tap(find.bySemanticsLabel(RegExp('^IMG_20261220')));
    expect(calls, ['ajouter Tout', 'IMG_20261220.jpg']);
    await tester.ensureVisible(find.text('Documents').first);
    await tester.tap(find.text('Documents').first);
    await settle(tester);
    expect(find.text('Rapport.pdf'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^IMG_')), findsNothing);
    await tester.tap(find.text('Envoyer 3 éléments'));
    await settle(tester);
    expect(find.text('Votre sacoche'), findsOneWidget);
    expect(find.textContaining('Photos (1)'), findsOneWidget);
    await tester.tap(find.textContaining('Continuer'));
    await settle(tester);
    expect(find.text('À qui l’envoyer\u00A0?'), findsOneWidget);
  });

  testWidgets('le destinataire se choisit d’un geste', (tester) async {
    final calls = <String>[];
    for (final (_, size, scale) in formats) {
      calls.clear();
      await pumpKatchi(
        tester,
        size: size,
        textScale: scale,
        overrides: scenario('destinataire').withSend(
          SendActions(
            add: (_) {},
            toggle: (_) {},
            sendTo: (device) => calls.add(device.name),
          ),
        ),
      );
      final peer = find.bySemanticsLabel(RegExp('^Envoyer à iPhone de Jo'));
      await tester.ensureVisible(peer);
      await tester.tap(peer);
      expect(calls, ['iPhone de Jo'], reason: '$size');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('photos du téléphone : l’accord, puis la grille', (tester) async {
    await pumpKatchi(
      tester,
      size: phone,
      overrides: scenario('photos-accord').allOverrides,
      media: scenario('photos-accord').media,
    );
    await tester.tap(find.text('Afficher vos photos'));
    await settle(tester);
    expect(find.bySemanticsLabel(RegExp('^IMG_0.jpg')), findsOneWidget);
  });

  testWidgets('arrêter un partage demande confirmation', (tester) async {
    var cancelled = 0;
    await pumpKatchi(
      tester,
      size: phone,
      overrides: scenario('transfert')
          .withTransfer(TransferActions(cancel: () => cancelled++)),
    );
    expect(find.text('Pause'), findsNothing, reason: 'pause non fournie');
    Future<void> openDialog() async {
      await tester.ensureVisible(find.text('Arrêter'));
      await tester.tap(find.text('Arrêter'));
      await settle(tester);
    }

    await openDialog();
    await tester.tap(find.text('Continuer'));
    await settle(tester);
    expect(cancelled, 0);
    await openDialog();
    await tester.tap(find.text('Arrêter').last);
    await settle(tester);
    expect(cancelled, 1);
  });

  testWidgets('sans action réelle, aucune commande n’est active', (
    tester,
  ) async {
    final file = FileItem.file(id: '1', name: 'a.pdf', bytes: 1);
    await pumpKatchi(
      tester,
      size: phone,
      overrides: [
        sendActionsProvider.overrideWithValue(null),
        sendSelectionProvider.overrideWithValue(
          SendSelection(items: [file], checkedIds: const {'1'}),
        ),
        discoveryProvider.overrideWithValue(
          const DiscoveryResults(
            devices: [
              Device(id: 'd', name: 'X', platform: DevicePlatform.windows),
            ],
            searching: false,
          ),
        ),
      ],
    );
    await tester.tap(find.text('Envoyer').first);
    await settle(tester);
    for (final button in tester.widgetList<ButtonStyleButton>(
      find.bySubtype<FilledButton>(),
    )) {
      expect(button.onPressed, isNull);
    }
  });

  testWidgets('navigation au clavier sur ordinateur', (tester) async {
    await pumpKatchi(tester, size: desktop);
    // Les actions de l'accueil d'abord (8), puis la barre latérale.
    for (var i = 0; i < 11; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(find.text('Besoin d’aide\u00A0?'), findsOneWidget);
  });
}
