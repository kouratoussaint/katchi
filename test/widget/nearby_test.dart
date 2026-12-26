import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/features/devices/devices_state.dart';
import 'package:katchi/features/send/send_state.dart';
import 'package:material_ui/material_ui.dart';

import '../../catalogue/samples.dart';
import '../network/fakes.dart';
import '../test_app.dart';

void main() {
  setUpAll(loadFonts);

  Scenario scenario(String id) => scenarios.firstWhere((s) => s.id == id);

  testWidgets('toucher un appareil de l’accueil l’envoie sans redemander', (
    tester,
  ) async {
    final sent = <Device>[];
    final home = scenario('accueil');
    final selection = scenario('envoi').overrides;
    await pumpKatchi(
      tester,
      size: phone,
      overrides: [
        ...home.withSend(
          SendActions(add: (_) {}, toggle: (_) {}, sendTo: sent.add),
        ),
        ...selection,
      ],
    );
    final device = find.bySemanticsLabel(RegExp('^Envoyer à ')).first;
    await tester.ensureVisible(device);
    await tester.tap(device);
    await settle(tester);
    // Des fichiers sont déjà choisis : la sacoche s'ouvre, à son nom.
    expect(find.text('Votre sacoche'), findsOneWidget);
    expect(find.textContaining(RegExp('^Pour ')), findsOneWidget);
    await tester.tap(find.textContaining('Envoyer, '));
    await settle(tester);
    expect(sent, hasLength(1));

    // On peut changer d'avis : KATCHI demande alors à qui.
    await tester.tap(find.byTooltip('Choisir quelqu’un d’autre'));
    await settle(tester);
    expect(find.textContaining(RegExp('^Pour ')), findsNothing);
    expect(find.textContaining('Continuer, '), findsOneWidget);
  });

  testWidgets('sans fichier choisi, Envoyer s’ouvre à son nom', (tester) async {
    await pumpKatchi(
      tester,
      size: phone,
      overrides: scenario('accueil').allOverrides,
    );
    final device = find.bySemanticsLabel(RegExp('^Envoyer à ')).first;
    await tester.ensureVisible(device);
    await tester.tap(device);
    await settle(tester);
    expect(find.text('Que voulez-vous envoyer\u00A0?'), findsOneWidget);
    expect(find.textContaining(RegExp('^Pour ')), findsOneWidget);
  });

  testWidgets('chez Apple, la recherche attend un premier appui', (
    tester,
  ) async {
    await pumpKatchi(tester, size: desktop, platform: DevicePlatform.macos);
    expect(find.textContaining('Touchez Chercher'), findsOneWidget);
    await tester.tap(find.text('Chercher'));
    await settle(tester);
    expect(find.textContaining('Pas de Wi-Fi ici'), findsOneWidget);
  });

  testWidgets('la recherche part seule, puis reprend avec le réseau', (
    tester,
  ) async {
    final network = FakeNetwork(const []);
    await pumpKatchi(tester, size: phone, network: network);
    expect(find.textContaining('Pas de Wi-Fi ici'), findsOneWidget);
    network.current = const ['192.168.1.20'];
    await tester.pump(const Duration(seconds: 6));
    await settle(tester);
    expect(find.textContaining('Je cherche'), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Navigator).first),
    );
    container.read(discoveryControllerProvider.notifier).stop();
    await settle(tester);
  });
}
