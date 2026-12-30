import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/device.dart';
import '../../core/models/file_item.dart';
import '../../core/models/share_group.dart';
import '../../core/services.dart';
import '../../design_system/widgets/katchi_icon.dart';
import '../../storage/app_library.dart';
import '../../storage/media_library.dart';
import '../../storage/outgoing_files.dart';
import '../../transfer/protocol/manifest.dart';
import '../devices/devices_state.dart';
import '../groups/group_share_state.dart';
import '../groups/groups_state.dart';
import '../pairing/pairing_state.dart';
import '../transfers/transfers_state.dart';

/// Éléments ajoutés et, parmi eux, ceux cochés pour l'envoi.
class SendSelection {
  const SendSelection({
    this.items = const [],
    this.checkedIds = const {},
    this.adding = false,
    this.problem,
  });

  final List<FileItem> items;
  final Set<String> checkedIds;

  /// Vrai pendant la lecture des éléments choisis, longue pour un gros dossier.
  final bool adding;

  /// Dernier ajout impossible, à expliquer à l'écran.
  final String? problem;

  /// Éléments à envoyer, rangés par type : c'est aussi leur ordre de départ.
  List<FileItem> get checked => [
    for (final group in byType(
      items.where((item) => checkedIds.contains(item.id)),
    ).values)
      ...group,
  ];
}

/// Catégories proposées à l'envoi.
enum SendTab {
  all('Tout', KatchiIcon.tout),
  photos('Photos', KatchiIcon.photo),
  videos('Vidéos', KatchiIcon.video),
  apps('Applis', KatchiIcon.application),
  music('Musique', KatchiIcon.musique),
  documents('Documents', KatchiIcon.document),
  folders('Dossiers', KatchiIcon.dossier);

  const SendTab(this.label, this.icon);

  final String label;
  final KatchiIcon icon;

  /// Média que le téléphone sait lister, s'il y en a un.
  MediaKind? get media => switch (this) {
    all => MediaKind.all,
    photos => MediaKind.image,
    videos => MediaKind.video,
    music => MediaKind.audio,
    _ => null,
  };

  bool accepts(FileKind kind) => this == all || this == of(kind);

  /// Jamais [all].
  static SendTab of(FileKind kind) => switch (kind) {
    FileKind.image => photos,
    FileKind.video => videos,
    FileKind.audio => music,
    FileKind.app => apps,
    FileKind.folder => folders,
    _ => documents,
  };
}

/// Range des éléments par type, dans l'ordre des onglets.
Map<SendTab, List<FileItem>> byType(Iterable<FileItem> items) {
  final groups = <SendTab, List<FileItem>>{};
  for (final item in items) {
    (groups[SendTab.of(item.kind)] ??= []).add(item);
  }
  return {for (final tab in SendTab.values) tab: ?groups[tab]};
}

/// Vrai si le nom contient ce qui est cherché, sans tenir compte des
/// majuscules ni des accents.
bool matchesSearch(FileItem item, String search) {
  if (search.isEmpty) return true;
  final name = item is InstalledApp ? item.label : item.name;
  return _plain(name).contains(_plain(search));
}

String _plain(String text) {
  const from = 'àâäáãéèêëíîïìóôöòõúùûüçñ';
  const to = 'aaaaaeeeeiiiiooooouuuucn';
  final lower = text.toLowerCase();
  final plain = StringBuffer();
  for (var i = 0; i < lower.length; i++) {
    final at = from.indexOf(lower[i]);
    plain.write(at < 0 ? lower[i] : to[at]);
  }
  return plain.toString();
}

class SendTabController extends Notifier<SendTab> {
  @override
  SendTab build() => SendTab.all;

  void show(SendTab tab) => state = tab;
}

final sendTabProvider = NotifierProvider<SendTabController, SendTab>(
  SendTabController.new,
);

/// Appareil touché sur l'accueil, à qui iront les fichiers choisis ensuite.
class SendTargetController extends Notifier<SendTarget?> {
  @override
  SendTarget? build() => null;

  void choose(Device device) => state = (id: device.id, isGroup: false);
  void chooseGroup(String id) => state = (id: id, isGroup: true);
  void clear() => state = null;
}

/// Appareil ou groupe choisi avant les fichiers.
typedef SendTarget = ({String id, bool isGroup});

final sendTargetControllerProvider =
    NotifierProvider<SendTargetController, SendTarget?>(
      SendTargetController.new,
    );

/// Nul s'il ne répond plus : il faudra alors choisir quelqu'un.
final sendTargetProvider = Provider<Device?>((ref) {
  final target = ref.watch(sendTargetControllerProvider);
  if (target == null || target.isGroup) return null;
  return switch (ref.watch(discoveryProvider)) {
    DiscoveryResults(:final devices) =>
      devices.where((device) => device.id == target.id).firstOrNull,
    _ => null,
  };
});

final sendGroupTargetProvider = Provider<ShareGroup?>((ref) {
  final target = ref.watch(sendTargetControllerProvider);
  if (target == null || !target.isGroup) return null;
  return ref
      .watch(groupsProvider)
      .where((group) => group.id == target.id)
      .firstOrNull;
});

/// Actions d'envoi. Une action absente n'est pas proposée à l'écran.
class SendActions {
  const SendActions({
    required this.add,
    required this.toggle,
    required this.sendTo,
    this.sendToGroup,
    this.uncheck,
    this.scan,
    this.enterCode,
    this.tabs = SendTab.values,
    this.dropPaths,
  });

  /// Ouvre le sélecteur du système pour cette catégorie.
  final ValueChanged<SendTab> add;

  /// iOS ne donne ni ses applications ni, pour l'instant, ses dossiers.
  final List<SendTab> tabs;

  /// Glisser-déposer, sur ordinateur seulement.
  final ValueChanged<List<String>>? dropPaths;

  /// Choisit ou retire un fichier, ou un média montré par KATCHI.
  final ValueChanged<FileItem> toggle;
  final ValueChanged<Device> sendTo;

  /// Envoie à tous les membres. Rend faux si un autre partage de groupe est
  /// encore ouvert.
  final Future<bool> Function(ShareGroup group)? sendToGroup;

  /// Retire plusieurs éléments d'un coup.
  final ValueChanged<Iterable<FileItem>>? uncheck;

  /// Envoie à l'appareil dont le code vient d'être scanné.
  final ValueChanged<String>? scan;

  /// Envoie à l'appareil désigné par son code de secours.
  final void Function(String address, int port)? enterCode;
}

class SelectionController extends Notifier<SendSelection> {
  final _outgoing = <String, OutgoingItem>{};

  @override
  SendSelection build() => const SendSelection();

  OutgoingFiles get _files => ref.read(outgoingFilesProvider);

  Future<void> add(SendTab tab) => _add(
    () async => switch (tab) {
      SendTab.all => await _files.pickFiles(PickKind.any),
      SendTab.photos => await _files.pickFiles(PickKind.photos),
      SendTab.videos => await _files.pickFiles(PickKind.videos),
      SendTab.music => await _files.pickFiles(PickKind.music),
      SendTab.apps => await _files.pickFiles(PickKind.apps),
      SendTab.documents => await _files.pickFiles(PickKind.documents),
      SendTab.folders => [?await _files.pickFolder()],
    },
  );

  /// Fichiers déposés, partagés par une autre application ou déjà reçus.
  Future<bool> addPaths(List<String> paths) =>
      _add(() => _files.fromPaths(paths));

  /// Vrai si tout a été ajouté. Sinon, le problème est dans l'état.
  Future<bool> _add(Future<List<OutgoingItem>> Function() pick) async {
    if (state.adding) return false;
    _publish(adding: true);
    try {
      final picked = await pick();
      final count = {
        ..._outgoing,
        for (final p in picked) p.item.id: p,
      }.values.fold(0, (sum, item) => sum + item.files.length);
      if (count > maxManifestEntries) throw const TooManyFiles();
      final checked = {...state.checkedIds};
      for (final outgoing in picked) {
        _outgoing[outgoing.item.id] = outgoing;
        checked.add(outgoing.item.id);
      }
      if (ref.mounted) {
        // Montrer ce qui vient d'être ajouté, surtout après un dépôt.
        final tab = ref.read(sendTabProvider);
        if (picked.any((outgoing) => !tab.accepts(outgoing.item.kind))) {
          ref.read(sendTabProvider.notifier).show(SendTab.all);
        }
      }
      _publish(checked: checked);
      return true;
    } on TooManyFiles {
      _publish(
        problem:
            'C’est trop pour ma sacoche : $maxManifestEntries fichiers au plus. '
            'Envoyez-les en plusieurs fois.',
      );
    } on Object {
      _publish(problem: 'Je n’arrive pas à lire cet élément. Essayez encore.');
    }
    return false;
  }

  void toggle(FileItem item) {
    final checked = {...state.checkedIds};
    if (!checked.remove(item.id)) {
      if (_outgoing.length >= maxManifestEntries) return;
      _outgoing[item.id] ??= _files.fromMedia(item);
      checked.add(item.id);
    }
    _publish(checked: checked);
  }

  void uncheck(Iterable<FileItem> items) => _publish(
    checked: state.checkedIds.difference({for (final item in items) item.id}),
  );

  void removeAll(Set<String> ids) {
    _outgoing.removeWhere((id, _) => ids.contains(id));
    _publish(checked: state.checkedIds.difference(ids));
  }

  List<OutgoingItem> get checked => [
    for (final item in state.checked) _outgoing[item.id]!,
  ];

  void _publish({Set<String>? checked, bool adding = false, String? problem}) =>
      state = SendSelection(
        items: [for (final outgoing in _outgoing.values) outgoing.item],
        checkedIds: checked ?? state.checkedIds,
        adding: adding,
        problem: problem,
      );
}

final selectionControllerProvider =
    NotifierProvider<SelectionController, SendSelection>(
      SelectionController.new,
    );

final sendSelectionProvider = Provider<SendSelection>(
  (ref) => ref.watch(selectionControllerProvider),
);

final sendActionsProvider = Provider<SendActions?>((ref) {
  final selection = ref.watch(selectionControllerProvider.notifier);
  final platform = ref.watch(devicePlatformProvider);

  Future<void> deliver(Device device, List<OutgoingItem> items) async {
    if (items.isEmpty || ref.read(transferBusyProvider)) return;
    // Un appareil jamais associé doit d'abord être vérifié.
    if (!ref.read(pairedIdsProvider).contains(device.id)) {
      final pairing = ref.read(pairingControllerProvider.notifier);
      await pairing.pairWithDevice(device);
      if (!ref.read(pairedIdsProvider).contains(device.id)) return;
      await pairing.closed;
    }
    ref.read(sendTargetControllerProvider.notifier).clear();
    await ref
        .read(transferControllerProvider.notifier)
        .send(
          device,
          items,
          retry: () => deliver(device, items),
          onCompleted: () =>
              selection.removeAll({for (final item in items) item.item.id}),
        );
  }

  Future<bool> share(ShareGroup group, List<OutgoingItem> items) async {
    final started = await ref
        .read(groupShareControllerProvider.notifier)
        .start(group, items);
    if (!started) return false;
    ref.read(sendTargetControllerProvider.notifier).clear();
    selection.removeAll({for (final item in items) item.item.id});
    return true;
  }

  /// Relie d'abord l'appareil par [pair], puis lui envoie la sélection.
  Future<void> deliverAfter(
    Future<Device?> Function(PairingController) pair,
  ) async {
    final items = selection.checked;
    final pairing = ref.read(pairingControllerProvider.notifier);
    final peer = await pair(pairing);
    if (peer == null) return;
    final joined = switch (ref.read(pairingStateProvider)) {
      PairingSucceeded(:final group) => group,
      _ => null,
    };
    await pairing.closed;
    // Le code scanné était celui d'un groupe : c'est à lui que ça part.
    if (joined != null) {
      await share(joined, items);
      return;
    }
    await deliver(peer, items);
  }

  return SendActions(
    add: selection.add,
    tabs: [
      for (final tab in SendTab.values)
        if (platform != DevicePlatform.ios ||
            (tab != SendTab.folders && tab != SendTab.apps))
          tab,
    ],
    dropPaths: platform.isMobile ? null : selection.addPaths,
    toggle: selection.toggle,
    uncheck: selection.uncheck,
    sendTo: (device) => deliver(device, selection.checked),
    sendToGroup: (group) => share(group, selection.checked),
    scan: (text) => deliverAfter((pairing) => pairing.pairWithQr(text)),
    enterCode: (address, port) =>
        deliverAfter((pairing) => pairing.pairWithAddress(address, port)),
  );
});
