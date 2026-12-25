import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/features/send/send_state.dart';
import 'package:katchi/storage/app_library.dart';

import '../../catalogue/samples.dart';
import '../test_app.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('une application se choisit et part comme les autres fichiers', (
    tester,
  ) async {
    await pumpKatchi(tester, size: phone, apps: SampleApps());
    await tester.tap(find.text('Applis'));
    await settle(tester);
    await tester.tap(find.text('Calculatrice'));
    await settle(tester);
    expect(find.text('Envoyer 1 élément'), findsOneWidget);
    await tester.tap(find.text('Calculatrice'));
    await settle(tester);
    expect(find.text('Choisissez d’abord un fichier'), findsOneWidget);
  });

  testWidgets('vers un iPhone, KATCHI prévient avant d’envoyer', (
    tester,
  ) async {
    final sent = <String>[];
    await pumpKatchi(
      tester,
      size: phone,
      overrides: scenario('destinataire-application').withSend(
        SendActions(
          add: (_) {},
          toggle: (_) {},
          sendTo: (device) => sent.add(device.name),
        ),
      ),
    );
    Future<void> choose(String name) async {
      await tester.tap(find.bySemanticsLabel(RegExp('^Envoyer à $name')));
      await settle(tester);
    }

    await choose('iPhone de Jo');
    await tester.tap(find.text('Choisir un autre'));
    await settle(tester);
    expect(sent, isEmpty);
    await choose('iPhone de Jo');
    await tester.tap(find.text('Envoyer').last);
    await settle(tester);
    expect(sent, ['iPhone de Jo']);
    await choose('Android de Ama');
    expect(sent, ['iPhone de Jo', 'Android de Ama']);
  });

  testWidgets('installer : accord d’Android, puis installation', (
    tester,
  ) async {
    final library = SampleApps(allowed: false, states: [AppState.fresh]);
    await pumpKatchi(
      tester,
      size: phone,
      overrides: scenario('termine-application').allOverrides,
      apps: library,
    );
    await tester.tap(find.text('Installer l’application'));
    await settle(tester);
    await tester.tap(find.text('Installer'));
    await settle(tester);
    expect(library.installs, isEmpty);
    await tester.tap(find.text('Donner mon accord'));
    await settle(tester);
    expect(library.installs, ['0']);
    expect(find.text('Installée'), findsOneWidget);
    expect(find.text('Tout est installé\u00A0!'), findsOneWidget);
  });

  testWidgets('installation impossible : la raison est dite', (tester) async {
    await pumpKatchi(
      tester,
      size: phone,
      overrides: scenario('applications-recues').allOverrides,
      apps: SampleApps(outcome: InstallOutcome.incompatible),
    );
    await tester.tap(find.text('Installer'));
    await settle(tester);
    expect(find.textContaining('pas faite pour ce téléphone'), findsOneWidget);
    expect(find.text('Installer'), findsOneWidget);
  });
}
