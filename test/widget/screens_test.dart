import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/design_system/design_system.dart';
import 'package:katchi/features/send/drop_zone.dart';
import 'package:material_ui/material_ui.dart';

import '../test_app.dart';

void main() {
  testWidgets('accueil mobile : Envoyer et Recevoir côte à côte', (
    tester,
  ) async {
    await pumpKatchi(tester, size: phone);
    final cards = find.byType(ActionCard);
    expect(cards, findsNWidgets(2));
    final send = tester.getRect(cards.at(0));
    final receive = tester.getRect(cards.at(1));
    expect(send.top, receive.top);
    expect(send.size, receive.size);
    expect(send.right, lessThan(receive.left));
  });

  testWidgets('le texte du bouton orange est bleu nuit', (tester) async {
    await pumpKatchi(tester, size: phone);
    final label = tester.widget<Text>(
      find.descendant(
        of: find.byType(ActionCard).at(1),
        matching: find.text('Recevoir'),
      ),
    );
    expect(label.style!.color, KatchiColors.night);
  });

  testWidgets('Continuer reste désactivé sans fichier réel', (tester) async {
    await pumpKatchi(tester, size: phone);
    await tester.tap(find.byType(ActionCard).at(0));
    await tester.pumpAndSettle();
    expect(find.text('Aucun fichier sélectionné'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Continuer'),
        matching: find.bySubtype<FilledButton>(),
      ),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('dossier et dépôt proposés seulement où ils existent', (
    tester,
  ) async {
    for (final (platform, size, folder, drop) in [
      (DevicePlatform.android, phone, 'Dossier', false),
      (DevicePlatform.ios, phone, null, false),
      (DevicePlatform.macos, desktop, 'Ajouter un dossier', true),
      (DevicePlatform.windows, desktop, 'Ajouter un dossier', true),
    ]) {
      await pumpKatchi(tester, size: size, platform: platform);
      await tester.tap(find.byType(ActionCard).at(0));
      await settle(tester);
      expect(
        find.textContaining(RegExp('^(Dossier|Ajouter un dossier)\$')),
        folder == null ? findsNothing : findsOneWidget,
        reason: '$platform',
      );
      expect(
        find.byType(DropZone),
        drop ? findsOneWidget : findsNothing,
        reason: '$platform',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });
}
