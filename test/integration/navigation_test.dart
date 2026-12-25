import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/app/destinations.dart';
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
    expect(find.byType(CircularProgressIndicator), findsNothing);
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
    expect(find.text('Trouver un appareil'), findsOneWidget);

    await tapAndCheck(tester, tab('Envoyer'));
    expect(find.text('Aucun fichier sélectionné'), findsOneWidget);

    await tapAndCheck(tester, tab('Recevoir'));
    expect(find.text('Réception inactive'), findsOneWidget);
    await tapAndCheck(tester, find.text('Demandes entrantes'));
    expect(find.textContaining('accepter chaque demande'), findsOneWidget);
    await tapAndCheck(tester, find.byTooltip('Retour'));
    expect(find.text('Réception inactive'), findsOneWidget);

    await tapAndCheck(tester, tab('Transferts'));
    expect(find.text('Aucun transfert en cours'), findsOneWidget);
    await tapAndCheck(tester, find.text('Terminés'));
    expect(find.text('Aucun transfert terminé'), findsOneWidget);
    await tapAndCheck(tester, find.text('Historique'));
    expect(find.text('Historique vide'), findsOneWidget);

    await tapAndCheck(tester, tab('Réglages'));
    await tapAndCheck(tester, find.text('Appareils de confiance'));
    expect(find.text('Aucun appareil de confiance'), findsOneWidget);

    await tapAndCheck(tester, tab('Accueil'));
    await tapAndCheck(tester, find.text('Appareils à proximité'));
    expect(find.byTooltip('Retour'), findsOneWidget);
  });

  testWidgets('ordinateur : barre latérale à six entrées', (tester) async {
    await pumpKatchi(tester, size: desktop);
    expect(find.byType(NavigationBar), findsNothing);
    for (final destination in AppDestination.values.reversed) {
      await tapAndCheck(tester, find.text(destination.label).first);
    }
    expect(find.textContaining('Bienvenue sur KATCHI'), findsOneWidget);
  });

  testWidgets('sans réseau, les actions l’expliquent', (tester) async {
    await pumpKatchi(tester, size: phone);
    await tester.ensureVisible(find.text('Rechercher'));
    await tester.tap(find.text('Rechercher'));
    await settle(tester);
    expect(find.text('Aucun réseau local'), findsOneWidget);
    await tester.tap(find.text('Recevoir').last);
    await settle(tester);
    await tester.tap(find.text('Activer la réception'));
    await settle(tester);
    expect(find.text('Aucun réseau local'), findsOneWidget);
    expect(find.textContaining('Port '), findsNothing);
  });

  testWidgets('saisie d’adresse : Internet est refusé', (tester) async {
    await pumpKatchi(tester, size: phone);
    await tester.ensureVisible(find.text('Appareils à proximité'));
    await tester.tap(find.text('Appareils à proximité'));
    await settle(tester);
    await tester.ensureVisible(find.text('Saisir une adresse'));
    await tester.tap(find.text('Saisir une adresse'));
    await settle(tester);
    await tester.enterText(find.byType(TextFormField).first, '8.8.8.8');
    await tester.enterText(find.byType(TextFormField).last, '443');
    await tester.tap(find.text('Continuer').last);
    await settle(tester);
    expect(find.text('Adresse de réseau local attendue'), findsOneWidget);
  });

  testWidgets('le retour système ramène à l’accueil', (tester) async {
    await pumpKatchi(tester, size: phone);
    await tapAndCheck(tester, find.text('Réglages'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.textContaining('Bonjour'), findsOneWidget);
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
