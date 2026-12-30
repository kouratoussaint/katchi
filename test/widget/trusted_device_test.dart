import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/models/file_item.dart';
import 'package:katchi/core/models/transfer.dart';
import 'package:katchi/features/receive/receive_state.dart';
import 'package:katchi/network/pairing/pairing_models.dart';
import 'package:katchi/features/transfers/transfers_state.dart';
import 'package:katchi/storage/local_store.dart';
import 'package:material_ui/material_ui.dart';

import '../test_app.dart';

const _phone = Device(
  id: 'aabb',
  name: 'Téléphone de Awa',
  platform: DevicePlatform.android,
);

LocalStore _store({required bool auto}) => LocalStore.temporary()
  ..trust(
    PairedDevice(device: _phone, fingerprint: Uint8List.fromList([1, 2])),
    DateTime(2026),
  )
  ..setAuto(_phone.id, auto);

class _Asking extends TransferController {
  int accepted = 0;

  @override
  TransfersState build() => TransfersState(
    request: IncomingRequest(
      id: 'r',
      sender: _phone,
      items: [FileItem.file(id: 'a', name: 'a.pdf', bytes: 10)],
    ),
  );

  @override
  void accept() => accepted++;
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.text('Accueil').first));

void main() {
  setUpAll(loadFonts);

  testWidgets('Réglages : confirmer, puis revenir en arrière d’un geste', (
    tester,
  ) async {
    final store = _store(auto: false);
    await pumpKatchi(tester, size: phone, store: store);
    await tester.tap(find.text('Réglages').last);
    await settle(tester);
    await tester.ensureVisible(find.text('Appareils retenus'));
    await settle(tester);
    await tester.tap(find.text('Appareils retenus'));
    await settle(tester);
    await tester.tap(find.text('Téléphone de Awa'));
    await settle(tester);
    final toggle = find.ancestor(
      of: find.text('Appareil de confiance'),
      matching: find.byType(SwitchListTile),
    );
    await tester.ensureVisible(toggle);
    await settle(tester);
    expect(find.text('Me demander avant chaque envoi'), findsOneWidget);

    await tester.tap(toggle);
    await settle(tester);
    await tester.tap(find.text('Non, me demander'));
    await settle(tester);
    expect(store.trusted().single.auto, isFalse);

    await tester.tap(toggle);
    await settle(tester);
    await tester.tap(find.text('Oui, tout recevoir'));
    await settle(tester);
    expect(store.trusted().single.auto, isTrue);
    expect(find.text('Ses fichiers arrivent sans me demander'), findsOneWidget);
    // KATCHI l'attend tout de suite.
    final app = _container(tester);
    expect(app.read(receiveControllerProvider.notifier).isActive, isTrue);

    await tester.ensureVisible(toggle);
    await settle(tester);
    await tester.tap(toggle);
    await settle(tester);
    expect(store.trusted().single.auto, isFalse);
    await app.read(receiveControllerProvider.notifier).suspend();
  });

  for (final auto in [true, false]) {
    testWidgets('à l’ouverture, prêt à recevoir : $auto', (tester) async {
      final store = _store(auto: auto);
      await pumpKatchi(tester, size: phone, store: store);
      final receive = _container(tester)
          .read(receiveControllerProvider.notifier);
      expect(receive.isActive, auto);
      await receive.suspend();
    });
  }

  for (final trust in [true, false]) {
    testWidgets('demande d’un appareil retenu, case cochée : $trust', (
      tester,
    ) async {
      final store = _store(auto: false);
      final asking = _Asking();
      await pumpKatchi(
        tester,
        size: phone,
        store: store,
        overrides: [transferControllerProvider.overrideWith(() => asking)],
      );
      if (trust) {
        await tester.tap(find.byType(CheckboxListTile));
        await settle(tester);
      }
      await tester.tap(find.text('Accepter'));
      await settle(tester);
      expect(asking.accepted, 1);
      expect(store.trusted().single.auto, trust);
      await ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      ).read(receiveControllerProvider.notifier).suspend();
    });
  }

  testWidgets('un inconnu ne propose pas cette case', (tester) async {
    await pumpKatchi(
      tester,
      size: phone,
      overrides: [transferControllerProvider.overrideWith(_Asking.new)],
    );
    expect(find.text('Accepter'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
  });
}
