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
          );
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          semantics.dispose();
        });
      }
    });
  }

  testWidgets('envoi : cocher, filtrer et continuer', (tester) async {
    final toggled = <String>[];
    await pumpKatchi(
      tester,
      size: phone,
      overrides: scenario('envoi').withSend(
        SendActions(
          addFiles: () {},
          addFolder: () {},
          toggle: (item) => toggled.add(item.name),
          remove: (_) {},
          sendTo: (_) {},
        ),
      ),
    );
    await tester.tap(find.text('Rapport.pdf'));
    expect(toggled, ['Rapport.pdf']);
    await tester.tap(find.text('Vidéos'));
    await settle(tester);
    expect(find.text('Vidéo_vacances.mp4'), findsOneWidget);
    expect(find.text('Rapport.pdf'), findsNothing);
    await tester.tap(find.text('Continuer'));
    await settle(tester);
    expect(find.text('Choisir un appareil'), findsOneWidget);
  });

  testWidgets('ordinateur : décocher et retirer un fichier', (tester) async {
    final calls = <String>[];
    await pumpKatchi(
      tester,
      size: desktop,
      overrides: scenario('envoi').withSend(
        SendActions(
          addFiles: () {},
          addFolder: () {},
          toggle: (item) => calls.add('cocher ${item.name}'),
          remove: (item) => calls.add('retirer ${item.name}'),
          sendTo: (_) {},
        ),
      ),
    );
    await tester.tap(find.byType(Checkbox).first);
    await tester.tap(find.byTooltip('Retirer Projets'));
    expect(calls, ['cocher Cours', 'retirer Projets']);
  });

  testWidgets('annuler un transfert demande confirmation', (tester) async {
    var cancelled = 0;
    await pumpKatchi(
      tester,
      size: phone,
      overrides: scenario('transfert')
          .withTransfer(TransferActions(cancel: () => cancelled++)),
    );
    expect(find.text('Pause'), findsNothing, reason: 'pause non fournie');
    Future<void> openDialog() async {
      await tester.ensureVisible(find.text('Annuler'));
      await tester.tap(find.text('Annuler'));
      await settle(tester);
    }

    await openDialog();
    await tester.tap(find.text('Poursuivre'));
    await settle(tester);
    expect(cancelled, 0);
    await openDialog();
    await tester.tap(find.text('Annuler le transfert'));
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
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).onChanged, isNull);
    for (final button in tester.widgetList<ButtonStyleButton>(
      find.bySubtype<FilledButton>(),
    )) {
      expect(button.onPressed, isNull);
    }
  });

  testWidgets('navigation au clavier sur ordinateur', (tester) async {
    await pumpKatchi(tester, size: desktop);
    // Les actions de l'accueil d'abord (4), puis la barre latérale.
    for (var i = 0; i < 7; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(find.text('Recevoir des fichiers'), findsOneWidget);
  });
}
