import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/features/history/history_row.dart';
import 'package:katchi/features/home/home_page.dart';
import 'package:katchi/features/send/file_thumb.dart';
import 'package:katchi/features/transfers/active_transfer_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../catalogue/samples.dart';
import '../test_app.dart';

Scenario _scenario(String id) => scenarios.singleWhere((s) => s.id == id);

Future<void> _press(
  WidgetTester tester,
  LogicalKeyboardKey modifier,
  LogicalKeyboardKey key,
) async {
  await tester.sendKeyDownEvent(modifier);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(modifier);
  await settle(tester);
}

void main() {
  setUpAll(loadFonts);

  for (final (platform, modifier, other) in [
    (
      DevicePlatform.macos,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.controlLeft,
    ),
    (
      DevicePlatform.windows,
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.metaLeft,
    ),
  ]) {
    testWidgets('raccourcis du clavier : ${platform.name}', (tester) async {
      await pumpKatchi(tester, size: desktop, platform: platform);
      await _press(tester, other, LogicalKeyboardKey.digit6);
      expect(find.byType(HomePage), findsOneWidget);

      await _press(tester, modifier, LogicalKeyboardKey.digit6);
      expect(find.text('Confidentialité'), findsOneWidget);
      await _press(tester, modifier, LogicalKeyboardKey.digit1);
      expect(find.byType(HomePage), findsOneWidget);
      await _press(tester, modifier, LogicalKeyboardKey.comma);
      expect(find.text('Confidentialité'), findsOneWidget);

      // La recherche s'ouvre, prête à écrire, même au premier passage.
      await _press(tester, modifier, LogicalKeyboardKey.keyF);
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.focusNode.hasFocus, isTrue);
    });
  }

  testWidgets('pas de raccourci sur un téléphone', (tester) async {
    await pumpKatchi(tester, size: phone);
    await _press(
      tester,
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.digit6,
    );
    expect(find.byType(HomePage), findsOneWidget);
  });

  testWidgets('la recherche ne garde que les noms qui correspondent', (
    tester,
  ) async {
    await pumpKatchi(
      tester,
      size: desktop,
      platform: DevicePlatform.windows,
      overrides: _scenario('envoi').allOverrides,
    );
    final all = find.byType(FileThumb).evaluate().length;
    await _press(
      tester,
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.keyF,
    );
    await tester.enterText(find.byType(EditableText), 'RAPPORT');
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(find.text('Rapport.pdf'), findsWidgets);
    expect(find.text('IMG_20261220.jpg'), findsNothing);
    expect(find.byType(FileThumb).evaluate().length, lessThan(all));
  });

  testWidgets('la liste des partages se filtre', (tester) async {
    await pumpKatchi(
      tester,
      size: phone,
      overrides: _scenario('historique').allOverrides,
    );
    final all = find.byType(HistoryRow).evaluate().length;
    await tester.tap(find.text('Reçus'));
    await settle(tester);
    final received = find.byType(HistoryRow).evaluate().length;
    await tester.tap(find.text('Envoyés'));
    await settle(tester);
    final sent = find.byType(HistoryRow).evaluate().length;
    expect(received + sent, all);
    expect(received, inExclusiveRange(0, all));
    await tester.ensureVisible(find.text('En cours'));
    await tester.tap(find.text('En cours'));
    await settle(tester);
    expect(find.text('Rien en cours'), findsOneWidget);
  });

  testWidgets('pendant un envoi, aller à la liste et y revenir', (
    tester,
  ) async {
    await pumpKatchi(
      tester,
      size: phone,
      overrides: _scenario('transfert').allOverrides,
    );
    expect(find.byType(ActiveTransferView), findsOneWidget);
    await tester.tap(find.byTooltip('Voir la liste des partages'));
    await settle(tester);
    expect(find.byType(ActiveTransferView), findsNothing);
    expect(find.byType(HistoryRow), findsWidgets);
    await tester.tap(find.byType(LinearProgressIndicator).first);
    await settle(tester);
    expect(find.byType(ActiveTransferView), findsOneWidget);
  });
}
