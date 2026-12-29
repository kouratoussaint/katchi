import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/design_system/design_system.dart';
import 'package:katchi/features/devices/device_peer.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../catalogue/samples.dart';
import '../test_app.dart';

/// Petits téléphones courants : ce qui compte se voit sans faire défiler.
void main() {
  setUpAll(loadFonts);

  /// Barre d'état, présente sur tous les vrais téléphones.
  void statusBar(WidgetTester tester) {
    tester.view.padding = const FakeViewPadding(top: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24);
  }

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

    for (final id in ['reception-prete', 'reception-point', 'reception-wifi']) {
      testWidgets('$id, $name : Arrêter est toujours sous la main', (
        tester,
      ) async {
        statusBar(tester);
        await show(tester, id, size);
        // Le catalogue ouvre l'écran du scénario depuis la barre du bas.
        await tester.tap(find.text('Recevoir').last);
        await settle(tester);
        final button = find.ancestor(
          of: find.text('Arrêter'),
          matching: find.byType(FilledButton),
        );
        expect(tester.getBottomLeft(button).dy, lessThanOrEqualTo(bar(tester)));
        // La consigne de Tchi se lit en entier, sans glisser sous les boutons.
        expect(
          tester.getBottomLeft(find.byType(SpeechBubble)).dy,
          lessThanOrEqualTo(tester.getTopLeft(button).dy),
        );
      });
    }
  }

  testWidgets('très grands caractères : consigne et « Recevoir » entiers', (
    tester,
  ) async {
    statusBar(tester);
    for (final id in ['reception-prete', 'reception-point']) {
      await pumpKatchi(
        tester,
        size: phone,
        textScale: 2,
        overrides: scenario(id).allOverrides,
      );
      expect(
        tester.getBottomLeft(find.byType(SpeechBubble)).dy,
        lessThanOrEqualTo(
          tester.getTopLeft(find.text('Besoin d’aide\u00A0?')).dy,
        ),
        reason: id,
      );
      await tester.pumpWidget(const SizedBox());
    }
    await pumpKatchi(
      tester,
      size: phone,
      textScale: 2,
      overrides: scenario('accueil').allOverrides,
    );
    final card = find.byType(ActionCard).last;
    final word = find.descendant(of: card, matching: find.text('Recevoir'));
    expect(tester.widget<Text>(word).maxLines, 1);
    expect(
      tester.getRect(word).width,
      lessThanOrEqualTo(tester.getRect(card).width),
    );
  });

  testWidgets('deux téléphones du même modèle se distinguent', (tester) async {
    for (final id in ['accueil-noms-longs', 'destinataire-noms-longs']) {
      await show(tester, id, const Size(360, 640));
      expect(find.text('Aminata'), findsOneWidget);
      expect(find.text('Issouf'), findsOneWidget);
      expect(find.text('Samsung Galaxy A14'), findsWidgets);
      final whole = find.text('Ordinateur HP de la comptabilité');
      final text = tester.renderObject<RenderParagraph>(
        find.descendant(of: whole, matching: find.byType(RichText)),
      );
      expect(text.didExceedMaxLines, isFalse, reason: id);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('les appareils ne couvrent jamais la sacoche', (tester) async {
    for (final (id, size) in const [
      ('destinataire', Size(320, 640)),
      ('destinataire', Size(360, 640)),
      ('destinataire', phone),
      ('destinataire-noms-longs', Size(320, 640)),
      ('destinataire-noms-longs', Size(360, 640)),
      ('destinataire-noms-longs', phone),
    ]) {
      await show(tester, id, size);
      await tester.tap(find.text('Envoyer').last);
      await settle(tester);
      await tester.tap(find.text('Voir ma sacoche'));
      await settle(tester);
      await tester.tap(find.textContaining('Continuer'));
      await settle(tester);
      final devices = find.byType(DevicePeer);
      expect(devices, findsWidgets);
      final sacoche = find.bySemanticsLabel(RegExp('^À envoyer : '));
      // En liste, faute de place, il n'y a pas de sacoche à couvrir.
      if (id == 'destinataire-noms-longs' && size.height < 700) {
        expect(sacoche, findsNothing);
        continue;
      }
      final bag = tester.getRect(sacoche);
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
