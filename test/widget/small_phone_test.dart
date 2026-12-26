import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/features/devices/device_peer.dart';
import 'package:material_ui/material_ui.dart';

import '../../catalogue/samples.dart';
import '../test_app.dart';

/// Petits téléphones courants : ce qui compte se voit sans faire défiler.
void main() {
  setUpAll(loadFonts);

  Scenario scenario(String id) => scenarios.firstWhere((s) => s.id == id);

  Future<void> show(WidgetTester tester, String id, Size size) =>
      pumpKatchi(tester, size: size, overrides: scenario(id).allOverrides);

  for (final size in const [Size(320, 640), Size(360, 640), Size(360, 740)]) {
    final name = '${size.width.round()} × ${size.height.round()}';
    double bar(WidgetTester tester) =>
        tester.getTopLeft(find.byType(NavigationBar)).dy;

    testWidgets('accueil, $name : les appareils proches se voient', (
      tester,
    ) async {
      await show(tester, 'accueil', size);
      final device = tester.getRect(find.byType(DevicePeer).first);
      // La pastille entière, même si le nom peut demander un petit geste.
      expect(device.top + 64, lessThan(bar(tester)));
    });

    for (final id in ['reception-prete', 'reception-point']) {
      testWidgets('$id, $name : Arrêter est toujours sous la main', (
        tester,
      ) async {
        await show(tester, id, size);
        // Le catalogue ouvre l'écran du scénario depuis la barre du bas.
        await tester.tap(find.text('Recevoir').last);
        await settle(tester);
        final button = find.ancestor(
          of: find.text('Arrêter'),
          matching: find.byType(FilledButton),
        );
        expect(tester.getBottomLeft(button).dy, lessThanOrEqualTo(bar(tester)));
      });
    }
  }

  testWidgets('les appareils ne couvrent jamais la sacoche', (tester) async {
    for (final size in const [Size(320, 640), Size(360, 640), phone]) {
      await show(tester, 'destinataire', size);
      await tester.tap(find.text('Envoyer').last);
      await settle(tester);
      await tester.tap(find.text('Voir ma sacoche'));
      await settle(tester);
      await tester.tap(find.textContaining('Continuer'));
      await settle(tester);
      final bag = tester.getRect(
        find.bySemanticsLabel(RegExp('^À envoyer : ')),
      );
      final devices = find.byType(DevicePeer);
      expect(devices, findsWidgets);
      for (var i = 0; i < devices.evaluate().length; i++) {
        expect(tester.getRect(devices.at(i)).overlaps(bag), isFalse);
      }
    }
  });

  testWidgets('l’onglet ouvert depuis l’accueil reste visible', (tester) async {
    await show(tester, 'accueil', const Size(360, 640));
    for (final (shortcut, tab) in [
      ('Envoyer : Musique', 'Musique'),
      ('Envoyer : Dossiers', 'Dossiers'),
      ('Envoyer : Photos', 'Photos'),
    ]) {
      final button = find.bySemanticsLabel(shortcut);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await settle(tester);
      final rect = tester.getRect(find.text(tab).last);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(360));
      await tester.tap(find.text('Accueil'));
      await settle(tester);
    }
  });
}
