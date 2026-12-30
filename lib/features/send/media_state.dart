import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services.dart';
import '../../storage/app_library.dart';
import '../../storage/media_library.dart';

/// Médias d'une catégorie, chargés au fil du défilement.
class MediaState {
  const MediaState({
    this.access,
    this.items = const [],
    this.finished = false,
    this.failed = false,
  });

  /// Nul tant que le téléphone n'a pas répondu.
  final MediaAccess? access;
  final List<MediaItem> items;
  final bool finished;
  final bool failed;
}

/// Texte cherché dans les noms de fichiers.
class SendSearch extends Notifier<String> {
  @override
  String build() => '';

  void look(String text) => state = text.trim();
}

final sendSearchProvider = NotifierProvider<SendSearch, String>(SendSearch.new);

/// Demande de placer le curseur dans la recherche, venue du clavier. L'écran
/// Envoyer la prend, même s'il s'ouvre après elle.
class SearchRequest extends Notifier<bool> {
  @override
  bool build() => false;

  void ask() => state = true;
  void taken() => state = false;
}

final searchRequestProvider = NotifierProvider<SearchRequest, bool>(
  SearchRequest.new,
);

class MediaController extends Notifier<MediaState> {
  MediaController(this.kind);

  final MediaKind kind;

  /// Change à chaque nouvelle recherche : une réponse tardive est ignorée.
  int _round = 0;
  bool _loading = false;

  static const _page = 120;

  @override
  MediaState build() {
    unawaited(Future.microtask(refresh));
    ref.listen(sendSearchProvider, (_, _) => _restart());
    return const MediaState();
  }

  MediaLibrary get _library => ref.read(mediaLibraryProvider)!;

  /// À l'ouverture, et au retour des réglages du téléphone.
  Future<void> refresh() => _start(_library.access);

  Future<void> request() => _start(_library.request);

  Future<void> _start(Future<MediaAccess> Function(MediaKind) ask) async {
    try {
      final access = await ask(kind);
      if (!ref.mounted) return;
      _round++;
      _loading = false;
      state = MediaState(access: access, finished: access == MediaAccess.none);
      await more();
    } on Object {
      if (ref.mounted) state = const MediaState(failed: true, finished: true);
    }
  }

  void _restart() {
    final access = state.access;
    if (access == null || access == MediaAccess.none) return;
    _round++;
    _loading = false;
    state = MediaState(access: access);
    unawaited(more());
  }

  Future<void> more() async {
    if (_loading || state.finished) return;
    _loading = true;
    final round = _round;
    final MediaState(:access, :items) = state;
    MediaState next;
    try {
      final found = await _library.list(
        kind,
        offset: items.length,
        limit: _page,
        search: ref.read(sendSearchProvider),
      );
      next = MediaState(
        access: access,
        items: [...items, ...found],
        finished: found.length < _page,
      );
    } on Object {
      next = MediaState(
        access: access,
        items: items,
        finished: true,
        failed: true,
      );
    }
    if (!ref.mounted || round != _round) return;
    _loading = false;
    state = next;
  }
}

final mediaProvider =
    NotifierProvider.family<MediaController, MediaState, MediaKind>(
      MediaController.new,
    );

/// Vignettes déjà vues, gardées en petit nombre.
class ThumbnailCache {
  ThumbnailCache(this._load);

  final Future<Uint8List?> Function(String id) _load;
  final _kept = <String, Future<Uint8List?>>{};

  static const _limit = 400;

  Future<Uint8List?> of(String uri) {
    final known = _kept.remove(uri);
    if (known != null) return _kept[uri] = known;
    if (_kept.length >= _limit) _kept.remove(_kept.keys.first);
    return _kept[uri] = _load(uri)
        .then<Uint8List?>((bytes) => bytes, onError: (_) => null);
  }
}

final thumbnailCacheProvider = Provider<ThumbnailCache?>((ref) {
  final library = ref.watch(mediaLibraryProvider);
  return library == null
      ? null
      : ThumbnailCache((uri) => library.thumbnail(uri, 256));
});

final appIconCacheProvider = Provider<ThumbnailCache?>((ref) {
  final library = ref.watch(appLibraryProvider);
  return library == null ? null : ThumbnailCache(library.icon);
});

/// Relue à chaque ouverture de l'onglet : une application a pu être installée
/// ou mise à jour entre-temps, et ses fichiers avoir changé de place.
final installedAppsProvider = FutureProvider.autoDispose<List<InstalledApp>>(
  (ref) async => await ref.watch(appLibraryProvider)?.installed() ?? const [],
);
