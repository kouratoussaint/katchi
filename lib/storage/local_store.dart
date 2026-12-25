import 'dart:io';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import '../core/models/device.dart';
import '../core/models/transfer.dart';
import '../network/pairing/pairing_models.dart';

/// Appareil dont l'association survit à la fermeture de KATCHI.
class TrustedPeer {
  const TrustedPeer({required this.paired, required this.since});

  final PairedDevice paired;
  final DateTime since;
}

/// Historique et appareils de confiance, dans une base SQLite locale. Aucun
/// nom de fichier n'y est écrit, et rien n'en sort.
class LocalStore {
  LocalStore._(this._db) {
    _migrate();
  }

  factory LocalStore.open(File file) {
    file.parent.createSync(recursive: true);
    return LocalStore._(sqlite3.open(file.path));
  }

  /// Dure le temps de l'ouverture, si le disque refuse la base.
  factory LocalStore.temporary() => LocalStore._(sqlite3.openInMemory());

  static const _keptRecords = 500;

  final Database _db;

  void _migrate() {
    if (_db.userVersion < 1) {
      _db.execute('''
        BEGIN;
        CREATE TABLE history (
          id INTEGER PRIMARY KEY,
          direction TEXT NOT NULL,
          peer TEXT NOT NULL,
          outcome TEXT NOT NULL,
          failure TEXT,
          files INTEGER NOT NULL,
          bytes INTEGER NOT NULL,
          finished_ms INTEGER NOT NULL,
          duration_ms INTEGER,
          saved_in TEXT
        );
        CREATE TABLE trusted (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          platform TEXT NOT NULL,
          fingerprint BLOB NOT NULL,
          since_ms INTEGER NOT NULL,
          address TEXT,
          port INTEGER
        );
        PRAGMA user_version = 1;
        COMMIT;
      ''');
    }
    if (_db.userVersion < 2) {
      _db.execute('''
        BEGIN;
        CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
        PRAGMA user_version = 2;
        COMMIT;
      ''');
    }
  }

  /// Du plus récent au plus ancien.
  List<TransferRecord> history() => [
    for (final row in _db.select('SELECT * FROM history ORDER BY id DESC'))
      if ((
            TransferDirection.values.asNameMap()[row['direction']],
            TransferOutcome.values.asNameMap()[row['outcome']],
          )
          case (final direction?, final outcome?))
        TransferRecord(
          direction: direction,
          peerName: row['peer'] as String,
          outcome: outcome,
          failure: TransferFailure.values.asNameMap()[row['failure']],
          fileCount: row['files'] as int,
          bytes: row['bytes'] as int,
          finishedAt: DateTime.fromMillisecondsSinceEpoch(
            row['finished_ms'] as int,
          ),
          duration: switch (row['duration_ms']) {
            final int ms => Duration(milliseconds: ms),
            _ => null,
          },
          savedIn: row['saved_in'] as String?,
        ),
  ];

  void addRecord(TransferRecord record) {
    _db
      ..execute(
        'INSERT INTO history (direction, peer, outcome, failure, files, bytes, '
        'finished_ms, duration_ms, saved_in) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          record.direction.name,
          record.peerName,
          record.outcome.name,
          record.failure?.name,
          record.fileCount,
          record.bytes,
          record.finishedAt.millisecondsSinceEpoch,
          record.duration?.inMilliseconds,
          record.savedIn,
        ],
      )
      ..execute(
        'DELETE FROM history WHERE id <= (SELECT MAX(id) FROM history) - ?',
        [_keptRecords],
      );
  }

  void clearHistory() => _db.execute('DELETE FROM history');

  List<TrustedPeer> trusted() => [
    for (final row in _db.select('SELECT * FROM trusted ORDER BY name, id'))
      if (DevicePlatform.values.asNameMap()[row['platform']]
          case final platform?)
        TrustedPeer(
          paired: PairedDevice(
            device: Device(
              id: row['id'] as String,
              name: row['name'] as String,
              platform: platform,
            ),
            fingerprint: row['fingerprint'] as Uint8List,
            route: switch ((row['address'], row['port'])) {
              (final String address, final int port) => (address, port),
              _ => null,
            },
          ),
          since: DateTime.fromMillisecondsSinceEpoch(row['since_ms'] as int),
        ),
  ];

  /// Ajoute l'appareil, ou met à jour son nom et son adresse.
  void trust(PairedDevice paired, DateTime since) => _db.execute(
    'INSERT INTO trusted (id, name, platform, fingerprint, since_ms, address, '
    'port) VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT (id) DO UPDATE SET '
    'name = excluded.name, address = COALESCE(excluded.address, address), '
    'port = COALESCE(excluded.port, port)',
    [
      paired.device.id,
      paired.device.name,
      paired.device.platform.name,
      paired.fingerprint,
      since.millisecondsSinceEpoch,
      paired.route?.$1,
      paired.route?.$2,
    ],
  );

  void forget(String id) =>
      _db.execute('DELETE FROM trusted WHERE id = ?', [id]);

  String? setting(String key) =>
      _db.select('SELECT value FROM settings WHERE key = ?', [
            key,
          ]).firstOrNull?['value']
          as String?;

  void saveSetting(String key, String value) => _db.execute(
    'INSERT INTO settings (key, value) VALUES (?, ?) '
    'ON CONFLICT (key) DO UPDATE SET value = excluded.value',
    [key, value],
  );

  void close() => _db.close();
}
