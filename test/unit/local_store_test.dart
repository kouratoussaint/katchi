import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/models/transfer.dart';
import 'package:katchi/network/pairing/pairing_models.dart';
import 'package:katchi/storage/local_store.dart';

void main() {
  TransferRecord record(int i, {TransferFailure? failure}) => TransferRecord(
    direction: TransferDirection.receive,
    peerName: "Tél d'Awa $i",
    outcome: failure == null
        ? TransferOutcome.completed
        : TransferOutcome.failed,
    failure: failure,
    fileCount: i,
    bytes: 6 * 1024 * 1024 * 1024,
    finishedAt: DateTime(2026, 12, 25, 10, 30, i % 60),
    duration: const Duration(seconds: 90),
    savedIn: 'Téléchargements/KATCHI',
  );

  test('historique relu après fermeture, borné, effaçable', () async {
    final folder = await Directory.systemTemp.createTemp('katchi');
    addTearDown(() => folder.delete(recursive: true));
    final file = File('${folder.path}/sous/katchi.db');
    LocalStore.open(file)
      ..addRecord(record(1))
      ..addRecord(record(2, failure: TransferFailure.integrity))
      ..close();
    final store = LocalStore.open(file);
    addTearDown(store.close);
    final [latest, first] = store.history();
    expect(latest.failure, TransferFailure.integrity);
    expect(first.peerName, "Tél d'Awa 1");
    expect(first.bytes, 6 * 1024 * 1024 * 1024);
    expect(first.finishedAt, DateTime(2026, 12, 25, 10, 30, 1));
    expect(first.duration, const Duration(seconds: 90));
    for (var i = 0; i < 520; i++) {
      store.addRecord(record(i));
    }
    expect(store.history(), hasLength(500));
    expect(store.history().first.fileCount, 519);
    store.clearHistory();
    expect(store.history(), isEmpty);
  });

  test('confiance : mise à jour sans perdre l’adresse ni la date', () {
    final store = LocalStore.temporary();
    addTearDown(store.close);
    PairedDevice paired(String name, [(String, int)? route]) => PairedDevice(
      device: Device(id: 'aa', name: name, platform: DevicePlatform.windows),
      fingerprint: Uint8List.fromList([1, 2, 3]),
      route: route,
    );
    store
      ..trust(paired('PC', ('192.168.1.4', 50000)), DateTime(2026))
      ..trust(paired('PC du bureau'), DateTime(2027));
    final trusted = store.trusted().single;
    expect(trusted.paired.device.name, 'PC du bureau');
    expect(trusted.paired.route, ('192.168.1.4', 50000));
    expect(trusted.paired.fingerprint, [1, 2, 3]);
    expect(trusted.since, DateTime(2026));
    store.forget('aa');
    expect(store.trusted(), isEmpty);
  });
}
