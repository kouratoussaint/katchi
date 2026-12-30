import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/sounds.dart';
import 'package:katchi/design_system/design_system.dart';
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

  testWidgets('le texte du bouton orange est blanc, et assez grand', (
    tester,
  ) async {
    await pumpKatchi(tester, size: phone);
    final label = tester.widget<Text>(
      find.descendant(
        of: find.byType(ActionCard).at(1),
        matching: find.text('Recevoir\ndes fichiers'),
      ),
    );
    expect(label.style!.color, KatchiColors.white);
    expect(label.style!.fontSize, greaterThanOrEqualTo(18));
  });

  testWidgets('l’accueil dit ce que fait KATCHI, sans autre salut', (
    tester,
  ) async {
    await pumpKatchi(tester, size: phone);
    expect(
      find.text('Envoyez et recevez vos fichiers en toute simplicité'),
      findsOneWidget,
    );
    expect(find.textContaining('Bonjour'), findsNothing);
    expect(find.textContaining('souhaitez-vous'), findsNothing);
  });

  testWidgets('rien ne part sans fichier choisi', (tester) async {
    await pumpKatchi(tester, size: phone);
    await tester.tap(find.byType(ActionCard).at(0));
    await tester.pumpAndSettle();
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
      (DevicePlatform.android, phone, true, false),
      (DevicePlatform.ios, phone, false, false),
      (DevicePlatform.macos, desktop, true, true),
      (DevicePlatform.windows, desktop, true, true),
    ]) {
      await pumpKatchi(tester, size: size, platform: platform);
      await tester.tap(find.byType(ActionCard).at(0));
      await settle(tester);
      expect(
        find.text('Dossiers'),
        folder ? findsOneWidget : findsNothing,
        reason: '$platform',
      );
      expect(
        find.text('Applis'),
        platform == DevicePlatform.ios ? findsNothing : findsOneWidget,
        reason: '$platform',
      );
      expect(
        find.textContaining('glissez-les'),
        drop ? findsOneWidget : findsNothing,
        reason: '$platform',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('sons et écran sombre se règlent', (tester) async {
    final sounds = FakeSounds();
    await pumpKatchi(tester, size: phone, sounds: sounds);
    await tester.tap(find.text('Réglages'));
    await settle(tester);
    expect(sounds.played, [KatchiSound.tap]);
    KatchiPalette palette() =>
        tester.element(find.text('Écran sombre')).palette;
    // Au départ, comme le reste de l'appareil.
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await settle(tester);
    expect(palette().page, KatchiPalette.night.page);
    await tester.tap(find.text('Non'));
    await settle(tester);
    expect(palette().page, KatchiPalette.light.page);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.tap(find.text('Oui'));
    await settle(tester);
    expect(palette().page, KatchiPalette.night.page);
    await tester.tap(find.text('Sons'));
    await settle(tester);
    sounds.played.clear();
    await tester.tap(find.text('Transferts'));
    await settle(tester);
    expect(sounds.played, isEmpty);
  });
}
