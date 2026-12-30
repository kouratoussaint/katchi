import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/name_parts.dart';
import 'package:katchi/features/devices/local_device.dart';
import 'package:katchi/features/groups/groups_state.dart';
import 'package:katchi/features/receive/receive_state.dart';
import 'package:katchi/storage/local_store.dart';
import 'package:material_ui/material_ui.dart';

import '../network/fakes.dart';
import '../test_app.dart';

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.text('Accueil').first));

void _go(WidgetTester tester, List<AppLifecycleState> states) {
  for (final state in states) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

const _away = [
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
];
const _back = [
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
];

/// L'identité et le serveur demandent du vrai temps.
Future<void> _until(WidgetTester tester, bool Function() condition) async {
  for (var i = 0; i < 1600 && !condition(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump();
  }
  expect(condition(), isTrue);
}

/// Un contrôle de présence peut être en cours : lui laisser finir son délai.
Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 30));
}

Future<ProviderContainer> _listening(
  WidgetTester tester,
  FakeStandBy standBy, {
  LocalStore? store,
}) async {
  await pumpKatchi(
    tester,
    size: phone,
    network: FakeNetwork(),
    standBy: standBy,
    store: store,
  );
  final app = _container(tester);
  unawaited(app.read(receiveControllerProvider.notifier).start());
  await _until(tester, () => app.read(receiveStateProvider) is ReceiveReady);
  return app;
}

void main() {
  setUpAll(loadFonts);

  testWidgets('créer un groupe, puis le supprimer', (tester) async {
    await pumpKatchi(tester, size: phone);
    await _until(tester, () => _container(tester).read(myIdProvider) != null);
    await tester.ensureVisible(find.text('Partager avec un groupe'));
    await tester.tap(find.text('Partager avec un groupe'));
    await settle(tester);
    expect(find.text('Mes groupes'), findsOneWidget);
    await tester.tap(find.text('Créer un groupe'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Famille');
    await tester.pump();
    await tester.tap(find.text('Créer'));
    await settle(tester);
    await settle(tester);
    expect(find.text('Famille'), findsOneWidget);
    expect(find.text('Dans le groupe (1)'), findsOneWidget);
    // Seul dans son groupe, il n'y a personne à qui partager.
    expect(find.text('Ajoutez d’abord quelqu’un'), findsOneWidget);

    await tester.tap(find.byTooltip('Supprimer le groupe'));
    await settle(tester);
    await tester.tap(find.text('Supprimer'));
    await settle(tester);
    expect(_container(tester).read(groupsProvider), isEmpty);
    expect(find.text('Créer un groupe'), findsOneWidget);
  });

  testWidgets('hors de l’écran, KATCHI reste à l’écoute s’il recevait', (
    tester,
  ) async {
    final standBy = FakeStandBy();
    final app = await _listening(tester, standBy);
    addTearDown(() => _go(tester, _back));
    _go(tester, _away);
    await tester.pump();
    expect(standBy.calls, ['KATCHI est prêt à recevoir']);
    expect(app.read(receiveStateProvider), isA<ReceiveReady>());
    _go(tester, _back);
    await tester.pump();
    expect(standBy.calls.last, 'fin');
    expect(app.read(receiveStateProvider), isA<ReceiveReady>());

    // « Arrêter », dans la notification.
    _go(tester, _away);
    await tester.pump();
    standBy.stops.add(null);
    await _until(
      tester,
      () => app.read(receiveStateProvider) is ReceiveInactive,
    );
    await _finish(tester);
  });

  for (final (title, allowed, setting) in [
    ('réglage éteint', true, 'non'),
    ('refus d’Android', false, 'oui'),
  ]) {
    testWidgets('$title : l’écoute s’arrête hors de l’écran', (tester) async {
      final standBy = FakeStandBy(allowed: allowed);
      final store = LocalStore.temporary()
        ..saveSetting('prénom demandé', 'oui')
        ..saveSetting('écoute', setting);
      final app = await _listening(tester, standBy, store: store);
      addTearDown(() => _go(tester, _back));
      _go(tester, _away);
      await _until(
        tester,
        () => app.read(receiveStateProvider) is ReceiveInactive,
      );
      expect(standBy.calls, hasLength(allowed ? 0 : 1));
      await _finish(tester);
    });
  }

  testWidgets('première ouverture : le prénom, une seule fois', (tester) async {
    final store = LocalStore.temporary();
    await pumpKatchi(
      tester,
      size: phone,
      store: store,
      deviceName: 'Samsung Galaxy A14',
    );
    await _until(
      tester,
      () => find.textContaining('Quel est votre prénom').evaluate().isNotEmpty,
    );
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'awa');
    await tester.pump();
    await tester.tap(find.text('C’est moi'));
    await settle(tester);
    expect(
      _container(tester).read(deviceNameProvider),
      'Samsung Galaxy A14 d’Awa',
    );
    expect(store.setting('prénom demandé'), 'oui');
    expect(find.textContaining('Quel est votre prénom'), findsNothing);
  });

  test('le prénom reste entier, même avec un long modèle', () {
    expect(nameWithPerson('Toussaint', 'PC', 40), 'PC de Toussaint');
    expect(nameWithPerson(' élodie', 'Mac', 40), 'Mac d’Élodie');
    final long = nameWithPerson(
      'Toussaint',
      'Un ordinateur au nom interminable',
      40,
    );
    expect(long.length, lessThanOrEqualTo(40));
    expect(splitDeviceName(long).title, 'Toussaint');
  });
}
