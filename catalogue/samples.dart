/// Données d'exemple du catalogue. Elles ne doivent jamais entrer dans `lib/`.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:katchi/app/router.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/models/file_item.dart';
import 'package:katchi/core/models/share_group.dart';
import 'package:katchi/core/models/transfer.dart';
import 'package:katchi/core/preferences.dart';
import 'package:katchi/core/services.dart';
import 'package:katchi/network/pairing/pairing_models.dart';
import 'package:katchi/features/pairing/pairing_state.dart';
import 'package:katchi/features/devices/local_device.dart';
import 'package:katchi/features/devices/devices_state.dart';
import 'package:katchi/features/devices/trusted_state.dart';
import 'package:katchi/features/groups/group_share_state.dart';
import 'package:katchi/features/groups/groups_state.dart';
import 'package:katchi/features/history/history_state.dart';
import 'package:katchi/features/receive/hotspot_state.dart';
import 'package:katchi/features/receive/receive_state.dart';
import 'package:katchi/features/settings/bluetooth_state.dart';
import 'package:katchi/network/discovery/bluetooth_discovery.dart';
import 'package:katchi/features/devices/nearby_wifi.dart';
import 'package:katchi/network/katchi_wifi.dart';
import 'package:katchi/network/local_wifi.dart';
import 'package:katchi/features/send/media_state.dart';
import 'package:katchi/features/send/send_state.dart';
import 'package:katchi/features/transfers/transfers_page.dart';
import 'package:katchi/features/transfers/transfers_state.dart';
import 'package:katchi/features/transfers/received_apps_state.dart';
import 'package:katchi/storage/app_library.dart';
import 'package:katchi/storage/media_library.dart';

class Scenario {
  const Scenario(
    this.id,
    this.title,
    this.path,
    this.overrides, {
    this.dark = false,
    this.empty = false,
    this.name = 'Téléphone d’Awa',
    this.media,
    this.apps,
  });

  final bool dark;

  /// Nom de cet appareil.
  final String name;

  /// Vrai au tout premier lancement : ni partage ni personne retenue.
  final bool empty;

  /// Médias du téléphone, si KATCHI peut les montrer.
  final MediaLibrary? media;

  /// Applications du téléphone, sur Android.
  final AppLibrary? apps;

  /// Le même état, en écran sombre.
  Scenario get inDark => Scenario(
    '$id-sombre',
    '$title, sombre',
    path,
    overrides,
    dark: true,
    name: name,
    apps: apps,
    media: media,
  );

  final String id;
  final String title;
  final String path;
  final List<Override> overrides;

  List<Override> get allOverrides => _with(_send, _transfer);

  /// Pour les tests : mêmes données, actions observables.
  List<Override> withSend(SendActions send) => _with(send, _transfer);
  List<Override> withTransfer(TransferActions transfer) =>
      _with(_send, transfer);

  List<Override> _with(SendActions send, TransferActions transfer) => [
    initialLocationProvider.overrideWithValue(path),
    clockProvider.overrideWithValue(() => DateTime(2026, 12, 24, 15)),
    sendActionsProvider.overrideWithValue(send),
    deviceActionsProvider.overrideWithValue(_devices),
    receiveActionsProvider.overrideWithValue(_receive),
    canScanQrProvider.overrideWithValue(true),
    deviceNameProvider.overrideWithValue(name),
    transferActionsProvider.overrideWithValue(transfer),
    historyProvider.overrideWithValue(empty ? const [] : _history),
    clearHistoryProvider.overrideWithValue(_none),
    trustedDevicesProvider.overrideWithValue(empty ? const [] : _trusted),
    forgetDeviceProvider.overrideWithValue(_ignore),
    if (dark) preferencesProvider.overrideWith(_Dark.new),
    ...overrides,
  ];
}

void _none() {}
void _ignore(Object? _) {}

class _AsList extends PreferencesController {
  @override
  Preferences build() => const Preferences(asList: true);
}

class _Looking extends SendSearch {
  _Looking(this.text);

  final String text;

  @override
  String build() => text;
}

class _Elsewhere extends Watching {
  @override
  bool build() => false;
}

class _Dark extends PreferencesController {
  @override
  Preferences build() => const Preferences(dark: DarkMode.on);
}

/// Médias d'exemple, sans vignette.
class SampleMedia implements MediaLibrary {
  const SampleMedia({this.granted = MediaAccess.all, this.count = 30});

  final MediaAccess granted;
  final int count;

  @override
  Future<MediaAccess> access(MediaKind kind) async => granted;

  @override
  Future<MediaAccess> request(MediaKind kind) async => MediaAccess.all;

  @override
  Future<List<MediaItem>> list(
    MediaKind kind, {
    required int offset,
    required int limit,
    String search = '',
  }) async =>
      _all(kind)
          .where((item) => matchesSearch(item.file, search))
          .skip(offset)
          .take(limit)
          .toList();

  Iterable<MediaItem> _all(MediaKind kind) sync* {
    for (var i = 0; i < count; i++) {
      yield switch (kind == MediaKind.all
          ? MediaKind.values[1 + i % 3]
          : kind) {
        MediaKind.all || MediaKind.image => MediaItem(
          uri: 'content://photo/$i',
          name: 'IMG_$i.jpg',
          bytes: 3200000 + i * 41000,
        ),
        MediaKind.video => MediaItem(
          uri: 'content://video/$i',
          name: 'VID_$i.mp4',
          bytes: 84000000,
          duration: Duration(seconds: 42 + i),
        ),
        MediaKind.audio => MediaItem(
          uri: 'content://audio/$i',
          name: 'Morceau $i.mp3',
          bytes: 5100000,
          duration: Duration(seconds: 190 + i),
        ),
      };
    }
  }

  @override
  Future<Uint8List?> thumbnail(String uri, int size) async => null;
}

const _send = SendActions(
  add: _ignore,
  dropPaths: _ignore,
  toggle: _ignore,
  sendTo: _ignore,
  sendToGroup: _shared,
);
Future<bool> _shared(Object? _) async => true;
const _devices = DeviceActions(search: _none, requestPermission: _none);
const _receive = ReceiveActions(
  start: _none,
  stop: _none,
  renewQr: _none,
  accept: _ignore,
  refuse: _ignore,
);
const _transfer = TransferActions(
  cancel: _none,
  pause: _none,
  resume: _none,
  retry: _none,
  openReceivedFiles: _none,
);

const _pc = Device(id: 'pc', name: 'Mon PC', platform: DevicePlatform.windows);
const _iphone = Device(
  id: 'iphone',
  name: 'iPhone de Jo',
  platform: DevicePlatform.ios,
);
const _android = Device(
  id: 'android',
  name: 'Android de Ama',
  platform: DevicePlatform.android,
);

final _files = [
  const FileItem.folder(
    id: '1',
    name: 'Cours',
    bytes: 458000000,
    childCount: 12,
  ),
  const FileItem.folder(
    id: '2',
    name: 'Projets',
    bytes: 1200000000,
    childCount: 5,
  ),
  FileItem.file(id: '3', name: 'IMG_20261220.jpg', bytes: 4800000),
  FileItem.file(id: '4', name: 'Vidéo_vacances.mp4', bytes: 987000000),
  FileItem.file(id: '5', name: 'Rapport.pdf', bytes: 5600000),
];
final _selection = SendSelection(
  items: _files,
  checkedIds: const {'2', '3', '4'},
);

GroupMember _member(String id, String name, DevicePlatform platform) =>
    GroupMember(
      device: Device(id: id, name: name, platform: platform),
      fingerprint: Uint8List(32),
    );

final _family = ShareGroup(
  id: 'famille',
  name: 'Famille',
  members: [
    _member('moi', 'Téléphone d’Awa', DevicePlatform.android),
    _member('pc', 'Mon PC', DevicePlatform.windows),
    _member('iphone', 'iPhone de Jo', DevicePlatform.ios),
    _member('ama', 'Android de Ama', DevicePlatform.android),
    _member('issouf', 'Samsung Galaxy A14 de Issouf', DevicePlatform.android),
  ],
);
final _office = ShareGroup(
  id: 'bureau',
  name: 'Bureau de la comptabilité',
  members: [
    _member('ama', 'Android de Ama', DevicePlatform.android),
    _member('moi', 'Téléphone d’Awa', DevicePlatform.android),
  ],
);
final _inGroups = [
  myIdProvider.overrideWithValue('moi'),
  groupsProvider.overrideWithValue([_family, _office]),
];

GroupShare _groupShare(List<(MemberStage, double)> stages) {
  final total = totalBytes(_selection.checked);
  return GroupShare(
    group: _family,
    items: _selection.checked,
    totalBytes: total,
    startedAt: DateTime(2026, 12, 24, 14, 58),
    members: [
      for (final (i, (stage, part)) in stages.indexed)
        MemberProgress(
          device: _family.members[i + 1].device,
          stage: stage,
          bytes: (total * part).round(),
        ),
    ],
  );
}

Scenario _sharing(
  String id,
  String title,
  List<(MemberStage, double)> stages,
) => Scenario(id, title, '/transferts', [
  ..._inGroups,
  groupShareProvider.overrideWithValue(_groupShare(stages)),
]);

class _Invited extends GroupInviteController {
  @override
  GroupInvite? build() =>
      const GroupInvite(from: _android, name: 'Famille', members: 4);
}

ActiveTransfer _active(TransferStatus status) {
  final waiting = status == TransferStatus.waitingForApproval;
  final verifying = status == TransferStatus.verifying;
  final total = totalBytes(_selection.checked);
  final done = waiting
      ? 0
      : verifying
      ? total
      : (total * 0.72).round();
  return ActiveTransfer(
    direction: TransferDirection.send,
    peer: _pc,
    status: status,
    items: _selection.checked,
    transferredBytes: done,
    totalBytes: total,
    bytesPerSecond: 32500000,
    remaining: const Duration(seconds: 19),
    currentItem: verifying ? null : _files[3],
    currentItemBytes: 373000000,
  );
}

TransferRecord _record(
  TransferOutcome outcome, {
  TransferDirection direction = TransferDirection.send,
  String peer = 'Mon PC',
  int files = 3,
  int bytes = 2191800000,
  DateTime? at,
  TransferFailure? failure,
  int apps = 0,
  int kept = 0,
  int? id,
}) => TransferRecord(
  id: id,
  keptFiles: outcome == TransferOutcome.completed ? files : kept,
  apps: apps,
  startedAt: DateTime(2026, 12, 24, 14, 3),
  items: [
    for (final item in _files)
      SharedItem(
        name: item.name,
        kind: item.kind,
        bytes: item.bytes,
        childCount: item.childCount,
        doneAt: outcome == TransferOutcome.completed
            ? DateTime(2026, 12, 24, 14, 4)
            : null,
        place:
            direction == TransferDirection.receive &&
                (kept > 0 || outcome == TransferOutcome.completed)
            ? item.name
            : null,
        keptFiles: kept > 0 && item.childCount == 12 ? kept : null,
      ),
  ],
  direction: direction,
  peerName: peer,
  outcome: outcome,
  fileCount: files,
  bytes: bytes,
  finishedAt: at ?? DateTime(2026, 12, 24, 14, 5),
  duration: const Duration(seconds: 68),
  failure: failure,
  savedIn: direction == TransferDirection.receive
      ? 'Téléchargements/KATCHI'
      : null,
);

Scenario _discovery(String id, String title, DiscoveryState state) => Scenario(
  id,
  title,
  '/appareils',
  [discoveryProvider.overrideWithValue(state)],
);

Scenario _receiving(String id, String title, ReceiveState state) => Scenario(
  id,
  title,
  '/recevoir',
  [receiveStateProvider.overrideWithValue(state)],
);

Scenario _transferring(String id, String title, TransferStatus status) =>
    Scenario(id, title, '/transferts', [
      activeTransferProvider.overrideWithValue(_active(status)),
    ]);

Scenario _result(String id, String title, TransferRecord record) => Scenario(
  id,
  title,
  '/transferts',
  [lastResultProvider.overrideWithValue(record)],
);

/// Applications d'exemple, sans icône.
class SampleApps implements AppLibrary {
  SampleApps({
    this.count = 8,
    this.states = const [AppState.fresh, AppState.update, AppState.installed],
    this.allowed = true,
    this.outcome = InstallOutcome.installed,
  });

  final int count;
  final List<AppState> states;
  final InstallOutcome outcome;
  bool allowed;
  final installs = <String>[];

  static const _names = [
    'Agenda du quartier',
    'Calculatrice',
    'Dictionnaire',
    'Jeu de dames',
    'Météo locale',
    'Notes',
    'Radio du Faso',
    'Révisions du bac',
  ];

  @override
  Future<List<InstalledApp>> installed() async => [
    for (var i = 0; i < count; i++)
      InstalledApp(
        package: 'exemple.app$i',
        label: _names[i % _names.length],
        parts: [
          (name: 'base.apk', path: '/exemple/$i/base.apk', bytes: 18000000),
          if (i.isOdd)
            (
              name: 'split_config.fr.apk',
              path: '/exemple/$i/split_config.fr.apk',
              bytes: 900000,
            ),
        ],
      ),
  ];

  @override
  Future<Uint8List?> icon(String package) async => null;

  @override
  Future<List<ReceivedApp>> received() async => [
    for (final (i, state) in states.indexed)
      ReceivedApp(
        id: '$i',
        name: _names[i],
        bytes: 18000000,
        uris: ['content://exemple/$i'],
        state: installs.contains('$i') ? AppState.installed : state,
      ),
  ];

  @override
  Future<bool> canInstall() async => allowed;

  @override
  Future<bool> askInstall() async => allowed = true;

  @override
  Future<InstallOutcome> install(ReceivedApp app) async {
    if (outcome == InstallOutcome.installed) installs.add(app.id);
    return outcome;
  }
}

Scenario _media(String id, String title, SampleMedia media, SendTab tab) =>
    Scenario(id, title, '/envoyer', [
      sendTabProvider.overrideWith(() => _Tab(tab)),
    ], media: media);

final _app = InstalledApp(
  package: 'exemple.app',
  label: 'Calculatrice',
  parts: const [(name: 'base.apk', path: '/exemple/base.apk', bytes: 18000000)],
);

class _NeedsPermission extends InstallController {
  @override
  InstallState build() => const InstallState(
    needsPermission: ReceivedApp(
      id: '0',
      name: 'Agenda du quartier',
      bytes: 18000000,
      uris: [],
      state: AppState.fresh,
    ),
  );
}

class _Tab extends SendTabController {
  _Tab(this.first);

  final SendTab first;

  @override
  SendTab build() => first;
}

final _history = [
  _record(TransferOutcome.completed, id: 4),
  _record(
    TransferOutcome.completed,
    direction: TransferDirection.receive,
    peer: 'Android de Ama',
    id: 3,
    files: 1,
    bytes: 24000000,
    at: DateTime(2026, 12, 24, 9, 12),
  ),
  _record(
    TransferOutcome.failed,
    peer: 'iPhone de Jo',
    id: 2,
    files: 8,
    bytes: 310000000,
    at: DateTime(2026, 12, 23, 18, 40),
  ),
  _record(
    TransferOutcome.cancelled,
    id: 1,
    files: 2,
    bytes: 820000000,
    at: DateTime(2026, 12, 20, 11, 3),
  ),
];

Scenario _share(String id, String title, int record) =>
    Scenario(id, title, '/transferts/partage/$record', [
      shareProvider(record)
          .overrideWithValue((_history.firstWhere((r) => r.id == record), 5)),
    ]);

final _trusted = [
  TrustedDevice(device: _pc, since: DateTime(2026, 12, 23), auto: true),
  TrustedDevice(device: _iphone, since: DateTime(2026, 12, 1)),
];

const _found = DiscoveryResults(devices: [_pc, _iphone], searching: false);

const _wifi = WifiAccess(
  ssid: 'AndroidShare_4821',
  passphrase: 'k7mq2xw9rtb4d',
);
const _hotspotOn = HotspotOn(access: _wifi, addresses: ['192.168.49.1']);

Scenario _hotspot(String id, String title, HotspotState state) =>
    Scenario(id, title, '/recevoir/aide', [
      hotspotActionsProvider.overrideWithValue(
        const HotspotActions(start: _none, stop: _none, widen: _none),
      ),
      hotspotStateProvider.overrideWithValue(state),
    ]);

Scenario _creating(
  String id,
  String title,
  ReceiveState receive,
  HotspotState hotspot,
) => Scenario(id, title, '/recevoir', [
  receiveStateProvider.overrideWithValue(receive),
  hotspotStateProvider.overrideWithValue(hotspot),
  hotspotActionsProvider.overrideWithValue(
    const HotspotActions(start: _none, stop: _none, widen: _none),
  ),
]);

const _searching = DiscoveryResults(devices: [], searching: true);
const _offline = DiscoveryNoNetwork();

Scenario _home(String id, String title, DiscoveryState state) =>
    Scenario(id, title, '/', [discoveryProvider.overrideWithValue(state)]);

/// Deux téléphones du même modèle, et un nom sans personne.
const _longNames = DiscoveryResults(
  devices: [
    Device(
      id: 'l1',
      name: 'Samsung Galaxy A14 de Aminata',
      platform: DevicePlatform.android,
    ),
    Device(
      id: 'l2',
      name: 'Samsung Galaxy A14 de Issouf',
      platform: DevicePlatform.android,
    ),
    Device(
      id: 'l3',
      name: 'Ordinateur HP de la comptabilité',
      platform: DevicePlatform.windows,
    ),
  ],
  searching: false,
);

final _katchiWifi = KatchiWifi.parse('DIRECT-KA-KATCHI-4821-Awa')!;

/// Ordinateur près d'un téléphone qui a créé son Wi-Fi.
Scenario _nearbyWifi(
  String id,
  String title,
  NearbyWifiState state, {
  String path = '/',
  List<Override> also = const [],
}) => Scenario(id, title, path, [
  nearbyWifiProvider.overrideWithValue(state),
  nearbyWifiActionsProvider.overrideWithValue(
    const NearbyWifiActions(look: _none, allow: _none, join: _ignore),
  ),
  if (also.isEmpty) discoveryProvider.overrideWithValue(_offline),
  ...also,
]);

ReceiveReady _ready([
  Announcement announcement = Announcement.active,
  WifiAccess? wifi,
]) => ReceiveReady(
  wifi: wifi,
  deviceName: 'Téléphone d’Awa',
  qrData: QrPayload(
    addresses: const ['192.168.1.20'],
    port: 51820,
    fingerprint: List.filled(32, 7),
    secret: List.filled(16, 9),
    wifi: wifi,
  ).encode(),
  qrExpiresAt: DateTime(2026, 12, 24, 15, 1, 45),
  addresses: const ['192.168.1.20'],
  port: 51820,
  announcement: announcement,
);

Scenario _pairing(String id, String title, PairingState state) =>
    Scenario(id, title, '/appareils', [
      discoveryProvider.overrideWithValue(_found),
      pairingStateProvider.overrideWithValue(state),
    ]);

final scenarios = [
  ..._light,
  for (final scenario in _light)
    if (const {
      'accueil',
      'accueil-groupes',
      'groupes',
      'groupe',
      'groupe-partage',
      'groupe-termine',
      'destinataire-groupes',
      'accueil-recherche',
      'envoi',
      'envoi-pour',
      'reception-creer',
      'photos',
      'sacoche',
      'partage-envoye',
      'applications',
      'applications-recues',
      'demande',
      'demande-retenu',
      'reglages-bluetooth',
      'assoc-code',
      'assoc-saisie',
      'transfert',
      'pause',
      'historique',
      'historique-en-cours',
      'retenus',
      'confidentialite',
      'appareils',
      'point-actif',
      'reglages-bluetooth-refuse',
      // Fonds de couleur : ils gardent leurs propres teintes.
      'destinataire',
      'reception-prete',
      'reception-point',
      'reception-creation',
      'reception-wifi',
      'wifi-trouve',
      'wifi-trouve-envoi',
      'wifi-trouve-reception',
      'attente',
      'termine',
    }.contains(scenario.id))
      scenario.inDark,
];

final _light = [
  Scenario('accueil-groupes', 'Accueil, avec des groupes', '/', [
    ..._inGroups,
    discoveryProvider.overrideWithValue(_found),
  ]),
  Scenario('groupes', 'Mes groupes', '/groupes', _inGroups),
  Scenario('groupes-aucun', 'Mes groupes, au départ', '/groupes', const []),
  Scenario('groupe', 'Groupe créé ici', '/groupes/groupe/famille', [
    ..._inGroups,
    receiveStateProvider.overrideWithValue(_ready()),
    discoveryProvider.overrideWithValue(_longNames),
  ]),
  Scenario(
    'groupe-wifi',
    'Groupe créé ici, sur le Wi-Fi du téléphone',
    '/groupes/groupe/famille',
    [
      ..._inGroups,
      receiveStateProvider.overrideWithValue(
        _ready(Announcement.active, _katchiWifi.access),
      ),
      discoveryProvider.overrideWithValue(_searching),
    ],
  ),
  Scenario(
    'groupe-sans-reseau',
    'Groupe créé ici, aucun réseau',
    '/groupes/groupe/famille',
    [
      ..._inGroups,
      receiveStateProvider.overrideWithValue(const ReceiveNoNetwork()),
      discoveryProvider.overrideWithValue(_offline),
    ],
  ),
  Scenario(
    'groupe-rejoint',
    'Groupe créé par un autre',
    '/groupes/groupe/bureau',
    _inGroups,
  ),
  Scenario('groupe-disparu', 'Groupe supprimé', '/groupes/groupe/x', _inGroups),
  Scenario('groupe-invitation', 'Invitation dans un groupe', '/recevoir', [
    receiveStateProvider.overrideWithValue(_ready()),
    groupInviteProvider.overrideWith(_Invited.new),
  ]),
  _pairing(
    'assoc-groupe',
    'Groupe rejoint',
    PairingSucceeded(_android, trusted: true, group: _family),
  ),
  Scenario(
    'destinataire-groupes',
    'Choix du destinataire, avec des groupes',
    '/envoyer/sacoche/destinataire',
    [
      ..._inGroups,
      sendSelectionProvider.overrideWithValue(_selection),
      discoveryProvider.overrideWithValue(_found),
    ],
  ),
  Scenario('sacoche-groupe', 'Sacoche, pour un groupe', '/envoyer/sacoche', [
    ..._inGroups,
    sendSelectionProvider.overrideWithValue(_selection),
    sendGroupTargetProvider.overrideWithValue(_family),
  ]),
  Scenario('demande-groupe', 'Demande, partage de groupe', '/recevoir', [
    receiveStateProvider.overrideWithValue(_ready()),
    incomingRequestsProvider.overrideWithValue([
      IncomingRequest(
        id: 'r4',
        sender: _android,
        items: _files,
        group: 'Famille',
      ),
    ]),
  ]),
  _sharing('groupe-demande', 'Partage de groupe, demandes envoyées', const [
    (MemberStage.asked, 0),
    (MemberStage.asked, 0),
    (MemberStage.absent, 0),
    (MemberStage.asked, 0),
  ]),
  _sharing('groupe-partage', 'Partage de groupe en cours', const [
    (MemberStage.done, 1),
    (MemberStage.receiving, 0.46),
    (MemberStage.interrupted, 0.2),
    (MemberStage.absent, 0),
  ]),
  _sharing('groupe-absent', 'Partage de groupe, un absent', const [
    (MemberStage.done, 1),
    (MemberStage.done, 1),
    (MemberStage.done, 1),
    (MemberStage.absent, 0),
  ]),
  _sharing('groupe-partiel', 'Partage de groupe, refus et échec', const [
    (MemberStage.done, 1),
    (MemberStage.refused, 0),
    (MemberStage.silent, 0),
    (MemberStage.failed, 0.3),
  ]),
  _sharing('groupe-termine', 'Partage de groupe terminé', const [
    (MemberStage.done, 1),
    (MemberStage.done, 1),
    (MemberStage.done, 1),
    (MemberStage.done, 1),
  ]),
  Scenario('accueil', 'Accueil, appareils trouvés', '/', [
    discoveryProvider.overrideWithValue(_found),
  ]),
  _home('accueil-recherche', 'Accueil, recherche en cours', _searching),
  _home(
    'accueil-personne',
    'Accueil, personne autour',
    const DiscoveryResults(devices: [], searching: false),
  ),
  _home('accueil-depart', 'Accueil, avant la recherche', const DiscoveryIdle()),
  _home(
    'accueil-accord',
    'Accueil, autorisation nécessaire',
    const DiscoveryPermissionNeeded(),
  ),
  _home('accueil-sans-reseau', 'Accueil, aucun réseau', _offline),
  Scenario('envoi-pour', 'Envoyer, destinataire déjà choisi', '/envoyer', [
    sendSelectionProvider.overrideWithValue(_selection),
    discoveryProvider.overrideWithValue(_found),
    sendTargetProvider.overrideWithValue(_found.devices.first),
  ]),
  Scenario(
    'sacoche-pour',
    'Sacoche, destinataire déjà choisi',
    '/envoyer/sacoche',
    [
      sendSelectionProvider.overrideWithValue(_selection),
      discoveryProvider.overrideWithValue(_found),
      sendTargetProvider.overrideWithValue(_found.devices.first),
    ],
  ),
  Scenario(
    'destinataire-sans-reseau',
    'Choix du destinataire, aucun réseau',
    '/envoyer/sacoche/destinataire',
    [
      sendSelectionProvider.overrideWithValue(_selection),
      discoveryProvider.overrideWithValue(_offline),
    ],
  ),
  Scenario('envoi', 'Envoyer, fichiers choisis', '/envoyer', [
    sendSelectionProvider.overrideWithValue(_selection),
  ]),
  Scenario('envoi-liste', 'Envoyer, vue en liste', '/envoyer', [
    sendSelectionProvider.overrideWithValue(_selection),
    preferencesProvider.overrideWith(_AsList.new),
  ]),
  Scenario('envoi-recherche', 'Envoyer, recherche', '/envoyer', [
    sendSelectionProvider.overrideWithValue(_selection),
    sendSearchProvider.overrideWith(() => _Looking('rapport')),
  ]),
  Scenario(
    'envoi-introuvable',
    'Envoyer, recherche sans résultat',
    '/envoyer',
    [
      sendSelectionProvider.overrideWithValue(_selection),
      sendSearchProvider.overrideWith(() => _Looking('facture de décembre')),
    ],
  ),
  Scenario('envoi-vide', 'Envoyer, rien de choisi', '/envoyer', const []),
  Scenario('envoi-lecture', 'Envoyer, lecture en cours', '/envoyer', [
    sendSelectionProvider.overrideWithValue(const SendSelection(adding: true)),
  ]),
  Scenario('envoi-probleme', 'Envoyer, ajout impossible', '/envoyer', [
    sendSelectionProvider.overrideWithValue(
      SendSelection(
        items: _files.sublist(2),
        checkedIds: const {'4'},
        problem: 'Je n’arrive pas à lire cet élément. Essayez encore.',
      ),
    ),
  ]),
  Scenario(
    'destinataire',
    'Choix du destinataire',
    '/envoyer/sacoche/destinataire',
    [
      sendSelectionProvider.overrideWithValue(_selection),
      discoveryProvider.overrideWithValue(_found),
    ],
  ),
  _discovery('recherche-prete', 'Appareils, au départ', const DiscoveryIdle()),
  Scenario('appareils', 'Appareils, dont un associé', '/appareils', [
    discoveryProvider.overrideWithValue(_found),
    pairedIdsProvider.overrideWithValue(const {'pc'}),
  ]),
  _pairing(
    'assoc-connexion',
    'Association, connexion',
    const PairingConnecting(),
  ),
  _pairing(
    'assoc-code',
    'Association, code à dicter',
    const PairingCode(code: '482913', peer: _pc),
  ),
  _pairing(
    'assoc-code-nouveau',
    'Association, nouveau code à dicter',
    const PairingCode(code: '071536', peer: _pc, retry: true),
  ),
  _pairing(
    'assoc-saisie',
    'Association, code à taper',
    const PairingCode(peer: _android),
  ),
  _pairing(
    'assoc-saisie-fausse',
    'Association, code mal tapé',
    const PairingCode(peer: _android, retry: true),
  ),
  _pairing(
    'assoc-verification',
    'Association, vérification du code',
    const PairingCode(peer: _android, checking: true),
  ),
  _pairing(
    'assoc-reussie',
    'Association réussie, faire confiance ?',
    const PairingSucceeded(_pc),
  ),
  _pairing(
    'assoc-confiance',
    'Association, appareil déjà de confiance',
    const PairingSucceeded(_pc, trusted: true),
  ),
  _pairing(
    'assoc-wifi',
    'Association, Wi-Fi à rejoindre',
    const PairingNeedsWifi(access: _wifi, qrData: ''),
  ),
  _pairing(
    'assoc-echec',
    'Association impossible',
    const PairingFailed(PairingFailure.refused),
  ),
  _discovery(
    'recherche',
    'Appareils, recherche en cours',
    const DiscoveryResults(devices: [], searching: true),
  ),
  _discovery(
    'aucun-appareil',
    'Appareils, aucun résultat',
    const DiscoveryResults(devices: [], searching: false),
  ),
  _discovery(
    'proches-autre-reseau',
    'Appareils, proches sur un autre réseau',
    const DiscoveryResults(
      devices: [_pc],
      searching: false,
      nearby: [
        NearbyPeer(name: 'Galaxy A54 de Ama', platform: DevicePlatform.android),
      ],
    ),
  ),
  _discovery(
    'autorisation',
    'Appareils, autorisation nécessaire',
    const DiscoveryPermissionNeeded(),
  ),
  _discovery(
    'sans-reseau',
    'Appareils, aucun réseau',
    const DiscoveryNoNetwork(),
  ),
  _discovery(
    'recherche-echec',
    'Appareils, échec de la recherche',
    const DiscoveryFailed(),
  ),
  _receiving(
    'reception-inactive',
    'Recevoir, inactif',
    const ReceiveInactive(),
  ),
  _receiving('reception-prete', 'Recevoir, prêt', _ready()),
  _nearbyWifi(
    'wifi-trouve',
    'Accueil, Wi-Fi d’un téléphone',
    NearbyWifiState(sight: WifiSight.ready, networks: [_katchiWifi]),
  ),
  _nearbyWifi(
    'wifi-trouve-envoi',
    'Envoyer, Wi-Fi d’un téléphone',
    NearbyWifiState(sight: WifiSight.ready, networks: [_katchiWifi]),
    path: '/envoyer/sacoche/destinataire',
    also: [
      sendSelectionProvider.overrideWithValue(_selection),
      discoveryProvider.overrideWithValue(_searching),
    ],
  ),
  _nearbyWifi(
    'wifi-trouve-reception',
    'Recevoir, Wi-Fi d’un téléphone',
    NearbyWifiState(sight: WifiSight.ready, networks: [_katchiWifi]),
    path: '/recevoir',
    also: [receiveStateProvider.overrideWithValue(const ReceiveNoNetwork())],
  ),
  _nearbyWifi(
    'wifi-connexion',
    'Accueil, connexion au Wi-Fi',
    NearbyWifiState(sight: WifiSight.ready, joining: _katchiWifi),
  ),
  _nearbyWifi(
    'wifi-accord',
    'Accueil, accord pour voir les Wi-Fi',
    const NearbyWifiState(sight: WifiSight.ask),
  ),
  _nearbyWifi(
    'wifi-refuse',
    'Recevoir, Wi-Fi cachés par le système',
    const NearbyWifiState(sight: WifiSight.denied),
    path: '/recevoir',
    also: [receiveStateProvider.overrideWithValue(const ReceiveNoNetwork())],
  ),
  _nearbyWifi(
    'wifi-echec',
    'Envoyer, connexion au Wi-Fi manquée',
    NearbyWifiState(
      sight: WifiSight.ready,
      failed: (_katchiWifi, WifiFailure.refused),
    ),
    path: '/envoyer/sacoche/destinataire',
    also: [
      sendSelectionProvider.overrideWithValue(_selection),
      discoveryProvider.overrideWithValue(_offline),
    ],
  ),
  for (final (id, title, hotspot) in [
    ('envoi-wifi-creer', 'Envoyer, sans réseau', const HotspotOff()),
    (
      'envoi-wifi-cree',
      'Envoyer, Wi-Fi créé d’ici',
      HotspotOn(access: _katchiWifi.access, addresses: const ['192.168.49.1']),
    ),
  ])
    Scenario(id, title, '/envoyer/sacoche/destinataire', [
      sendSelectionProvider.overrideWithValue(_selection),
      discoveryProvider.overrideWithValue(
        hotspot is HotspotOff ? _offline : _searching,
      ),
      hotspotStateProvider.overrideWithValue(hotspot),
      hotspotActionsProvider.overrideWithValue(
        const HotspotActions(start: _none, stop: _none, widen: _none),
      ),
    ]),
  Scenario('reception-wifi', 'Recevoir, Wi-Fi KATCHI créé', '/recevoir', [
    receiveStateProvider.overrideWithValue(
      _ready(Announcement.active, _katchiWifi.access),
    ),
    hotspotStateProvider.overrideWithValue(
      HotspotOn(access: _katchiWifi.access, addresses: const ['192.168.49.1']),
    ),
    hotspotActionsProvider.overrideWithValue(
      const HotspotActions(start: _none, stop: _none, widen: _none),
    ),
  ]),
  Scenario(
    'reception-prete-android',
    'Recevoir, prêt sur Android',
    '/recevoir',
    [
      receiveStateProvider.overrideWithValue(_ready()),
      hotspotActionsProvider.overrideWithValue(
        const HotspotActions(start: _none, stop: _none, widen: _none),
      ),
    ],
  ),
  Scenario('accueil-noms-longs', 'Accueil, noms longs', '/', [
    discoveryProvider.overrideWithValue(_longNames),
  ], name: 'Samsung Galaxy A14 de Toussaint'),
  Scenario(
    'destinataire-noms-longs',
    'Choix du destinataire, noms longs',
    '/envoyer/sacoche/destinataire',
    [
      sendSelectionProvider.overrideWithValue(_selection),
      discoveryProvider.overrideWithValue(_longNames),
    ],
  ),
  _receiving(
    'reception-qr-seul',
    'Recevoir, joignable par QR Code seulement',
    _ready(Announcement.pending),
  ),
  _receiving(
    'reception-demarrage',
    'Recevoir, démarrage',
    const ReceiveStarting(),
  ),
  _receiving(
    'reception-echec',
    'Recevoir, démarrage impossible',
    const ReceiveFailed(),
  ),
  _receiving(
    'reception-sans-reseau',
    'Recevoir, aucun réseau',
    const ReceiveNoNetwork(),
  ),
  _creating(
    'reception-creation',
    'Recevoir, création du Wi-Fi',
    const ReceiveStarting(),
    const HotspotStarting(),
  ),
  _creating(
    'reception-creer',
    'Recevoir, Wi-Fi à créer',
    const ReceiveNoNetwork(),
    const HotspotOff(),
  ),
  _creating(
    'reception-creation-refusee',
    'Recevoir, création du Wi-Fi refusée',
    const ReceiveNoNetwork(),
    const HotspotFailed(WifiFailure.permission),
  ),
  _hotspot('sans-wifi', 'Sans Wi-Fi commun', const HotspotOff()),
  _hotspot(
    'point-creation',
    'Point d’accès, création',
    const HotspotStarting(),
  ),
  _hotspot('point-actif', 'Point d’accès actif', _hotspotOn),
  _hotspot(
    'point-echec',
    'Point d’accès, autorisation refusée',
    const HotspotFailed(WifiFailure.permission),
  ),
  Scenario('sans-wifi-guide', 'Sans Wi-Fi commun, guide', '/recevoir/aide', [
    hotspotActionsProvider.overrideWithValue(null),
  ]),
  Scenario('reception-point', 'Recevoir, point d’accès actif', '/recevoir', [
    receiveStateProvider.overrideWithValue(_ready(Announcement.active, _wifi)),
    hotspotStateProvider.overrideWithValue(_hotspotOn),
  ]),
  Scenario('demande-suite', 'Demande, suite d’un envoi', '/recevoir', [
    receiveStateProvider.overrideWithValue(_ready()),
    incomingRequestsProvider.overrideWithValue([
      IncomingRequest(
        id: 'r2',
        sender: _android,
        items: _files,
        alreadyHere: 1450000000,
      ),
    ]),
  ]),
  _result(
    'echec-partiel',
    'Échec, une partie arrivée',
    _record(
      TransferOutcome.failed,
      failure: TransferFailure.connectionLost,
      files: 12,
      kept: 7,
    ),
  ),
  _result(
    'arret-partiel',
    'Réception arrêtée, une partie gardée',
    _record(
      TransferOutcome.cancelled,
      direction: TransferDirection.receive,
      peer: 'Android de Ama',
      files: 12,
      kept: 7,
    ),
  ),
  Scenario(
    'partage-partiel',
    'Détail d’une réception arrêtée',
    '/transferts/partage/1',
    [
      shareProvider(1).overrideWithValue((
        _record(
          TransferOutcome.cancelled,
          direction: TransferDirection.receive,
          peer: 'Android de Ama',
          files: 12,
          kept: 7,
        ),
        _files.length,
      )),
    ],
  ),
  Scenario('demande-retenu', 'Demande d’un appareil retenu', '/recevoir', [
    receiveStateProvider.overrideWithValue(_ready()),
    incomingRequestsProvider.overrideWithValue([
      IncomingRequest(id: 'r3', sender: _iphone, items: _files),
    ]),
  ]),
  Scenario('demande', 'Demande entrante', '/recevoir', [
    receiveStateProvider.overrideWithValue(_ready()),
    incomingRequestsProvider.overrideWithValue([
      IncomingRequest(id: 'r1', sender: _android, items: _files),
    ]),
  ]),
  _transferring(
    'attente',
    'Transfert, attente d’accord',
    TransferStatus.waitingForApproval,
  ),
  _transferring('transfert', 'Transfert en cours', TransferStatus.running),
  _transferring('pause', 'Transfert en pause', TransferStatus.paused),
  _transferring(
    'interrompu',
    'Transfert interrompu',
    TransferStatus.interrupted,
  ),
  _transferring(
    'verification',
    'Transfert, vérification',
    TransferStatus.verifying,
  ),
  _result(
    'termine',
    'Transfert terminé',
    _record(
      TransferOutcome.completed,
      direction: TransferDirection.receive,
      peer: 'Android de Ama',
    ),
  ),
  _result(
    'echec',
    'Échec du transfert',
    _record(TransferOutcome.failed, failure: TransferFailure.connectionLost),
  ),
  _result('annule', 'Transfert annulé', _record(TransferOutcome.cancelled)),
  _result('refuse', 'Demande refusée', _record(TransferOutcome.refused)),
  for (final problem in [null, BluetoothStatus.denied])
    Scenario(
      problem == null ? 'reglages-bluetooth' : 'reglages-bluetooth-refuse',
      problem == null
          ? 'Réglages, Bluetooth actif'
          : 'Réglages, Bluetooth refusé',
      '/reglages',
      [
        setBluetoothProvider.overrideWithValue(_ignore),
        bluetoothStateProvider.overrideWithValue(
          BluetoothState(enabled: problem == null, problem: problem),
        ),
      ],
    ),
  Scenario('sacoche', 'Sacoche, rangée par type', '/envoyer/sacoche', [
    sendSelectionProvider.overrideWithValue(_selection),
  ]),
  Scenario('sacoche-vide', 'Sacoche vide', '/envoyer/sacoche', const []),
  _share('partage-envoye', 'Détail d’un envoi', 4),
  _share('partage-recu', 'Détail d’une réception', 3),
  _share('partage-echoue', 'Détail d’un partage non abouti', 2),
  Scenario(
    'partage-ancien',
    'Détail d’un partage d’avant la liste',
    '/transferts/partage/1',
    [
      shareProvider(1)
          .overrideWithValue((_history.last.withItems(const []), 0)),
    ],
  ),
  Scenario('historique', 'Transferts, liste', '/transferts', const []),
  Scenario(
    'historique-en-cours',
    'Transferts, liste pendant un envoi',
    '/transferts',
    [
      activeTransferProvider.overrideWithValue(_active(TransferStatus.running)),
      watchingProvider.overrideWith(_Elsewhere.new),
    ],
  ),
  Scenario('retenus', 'Appareils retenus', '/reglages/appareils', const []),
  Scenario(
    'retenus-aucun',
    'Appareils retenus, aucun',
    '/reglages/appareils',
    const [],
    empty: true,
  ),
  Scenario(
    'confidentialite',
    'Confidentialité',
    '/reglages/confidentialite',
    const [],
  ),
  Scenario('a-propos', 'À propos', '/reglages/a-propos', const []),
  Scenario('rien', 'Premier lancement', '/transferts', const [], empty: true),
  _media(
    'tout',
    'Envoyer, tout le téléphone',
    const SampleMedia(),
    SendTab.all,
  ),
  _media(
    'photos',
    'Envoyer, photos du téléphone',
    const SampleMedia(),
    SendTab.photos,
  ),
  Scenario('photos-liste', 'Envoyer, photos en liste', '/envoyer', [
    sendTabProvider.overrideWith(() => _Tab(SendTab.photos)),
    preferencesProvider.overrideWith(_AsList.new),
  ], media: const SampleMedia()),
  Scenario('photos-introuvables', 'Envoyer, photo introuvable', '/envoyer', [
    sendTabProvider.overrideWith(() => _Tab(SendTab.photos)),
    sendSearchProvider.overrideWith(() => _Looking('mariage')),
  ], media: const SampleMedia()),
  _media(
    'videos',
    'Envoyer, quelques vidéos autorisées',
    const SampleMedia(granted: MediaAccess.some, count: 3),
    SendTab.videos,
  ),
  _media(
    'musique',
    'Envoyer, musique du téléphone',
    const SampleMedia(),
    SendTab.music,
  ),
  _media(
    'photos-accord',
    'Envoyer, accord à donner',
    const SampleMedia(granted: MediaAccess.none),
    SendTab.photos,
  ),
  _media(
    'photos-aucune',
    'Envoyer, aucune photo',
    const SampleMedia(count: 0),
    SendTab.photos,
  ),
  Scenario(
    'destinataire-application',
    'Choix du destinataire, avec une application',
    '/envoyer/sacoche/destinataire',
    [
      sendSelectionProvider.overrideWithValue(
        SendSelection(items: [_app], checkedIds: {_app.id}),
      ),
      discoveryProvider.overrideWithValue(
        const DiscoveryResults(devices: [_android, _iphone], searching: false),
      ),
    ],
  ),
  Scenario('applications', 'Envoyer, applications du téléphone', '/envoyer', [
    sendTabProvider.overrideWith(() => _Tab(SendTab.apps)),
  ], apps: SampleApps()),
  Scenario('applications-aucune', 'Envoyer, aucune application', '/envoyer', [
    sendTabProvider.overrideWith(() => _Tab(SendTab.apps)),
  ], apps: SampleApps(count: 0)),
  Scenario(
    'applications-recues',
    'Applications reçues',
    '/transferts/applications',
    const [],
    apps: SampleApps(),
  ),
  Scenario(
    'applications-accord',
    'Applications reçues, accord d’Android à donner',
    '/transferts/applications',
    [installProvider.overrideWith(_NeedsPermission.new)],
    apps: SampleApps(allowed: false),
  ),
  Scenario(
    'termine-application',
    'Application reçue, à installer',
    '/transferts',
    [
      lastResultProvider.overrideWithValue(
        _record(
          TransferOutcome.completed,
          direction: TransferDirection.receive,
          peer: 'Android de Ama',
          apps: 1,
        ),
      ),
    ],
    apps: SampleApps(),
  ),
  Scenario(
    'aide-envoi',
    'Aide, depuis Envoyer',
    '/envoyer/sacoche/destinataire/aide',
    const [],
  ),
];

@visibleForTesting
Scenario scenario(String id) => scenarios.firstWhere((s) => s.id == id);
