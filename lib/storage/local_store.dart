import 'dart:io';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import '../core/models/device.dart';
import '../core/models/file_item.dart';
import '../core/models/transfer.dart';
import '../network/pairing/pairing_models.dart';

/// Appareil dont l'association survit à la fermeture de KATCHI.
class TrustedPeer {
  const TrustedPeer({
    required this.paired,
    required this.since,
    this.auto = false,
  });

  final PairedDevice paired;
  final DateTime since;

  /// Vrai si ses envois sont acceptés d'avance.
  final bool auto;
}

enum GroupState {
  active,

  /// Quitté ou supprimé ici ; gardé le temps de prévenir les autres.
  left,
}

typedef SavedGroup = ({String id, String roster, GroupState state});

/// Historique et appareils de confiance, dans une base SQLite locale. Les noms
/// des fichiers partagés y sont gardés pour le détail, et disparaissent avec
/// l'historique. Rien n'en sort.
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

  /// Au-delà, le détail d'un partage indique seulement combien il en reste.
  static const _keptItems = 2000;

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
    if (_db.userVersion < 3) {
      _db.execute('''
        BEGIN;
        ALTER TABLE history ADD COLUMN started_ms INTEGER;
        ALTER TABLE history ADD COLUMN items INTEGER;
        CREATE TABLE history_items (
          history_id INTEGER NOT NULL,
          position INTEGER NOT NULL,
          name TEXT NOT NULL,
          kind TEXT NOT NULL,
          bytes INTEGER NOT NULL,
          children INTEGER,
          done_ms INTEGER,
          PRIMARY KEY (history_id, position)
        ) WITHOUT ROWID;
        PRAGMA user_version = 3;
        COMMIT;
      ''');
    }
    if (_db.userVersion < 4) {
      _db.execute('''
        BEGIN;
        ALTER TABLE history ADD COLUMN kept INTEGER;
        ALTER TABLE history_items ADD COLUMN kept INTEGER;
        ALTER TABLE history_items ADD COLUMN place TEXT;
        PRAGMA user_version = 4;
        COMMIT;
      ''');
    }
    if (_db.userVersion < 5) {
      _db.execute('''
        BEGIN;
        ALTER TABLE trusted ADD COLUMN auto INTEGER NOT NULL DEFAULT 0;
        PRAGMA user_version = 5;
        COMMIT;
      ''');
    }
    if (_db.userVersion < 6) {
      _db.execute('''
        BEGIN;
        CREATE TABLE share_groups (
          position INTEGER PRIMARY KEY,
          id TEXT NOT NULL UNIQUE,
          roster TEXT NOT NULL,
          state TEXT NOT NULL
        );
        PRAGMA user_version = 6;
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
          id: row['id'] as int,
          startedAt: _date(row['started_ms']),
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
          // Avant la version 4, un partage arrêté ne gardait rien.
          keptFiles:
              row['kept'] as int? ??
              (outcome == TransferOutcome.completed ? row['files'] as int : 0),
        ),
  ];

  static DateTime? _date(Object? ms) =>
      ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null;

  void addRecord(TransferRecord record) {
    _db.execute('BEGIN');
    try {
      _db.execute(
        'INSERT INTO history (direction, peer, outcome, failure, files, bytes, '
        'finished_ms, duration_ms, saved_in, started_ms, items, kept) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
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
          record.startedAt?.millisecondsSinceEpoch,
          record.items.length,
          record.keptFiles,
        ],
      );
      final id = _db.lastInsertRowId;
      final insert = _db.prepare(
        'INSERT INTO history_items (history_id, position, name, kind, bytes, '
        'children, done_ms, kept, place) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
      );
      for (final (i, item) in record.items.take(_keptItems).indexed) {
        insert.execute([
          id,
          i,
          item.name,
          item.kind.name,
          item.bytes,
          item.childCount,
          item.doneAt?.millisecondsSinceEpoch,
          item.keptFiles,
          item.place,
        ]);
      }
      insert.close();
      _db
        ..execute('DELETE FROM history WHERE id <= ?', [id - _keptRecords])
        ..execute('DELETE FROM history_items WHERE history_id <= ?', [
          id - _keptRecords,
        ])
        ..execute('COMMIT');
    } on Object {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Éléments d'un partage, et combien il y en avait en tout.
  (List<SharedItem>, int) sharedItems(int id) {
    final items = [
      for (final row in _db.select(
        'SELECT * FROM history_items WHERE history_id = ? ORDER BY position',
        [id],
      ))
        SharedItem(
          name: row['name'] as String,
          kind: FileKind.values.asNameMap()[row['kind']] ?? FileKind.other,
          bytes: row['bytes'] as int,
          childCount: row['children'] as int?,
          doneAt: _date(row['done_ms']),
          keptFiles: row['kept'] as int?,
          place: row['place'] as String?,
        ),
    ];
    final total = _db.select('SELECT items FROM history WHERE id = ?', [
      id,
    ]).firstOrNull?['items'];
    return (items, total is int ? total : items.length);
  }

  void clearHistory() => _db
    ..execute('DELETE FROM history_items')
    ..execute('DELETE FROM history');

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
          auto: row['auto'] == 1,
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

  void setAuto(String id, bool auto) => _db.execute(
    'UPDATE trusted SET auto = ? WHERE id = ?',
    [auto ? 1 : 0, id],
  );

  void forget(String id) =>
      _db.execute('DELETE FROM trusted WHERE id = ?', [id]);

  /// Groupes, dans l'ordre où ils ont été créés ou rejoints. Leur liste signée
  /// est contrôlée à chaque lecture.
  List<SavedGroup> groups() => [
    for (final row in _db.select(
      'SELECT id, roster, state FROM share_groups ORDER BY position',
    ))
      if (GroupState.values.asNameMap()[row['state']] case final state?)
        (
          id: row['id'] as String,
          roster: row['roster'] as String,
          state: state,
        ),
  ];

  void saveGroup(SavedGroup group) => _db.execute(
    'INSERT INTO share_groups (id, roster, state) VALUES (?, ?, ?) '
    'ON CONFLICT (id) DO UPDATE SET roster = excluded.roster, '
    'state = excluded.state',
    [group.id, group.roster, group.state.name],
  );

  void removeGroup(String id) =>
      _db.execute('DELETE FROM share_groups WHERE id = ?', [id]);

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
