import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/models/file_item.dart';
import 'package:katchi/core/models/transfer.dart';
import 'package:katchi/network/pairing/pairing_models.dart';
import 'package:katchi/storage/local_store.dart';
import 'package:sqlite3/sqlite3.dart';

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

  test('détail d’un partage : gardé, borné, effacé avec la liste', () {
    final store = LocalStore.temporary();
    addTearDown(store.close);
    TransferRecord share(int count) => TransferRecord(
      direction: TransferDirection.send,
      peerName: 'Mac',
      outcome: TransferOutcome.completed,
      fileCount: count,
      bytes: count,
      startedAt: DateTime(2026, 12, 25, 10),
      finishedAt: DateTime(2026, 12, 25, 11),
      items: [
        for (var i = 0; i < count; i++)
          SharedItem(
            name: 'photo $i.jpg',
            kind: FileKind.image,
            bytes: i,
            doneAt: DateTime(2026, 12, 25, 10, i % 60),
          ),
        const SharedItem(
          name: 'Cours',
          kind: FileKind.folder,
          bytes: 9,
          childCount: 4,
        ),
      ],
    );
    store
      ..addRecord(share(2))
      ..addRecord(share(2500));
    final [large, small] = store.history();
    expect(small.startedAt, DateTime(2026, 12, 25, 10));
    expect(small.items, isEmpty, reason: 'lu seulement à l’ouverture');
    final (items, total) = store.sharedItems(small.id!);
    expect(total, 3);
    expect(items.map((i) => (i.name, i.bytes)), [
      ('photo 0.jpg', 0),
      ('photo 1.jpg', 1),
      ('Cours', 9),
    ]);
    expect(items[1].doneAt, DateTime(2026, 12, 25, 10, 1));
    expect((items[2].childCount, items[2].doneAt), (4, null));
    final (kept, all) = store.sharedItems(large.id!);
    expect((kept.length, all), (2000, 2501));
    store.clearHistory();
    expect(store.sharedItems(small.id!).$1, isEmpty);
  });

  test('une liste d’avant la 0.8 reste lisible', () async {
    final folder = await Directory.systemTemp.createTemp('katchi');
    addTearDown(() => folder.delete(recursive: true));
    final file = File('${folder.path}/katchi.db');
    sqlite3.open(file.path)
      ..execute('''
        CREATE TABLE history (id INTEGER PRIMARY KEY, direction TEXT NOT NULL,
          peer TEXT NOT NULL, outcome TEXT NOT NULL, failure TEXT,
          files INTEGER NOT NULL, bytes INTEGER NOT NULL,
          finished_ms INTEGER NOT NULL, duration_ms INTEGER, saved_in TEXT);
        CREATE TABLE trusted (id TEXT PRIMARY KEY, name TEXT NOT NULL,
          platform TEXT NOT NULL, fingerprint BLOB NOT NULL,
          since_ms INTEGER NOT NULL, address TEXT, port INTEGER);
        CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
        INSERT INTO history (direction, peer, outcome, files, bytes, finished_ms)
          VALUES ('send', 'Mac', 'completed', 3, 10, 1000);
        PRAGMA user_version = 2;
      ''')
      ..close();
    final store = LocalStore.open(file);
    addTearDown(store.close);
    final old = store.history().single;
    expect((old.peerName, old.fileCount, old.startedAt), ('Mac', 3, null));
    final (items, total) = store.sharedItems(old.id!);
    expect((items.length, total), (0, 0));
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
    // Toujours éteint au départ, et gardé quand le nom ou l'adresse change.
    expect(trusted.auto, isFalse);
    store
      ..setAuto('aa', true)
      ..trust(paired('PC'), DateTime(2028));
    expect(store.trusted().single.auto, isTrue);
    // Oublié puis retenu de nouveau : il faut refaire ce choix.
    store.forget('aa');
    expect(store.trusted(), isEmpty);
    store.trust(paired('PC'), DateTime(2028));
    expect(store.trusted().single.auto, isFalse);
  });
}
