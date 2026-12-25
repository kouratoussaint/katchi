import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/app/destinations.dart';
import 'package:katchi/app/router.dart';
import 'package:material_ui/material_ui.dart';

import '../test_app.dart';

/// Données des maquettes, à ne jamais présenter comme réelles.
final _mockupData = RegExp(
  r'72 ?%|Mo/s|En ligne|Disponible$|iPhone de Jo|MacBook Pro|Mon PC|vacances',
);

void main() {
  setUpAll(loadFonts);

  Future<void> tapAndCheck(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(find.textContaining(_mockupData), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  }

  testWidgets('mobile : cinq onglets et tous les écrans', (tester) async {
    await pumpKatchi(tester, size: phone);
    final bar = find.byType(NavigationBar);
    Finder tab(String label) =>
        find.descendant(of: bar, matching: find.text(label));

    expect(AppDestination.bottomBar.map((d) => d.label), [
      'Accueil',
      'Envoyer',
      'Recevoir',
      'Transferts',
      'Réglages',
    ]);
    expect(find.text('Derniers partages'), findsOneWidget);

    await tapAndCheck(tester, tab('Envoyer'));
    expect(find.text('Que voulez-vous envoyer\u00A0?'), findsOneWidget);

    await tapAndCheck(tester, tab('Recevoir'));
    expect(find.textContaining('Pas de Wi-Fi ici'), findsOneWidget);
    await tapAndCheck(tester, find.text('Besoin d’aide\u00A0?'));
    expect(find.text('Votre code de secours'), findsOneWidget);
    await tapAndCheck(tester, find.byTooltip('Retour'));
    expect(find.text('Votre code de secours'), findsNothing);

    await tapAndCheck(tester, tab('Transferts'));
    expect(find.text('Rien ici pour l’instant'), findsOneWidget);

    await tapAndCheck(tester, tab('Réglages'));
    expect(find.text('Personnes retenues'), findsOneWidget);
    await tapAndCheck(tester, find.text('Appareils autour de vous'));
    expect(find.text('Autour de vous'), findsOneWidget);
    await tapAndCheck(tester, find.byTooltip('Retour'));
    expect(find.text('Sons'), findsOneWidget);

    await tapAndCheck(tester, tab('Accueil'));
    await tapAndCheck(tester, find.text('Musique'));
    expect(find.text('Choisir de la musique'), findsOneWidget);
  });

  testWidgets('ordinateur : barre latérale à six entrées', (tester) async {
    await pumpKatchi(tester, size: desktop);
    expect(find.byType(NavigationBar), findsNothing);
    for (final destination in AppDestination.values.reversed) {
      await tapAndCheck(tester, find.text(destination.label).first);
    }
    expect(find.text('Derniers partages'), findsOneWidget);
  });

  testWidgets('sans réseau, chaque écran l’explique', (tester) async {
    await pumpKatchi(
      tester,
      size: phone,
      overrides: [initialLocationProvider.overrideWithValue('/appareils')],
    );
    await tester.tap(find.text('Chercher'));
    await settle(tester);
    expect(find.textContaining('Pas de Wi-Fi ici'), findsOneWidget);
    await tester.tap(find.text('Recevoir').last);
    await settle(tester);
    expect(find.textContaining('Pas de Wi-Fi ici'), findsOneWidget);
    await tester.tap(find.text('Besoin d’aide\u00A0?'));
    await settle(tester);
    expect(find.textContaining('Il s’affichera ici'), findsOneWidget);
  });

  testWidgets('code de secours : Internet est refusé', (tester) async {
    await pumpKatchi(
      tester,
      size: phone,
      overrides: [initialLocationProvider.overrideWithValue('/appareils/aide')],
    );
    await tester.tap(find.text('Taper son code'));
    await settle(tester);
    for (final wrong in ['8.8.8.8:443', 'ABCDE FGHJK', '']) {
      await tester.enterText(find.byType(TextField), wrong);
      await tester.tap(find.text('Continuer'));
      await settle(tester);
      expect(find.textContaining('Ce code n’est pas bon'), findsOneWidget);
    }
  });

  testWidgets('le retour système ramène à l’accueil', (tester) async {
    await pumpKatchi(tester, size: phone);
    await tapAndCheck(tester, find.text('Réglages'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Derniers partages'), findsOneWidget);
  });

  for (final (name, size, scale) in formats) {
    testWidgets('aucun débordement : $name', (tester) async {
      await pumpKatchi(tester, size: size, textScale: scale);
      final wide = find.byType(NavigationBar).evaluate().isEmpty;
      final destinations = wide
          ? AppDestination.values
          : AppDestination.bottomBar;
      for (final destination in destinations) {
        final label = wide
            ? find.text(destination.label).first
            : find.descendant(
                of: find.byType(NavigationBar),
                matching: find.text(destination.label),
              );
        await tapAndCheck(tester, label);
      }
    });
  }
}
