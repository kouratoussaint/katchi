import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../core/format.dart';
import '../../core/models/file_item.dart';
import '../../core/preferences.dart';
import '../../core/services.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import '../../storage/app_library.dart';
import '../../storage/media_library.dart';
import 'file_thumb.dart';
import 'fly_to_bag.dart';
import 'media_state.dart';
import 'send_state.dart';
import 'send_to.dart';

/// Choix des fichiers. Sur Android, photos, vidéos et musiques s'affichent
/// directement ; ailleurs, le sélecteur du système les ajoute.
class SendPage extends ConsumerStatefulWidget {
  const SendPage({super.key});

  @override
  ConsumerState<SendPage> createState() => _SendPageState();
}

class _SendPageState extends ConsumerState<SendPage> {
  final _bag = GlobalKey();
  bool _hovering = false;

  /// Sur téléphone, le champ prend la place de Tchi le temps de chercher.
  bool _searching = false;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _typing;

  @override
  void initState() {
    super.initState();
    _search.text = ref.read(sendSearchProvider);
    _searching = _search.text.isNotEmpty;
    ref.listenManual(searchRequestProvider, (_, asked) {
      if (!asked) return;
      _searching = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(searchRequestProvider.notifier).taken();
        setState(() {});
        // Le champ n'existe qu'après ce passage.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _searchFocus.requestFocus();
        });
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _look(String text) {
    setState(() {});
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 250), () {
      if (mounted) ref.read(sendSearchProvider.notifier).look(text);
    });
  }

  void _endSearch() {
    _typing?.cancel();
    _search.clear();
    ref.read(sendSearchProvider.notifier).look('');
    setState(() => _searching = false);
  }

  void _toggle(BuildContext tile, FileItem item) {
    final actions = ref.read(sendActionsProvider);
    if (actions == null) return;
    final selection = ref.read(sendSelectionProvider);
    final adding = !selection.checkedIds.contains(item.id);
    actions.toggle(item);
    ref.read(playSoundProvider)(
      adding
          ? KatchiSound.pick(selection.checked.length + 1)
          : KatchiSound.unpick,
    );
    HapticFeedback.selectionClick();
    if (adding) flyTo(tile, _bag, child: FileThumb(item: item));
  }

  (TchiPose, String) _guide(SendSelection selection) {
    if (selection.problem case final problem?) return (TchiPose.sad, problem);
    if (selection.adding) {
      return (TchiPose.wait, 'Un instant, je prends vos fichiers…');
    }
    final checked = selection.checked;
    final bytes = totalBytes(checked);
    return switch (checked.length) {
      0 => (
        TchiPose.show,
        'Touchez vos fichiers, je les range dans ma sacoche.',
      ),
      _ when bytes > 1000000000 => (
        TchiPose.yes,
        '${formatBytes(bytes)}, c’est lourd\u00A0! Gardez les deux appareils '
            'proches.',
      ),
      1 => (TchiPose.yes, 'Un fichier, bien rangé\u00A0!'),
      final count => (
        TchiPose.yes,
        '$count éléments dans la sacoche, ${formatBytes(bytes)}.',
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final selection = ref.watch(sendSelectionProvider);
    final actions = ref.watch(sendActionsProvider);
    final library = ref.watch(mediaLibraryProvider);
    final tab = ref.watch(sendTabProvider);
    final (pose, text) = _guide(selection);
    final side = context.pageMargin;
    final asList = ref.watch(preferencesProvider.select((p) => p.asList));
    void setView(bool list) {
      ref.read(playSoundProvider)(KatchiSound.tap);
      ref.read(preferencesProvider.notifier).setAsList(list);
    }

    final wide = context.isWide;
    final field = _SearchField(
      controller: _search,
      focus: _searchFocus,
      onChanged: _look,
      onClear: _endSearch,
    );
    final media = library == null ? null : tab.media;

    Widget page = KatchiPage.fill(
      title: 'Envoyer des fichiers',
      guide: !wide && _searching
          ? null
          : TchiGuide(pose: pose, text: text, size: wide ? 78 : 72),
      action: wide
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                HeaderButton(
                  icon: KatchiIcons.chercher,
                  tooltip: 'Chercher un fichier',
                  onPressed: () {
                    if (_searching) return _endSearch();
                    setState(() => _searching = true);
                    _searchFocus.requestFocus();
                  },
                ),
                const SizedBox(width: 8),
                HeaderButton(
                  icon: asList ? KatchiIcons.vignettes : KatchiIcons.liste,
                  tooltip: asList ? 'Voir en vignettes' : 'Voir en liste',
                  onPressed: () => setView(!asList),
                ),
              ],
            ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide || _searching)
            Padding(
              padding: EdgeInsets.fromLTRB(side, 0, side, 6),
              child: Row(
                children: [
                  Expanded(child: field),
                  if (wide) ...[
                    const SizedBox(width: 14),
                    _ViewSwitch(asList: asList, onChanged: setView),
                  ],
                ],
              ),
            ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: side),
            child: const Align(
              alignment: Alignment.centerLeft,
              child: MaxWidth(460, child: SendTargetBar()),
            ),
          ),
          const SizedBox(height: 6),
          _Tabs(
            selected: tab,
            selection: selection,
            tabs: actions?.tabs ?? SendTab.values,
          ),
          const SizedBox(height: 10),
          Expanded(
            child: media != null
                ? _MediaPane(
                    key: ValueKey(media),
                    kind: media,
                    selection: selection,
                    asList: asList,
                    onToggle: _toggle,
                    onOther: actions == null ? null : () => actions.add(tab),
                  )
                : tab == SendTab.apps && ref.watch(appLibraryProvider) != null
                ? _AppsPane(
                    selection: selection,
                    asList: asList,
                    onToggle: _toggle,
                    onOther: actions == null ? null : () => actions.add(tab),
                  )
                : _ChosenPane(
                    tab: tab,
                    selection: selection,
                    asList: asList,
                    search: ref.watch(sendSearchProvider),
                    onToggle: _toggle,
                    onAdd: actions == null || selection.adding
                        ? null
                        : () => actions.add(tab),
                    canDrop: actions?.dropPaths != null,
                  ),
          ),
          _Bag(bagKey: _bag, selection: selection, enabled: actions != null),
        ],
      ),
    );
    if (actions?.dropPaths case final drop?) {
      page = DropTarget(
        onDragEntered: (_) => setState(() => _hovering = true),
        onDragExited: (_) => setState(() => _hovering = false),
        onDragDone: (details) =>
            drop([for (final file in details.files) file.path]),
        child: Stack(
          fit: StackFit.expand,
          children: [
            page,
            if (_hovering)
              const IgnorePointer(
                child: ColoredBox(
                  color: Color(0xE60755D9),
                  child: Center(child: _DropHere()),
                ),
              ),
          ],
        ),
      );
    }
    return page;
  }
}

class _DropHere extends StatelessWidget {
  const _DropHere();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Tchi(pose: TchiPose.cheer, size: 180, playful: false),
      const SizedBox(height: 14),
      Text(
        'Lâchez, je les attrape\u00A0!',
        style: Theme.of(context).textTheme.headlineSmall
            ?.copyWith(color: KatchiColors.white),
      ),
    ],
  );
}

class _Tabs extends ConsumerStatefulWidget {
  const _Tabs({
    required this.selected,
    required this.selection,
    required this.tabs,
  });

  final SendTab selected;
  final SendSelection selection;
  final List<SendTab> tabs;

  @override
  ConsumerState<_Tabs> createState() => _TabsState();
}

class _TabsState extends ConsumerState<_Tabs> {
  final _selected = GlobalKey();

  bool _current = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Sous une autre page, les onglets n'ont pas encore de place à l'écran.
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (current && !_current) _reveal(Duration.zero);
    _current = current;
  }

  @override
  void didUpdateWidget(_Tabs old) {
    super.didUpdateWidget(old);
    if (widget.selected != old.selected) {
      _reveal(const Duration(milliseconds: 260));
    }
  }

  /// L'onglet ouvert reste visible, même choisi depuis l'accueil.
  void _reveal(Duration duration) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final tab = _selected.currentContext;
        if (!_current || tab == null || !tab.mounted) return;
        Scrollable.ensureVisible(
          tab,
          alignment: 0.5,
          duration: MediaQuery.disableAnimationsOf(tab)
              ? Duration.zero
              : duration,
          curve: Curves.easeOutCubic,
        );
      });

  @override
  Widget build(BuildContext context) {
    final _Tabs(:selected, :selection, :tabs) = widget;
    final counts = <SendTab, int>{};
    for (final item in selection.checked) {
      final tab = SendTab.of(item.kind);
      counts[tab] = (counts[tab] ?? 0) + 1;
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: context.pageMargin),
      child: Row(
        children: [
          for (final tab in tabs)
            Padding(
              key: tab == selected ? _selected : null,
              padding: const EdgeInsets.only(right: 8),
              child: _Tab(
                tab: tab,
                count: counts[tab] ?? 0,
                selected: tab == selected,
                onTap: () {
                  if (tab == selected) return;
                  ref.read(playSoundProvider)(KatchiSound.tap);
                  ref.read(sendTabProvider.notifier).show(tab);
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.tab,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final SendTab tab;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: count == 0 ? tab.label : '${tab.label}, $count choisis',
      excludeSemantics: true,
      onTap: onTap,
      child: Surface(
        radius: KatchiRadius.small,
        color: selected ? KatchiColors.blue : null,
        side: selected ? BorderSide.none : null,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                tab.icon == null ? 14 : 8,
                0,
                tab.icon == null ? 14 : 10,
                0,
              ),
              child: Row(
                children: [
                  if (tab.icon case final icon?) ...[
                    DrawnIcon(icon, size: 18, onAccent: selected),
                    const SizedBox(width: 6),
                  ],
                  // Largeur entière : le texte des onglets suivants reste net.
                  IntrinsicWidth(
                    stepWidth: 2,
                    child: Text(
                      tab.label,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: selected ? KatchiColors.white : palette.ink,
                      ),
                    ),
                  ),
                  if (count > 0) ...[
                    const SizedBox(width: 7),
                    _Count(count, onBlue: selected),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Combien de fichiers choisis dans un onglet.
class _Count extends StatelessWidget {
  const _Count(this.count, {required this.onBlue});

  final int count;
  final bool onBlue;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
    padding: const EdgeInsets.symmetric(horizontal: 6),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: onBlue ? KatchiColors.white : KatchiColors.blue,
      borderRadius: const BorderRadius.all(Radius.circular(11)),
    ),
    child: Text(
      '$count',
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: onBlue ? KatchiColors.blue : KatchiColors.white,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focus,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return TextField(
      controller: controller,
      focusNode: focus,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      style: Theme.of(context).textTheme.bodyMedium,
      decoration: InputDecoration(
        hintText: 'Chercher un fichier',
        hintStyle: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: palette.soft),
        isDense: true,
        fillColor: palette.card,
        constraints: const BoxConstraints(minHeight: 48),
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        prefixIcon: Icon(KatchiIcons.chercher, size: 21, color: palette.soft),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Effacer la recherche',
                onPressed: onClear,
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
        enabledBorder: OutlineInputBorder(
          borderRadius: KatchiRadius.small,
          borderSide: BorderSide(color: palette.line),
        ),
      ),
    );
  }
}

/// Vignettes ou liste.
class _ViewSwitch extends StatelessWidget {
  const _ViewSwitch({required this.asList, required this.onChanged});

  final bool asList;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    Widget option(IconData icon, String label, {required bool list}) {
      final selected = asList == list;
      return Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        onTap: () => onChanged(list),
        child: Tooltip(
          message: label,
          child: InkWell(
            onTap: () => onChanged(list),
            child: Ink(
              width: 52,
              height: 48,
              decoration: BoxDecoration(
                gradient: selected ? KatchiColors.blueFill : null,
              ),
              child: Icon(
                icon,
                size: 21,
                color: selected ? KatchiColors.white : palette.soft,
              ),
            ),
          ),
        ),
      );
    }

    return Surface(
      radius: KatchiRadius.small,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          option(KatchiIcons.vignettes, 'Voir en vignettes', list: false),
          option(KatchiIcons.liste, 'Voir en liste', list: true),
        ],
      ),
    );
  }
}

typedef OnToggle = void Function(BuildContext tile, FileItem item);

/// Photos, vidéos ou musiques du téléphone.
class _MediaPane extends ConsumerStatefulWidget {
  const _MediaPane({
    super.key,
    required this.kind,
    required this.selection,
    required this.asList,
    required this.onToggle,
    required this.onOther,
  });

  final MediaKind kind;
  final SendSelection selection;
  final bool asList;
  final OnToggle onToggle;
  final VoidCallback? onOther;

  @override
  ConsumerState<_MediaPane> createState() => _MediaPaneState();
}

class _MediaPaneState extends ConsumerState<_MediaPane> {
  late final AppLifecycleListener _listener;

  MediaController get _controller =>
      ref.read(mediaProvider(widget.kind).notifier);

  @override
  void initState() {
    super.initState();
    // L'accès a pu être donné dans les réglages du téléphone.
    _listener = AppLifecycleListener(
      onResume: () {
        final access = ref.read(mediaProvider(widget.kind)).access;
        if (access != MediaAccess.all) _controller.refresh();
      },
    );
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  String get _what => switch (widget.kind) {
    MediaKind.all => 'vos fichiers',
    MediaKind.image => 'vos photos',
    MediaKind.video => 'vos vidéos',
    MediaKind.audio => 'votre musique',
  };

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(mediaProvider(widget.kind));
    final side = context.pageMargin;
    final everything = widget.kind == MediaKind.all;
    final other = SoftButton(
      icon: Icons.folder_open_rounded,
      label: everything ? 'Choisir d’autres fichiers' : 'Chercher ailleurs',
      onPressed: widget.onOther,
    );
    // Fichiers ajoutés par le sélecteur, absents de la liste du téléphone.
    final search = ref.watch(sendSearchProvider);
    final known = {for (final item in state.items) item.file.id};
    final extra = [
      for (final item in widget.selection.items)
        if ((widget.kind == MediaKind.all ||
                SendTab.of(item.kind).media == widget.kind) &&
            !known.contains(item.id) &&
            matchesSearch(item, search))
          MediaItem(uri: item.id, name: item.name, bytes: item.bytes),
    ];

    if (state.access == MediaAccess.none && extra.isEmpty) {
      return SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: side),
        child: Moment(
          pose: TchiPose.show,
          size: 120,
          title: 'Montrez-moi $_what',
          message:
              'Tout s’affichera ici, et rien ne quitte votre téléphone tant '
              'que vous ne l’envoyez pas.',
          action: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(
                onPressed: _controller.request,
                child: Text('Afficher $_what'),
              ),
              const SizedBox(height: 10),
              other,
            ],
          ),
        ),
      );
    }
    if (state.finished && state.items.isEmpty && extra.isEmpty) {
      return SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: side),
        child: Moment(
          pose: state.failed ? TchiPose.sad : TchiPose.think,
          size: 120,
          title: state.failed
              ? 'Je n’y arrive pas'
              : search.isEmpty
              ? 'Rien par ici'
              : 'Aucun fichier à ce nom',
          message: !state.failed && search.isNotEmpty
              ? 'Je n’ai rien trouvé pour «\u00A0$search\u00A0».'
              : state.failed
              ? 'Le téléphone ne me montre pas $_what pour le moment.'
              : 'Je n’ai pas trouvé $_what sur ce téléphone.',
          action: other,
        ),
      );
    }

    final items = [...extra, ...state.items];
    final partial = state.access == MediaAccess.some;
    return NotificationListener<ScrollNotification>(
      onNotification: (scroll) {
        if (scroll.metrics.extentAfter < 900) _controller.more();
        return false;
      },
      child: CustomScrollView(
        slivers: [
          // Les documents ne sont pas dans cette liste : les proposer d'abord.
          if (everything)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 0, side, 10),
              sliver: SliverToBoxAdapter(child: other),
            ),
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: side),
            sliver: switch (widget.kind) {
              _ when widget.asList || widget.kind == MediaKind.audio =>
                SliverList.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => FileLine(
                    item: items[i].file,
                    detail: _detail(items[i]),
                    selected: widget.selection.checkedIds.contains(
                      items[i].file.id,
                    ),
                    onTap: widget.onToggle,
                  ),
                ),
              _ => SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: widget.kind == MediaKind.video
                      ? 190
                      : 124,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: widget.kind == MediaKind.video ? 4 / 3 : 1,
                ),
                itemCount: items.length,
                itemBuilder: (_, i) => FileTile(
                  item: items[i].file,
                  duration: items[i].duration,
                  named:
                      items[i].file.kind != FileKind.image &&
                      items[i].file.kind != FileKind.video,
                  selected: widget.selection.checkedIds.contains(
                    items[i].file.id,
                  ),
                  onTap: widget.onToggle,
                ),
              ),
            },
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, 14, side, 18),
            sliver: SliverToBoxAdapter(
              child: everything
                  ? partial
                        ? SoftButton(
                            icon: Icons.add_photo_alternate_outlined,
                            label: 'En montrer plus',
                            onPressed: _controller.request,
                          )
                        : null
                  : partial
                  ? ButtonPair(
                      first: SoftButton(
                        icon: Icons.add_photo_alternate_outlined,
                        label: 'En montrer plus',
                        onPressed: _controller.request,
                      ),
                      second: other,
                    )
                  : other,
            ),
          ),
        ],
      ),
    );
  }

  static String _detail(MediaItem item) => [
    if (item.duration case final duration?) formatDuration(duration),
    formatBytes(item.file.bytes),
  ].join(', ');
}

/// Applications installées sur le téléphone.
class _AppsPane extends ConsumerWidget {
  const _AppsPane({
    required this.selection,
    required this.asList,
    required this.onToggle,
    required this.onOther,
  });

  final SendSelection selection;
  final bool asList;
  final OnToggle onToggle;
  final VoidCallback? onOther;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final side = context.pageMargin;
    final apps = ref.watch(installedAppsProvider);
    final other = SoftButton(
      icon: Icons.folder_open_rounded,
      label: 'Chercher ailleurs',
      onPressed: onOther,
    );
    Widget moment(TchiPose pose, String title, String message) =>
        SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: side),
          child: Moment(
            pose: pose,
            size: 120,
            title: title,
            message: message,
            action: apps.isLoading ? null : other,
          ),
        );
    final search = ref.watch(sendSearchProvider);
    final installed = apps.value ?? const <InstalledApp>[];
    final found = [
      for (final app in installed)
        if (matchesSearch(app, search)) app,
    ];
    final known = {for (final app in installed) app.id};
    final extra = [
      for (final item in selection.items)
        if (item.kind == FileKind.app &&
            !known.contains(item.id) &&
            matchesSearch(item, search))
          item,
    ];
    if (extra.isEmpty && found.isEmpty) {
      return switch (apps) {
        AsyncLoading() => moment(
          TchiPose.seek,
          'Un instant…',
          'Je rassemble vos applications.',
        ),
        AsyncError() => moment(
          TchiPose.sad,
          'Je n’y arrive pas',
          'Le téléphone ne me montre pas vos applications pour le moment.',
        ),
        _ when search.isNotEmpty => moment(
          TchiPose.think,
          'Aucune application à ce nom',
          'Je n’ai rien trouvé pour «\u00A0$search\u00A0».',
        ),
        _ => moment(
          TchiPose.think,
          'Rien par ici',
          'Je n’ai pas trouvé d’application à partager sur ce téléphone.',
        ),
      };
    }
    final items = [...extra, ...found];
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: side),
          sliver: asList
              ? SliverList.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => FileLine(
                    item: items[i],
                    detail: formatBytes(items[i].bytes),
                    selected: selection.checkedIds.contains(items[i].id),
                    onTap: onToggle,
                  ),
                )
              : SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 124,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    mainAxisExtent:
                        76 + MediaQuery.textScalerOf(context).scale(48),
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, i) => AppTile(
                    item: items[i],
                    selected: selection.checkedIds.contains(items[i].id),
                    onTap: onToggle,
                  ),
                ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 14, side, 18),
          sliver: SliverToBoxAdapter(child: other),
        ),
      ],
    );
  }
}

/// Fichiers choisis avec le sélecteur du système.
class _ChosenPane extends StatelessWidget {
  const _ChosenPane({
    required this.tab,
    required this.selection,
    required this.asList,
    required this.search,
    required this.onToggle,
    required this.onAdd,
    required this.canDrop,
  });

  final SendTab tab;
  final SendSelection selection;
  final bool asList;
  final String search;
  final OnToggle onToggle;
  final VoidCallback? onAdd;
  final bool canDrop;

  String get _add => switch (tab) {
    SendTab.all => 'Choisir des fichiers',
    SendTab.photos => 'Choisir des photos',
    SendTab.videos => 'Choisir des vidéos',
    SendTab.music => 'Choisir de la musique',
    SendTab.documents => 'Choisir des documents',
    SendTab.apps => 'Choisir une application',
    SendTab.folders => 'Choisir un dossier',
  };

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final item in selection.items)
        if (tab.accepts(item.kind) && matchesSearch(item, search)) item,
    ];
    final side = context.pageMargin;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(side, 0, side, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AddZone(
            label: _add,
            hint: canDrop ? 'ou glissez-les dans cette fenêtre' : null,
            compact: items.isNotEmpty || search.isNotEmpty || !canDrop,
            inline: asList && context.isWide && items.isNotEmpty,
            onTap: onAdd,
          ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 12),
            _files(tab, items),
          ] else if (search.isNotEmpty)
            Moment(
              pose: TchiPose.think,
              size: 112,
              title: 'Aucun fichier à ce nom',
              message:
                  'Je cherche parmi les fichiers que vous avez ajoutés ici.',
            ),
        ],
      ),
    );
  }

  Widget _files(SendTab type, List<FileItem> items) {
    final checked = selection.checkedIds;
    // Tout mélangé, en vignettes ; la sacoche range ensuite par type.
    if (!asList &&
        (type == SendTab.all ||
            type == SendTab.photos ||
            type == SendTab.videos)) {
      return GridView.builder(
        shrinkWrap: true,
        primary: false,
        padding: EdgeInsets.zero,
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 134,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
        ),
        itemCount: items.length,
        itemBuilder: (_, i) => FileTile(
          item: items[i],
          selected: checked.contains(items[i].id),
          onTap: onToggle,
        ),
      );
    }
    return Column(
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: FileLine(
              item: item,
              detail: fileDetail(item),
              selected: checked.contains(item.id),
              onTap: onToggle,
            ),
          ),
      ],
    );
  }
}

/// « Photos », leur nombre et leur poids.
class TypeTitle extends StatelessWidget {
  const TypeTitle({
    super.key,
    required this.type,
    required this.items,
    this.action,
  });

  final SendTab type;
  final List<FileItem> items;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        DrawnIcon(type.icon ?? KatchiIcon.document, size: 20),
        const SizedBox(width: 6),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              header: true,
              child: Text.rich(
                TextSpan(
                  text: '${type.label} (${items.length})',
                  style: textTheme.titleMedium,
                  children: [
                    TextSpan(
                      text: '  ${formatBytes(totalBytes(items))}',
                      style: textTheme.bodyMedium?.copyWith(
                        color: context.palette.soft,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        ?action,
      ],
    );
  }
}

class _AddZone extends StatelessWidget {
  const _AddZone({
    required this.label,
    required this.hint,
    required this.compact,
    required this.inline,
    required this.onTap,
  });

  final String label;
  final String? hint;
  final bool compact;

  /// Sur une ligne, au-dessus d'une liste.
  final bool inline;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final icon = Icon(
      Icons.add_circle_rounded,
      size: compact ? 30 : 44,
      color: palette.accent,
    );
    final title = Text(
      label,
      textAlign: TextAlign.center,
      style: textTheme.titleMedium,
    );
    final detail = hint == null
        ? null
        : Text(
            hint!,
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: palette.soft),
          );
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: onTap != null,
        child: Surface(
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: inline ? 10 : (compact ? 14 : 44),
                horizontal: 16,
              ),
              child: inline
                  ? Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      children: [icon, title, ?detail],
                    )
                  : Column(
                      children: [
                        icon,
                        const SizedBox(height: 6),
                        title,
                        ?detail,
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Photo ou vidéo à cocher.
class FileTile extends StatelessWidget {
  const FileTile({
    super.key,
    required this.item,
    required this.selected,
    required this.onTap,
    this.duration,
    this.named = true,
  });

  /// Faux pour les photos et vidéos de la galerie : l'image suffit.
  final bool named;

  final FileItem item;
  final bool selected;
  final Duration? duration;
  final OnToggle onTap;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final time = still ? Duration.zero : const Duration(milliseconds: 200);
    return Semantics(
      button: true,
      selected: selected,
      label: '${item.name}, ${formatBytes(item.bytes)}',
      excludeSemantics: true,
      onTap: () => onTap(context, item),
      child: GestureDetector(
        onTap: () => onTap(context, item),
        child: AnimatedScale(
          scale: selected ? 0.92 : 1,
          duration: time,
          curve: Curves.easeOutBack,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: context.palette.card,
              borderRadius: KatchiRadius.medium,
              boxShadow: context.palette.lift,
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: KatchiRadius.medium,
              border: selected
                  ? Border.all(color: context.palette.accent, width: 3.5)
                  : Border.all(color: context.palette.line),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          FileThumb(
                            item: item,
                            iconSize: 34,
                            background: context.palette.card,
                          ),
                          if (duration case final duration?)
                            Positioned(
                              left: 7,
                              bottom: 6,
                              child: _Length(duration),
                            ),
                        ],
                      ),
                    ),
                    if (named) _TileName(item),
                  ],
                ),
                Positioned(
                  right: 7,
                  top: 7,
                  child: _Check(selected: selected, time: time),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Application à cocher : son icône et son nom.
class AppTile extends StatelessWidget {
  const AppTile({
    super.key,
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final FileItem item;
  final bool selected;
  final OnToggle onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final time = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    final name = switch (item) {
      InstalledApp(:final label) => label,
      _ => item.name,
    };
    return Semantics(
      button: true,
      selected: selected,
      label: '$name, ${formatBytes(item.bytes)}',
      excludeSemantics: true,
      onTap: () => onTap(context, item),
      child: GestureDetector(
        onTap: () => onTap(context, item),
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: KatchiRadius.medium,
            boxShadow: palette.lift,
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: KatchiRadius.medium,
            border: selected
                ? Border.all(color: palette.accent, width: 3)
                : Border.all(color: palette.line),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Column(
                children: [
                  SizedBox.square(
                    dimension: 56,
                    child: FileThumb(item: item, iconSize: 34),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall,
                  ),
                  Text(
                    formatBytes(item.bytes),
                    maxLines: 1,
                    style: textTheme.bodySmall?.copyWith(color: palette.soft),
                  ),
                ],
              ),
              Positioned(
                right: 0,
                top: 0,
                child: _Check(selected: selected, time: time),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Musique, document ou dossier à cocher.
class FileLine extends StatelessWidget {
  const FileLine({
    super.key,
    required this.item,
    required this.detail,
    required this.selected,
    required this.onTap,
  });

  final FileItem item;
  final String detail;
  final bool selected;
  final OnToggle onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final time = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    return Semantics(
      button: true,
      selected: selected,
      label: '${item.name}, $detail',
      excludeSemantics: true,
      onTap: () => onTap(context, item),
      child: Surface(
        color: selected ? palette.tint : null,
        side: selected ? BorderSide(color: palette.accent, width: 1.5) : null,
        child: KatchiRow(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Check(selected: selected, time: time, outlined: true),
              const SizedBox(width: 14),
              IconTile(
                size: 46,
                bare: true,
                child: SizedBox.expand(
                  child: FileThumb(
                    item: item,
                    iconSize: 31,
                    background: Colors.transparent,
                  ),
                ),
              ),
            ],
          ),
          title: switch (item) {
            InstalledApp(:final label) => label,
            _ => item.name,
          },
          subtitle: detail,
          onTap: () => onTap(context, item),
        ),
      ),
    );
  }
}

/// Sous l'aperçu, l'icône dit encore le type.
class _TileName extends StatelessWidget {
  const _TileName(this.item);

  final FileItem item;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: context.palette.line)),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 6, 7),
      child: Row(
        children: [
          DrawnIcon(fileIcon(item.kind), size: 13),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Length extends StatelessWidget {
  const _Length(this.duration);

  final Duration duration;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Color(0xD9071B49),
      borderRadius: BorderRadius.all(Radius.circular(7)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      child: Text(
        formatDuration(duration),
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: KatchiColors.white),
      ),
    ),
  );
}

class _Check extends StatelessWidget {
  const _Check({
    required this.selected,
    required this.time,
    this.outlined = false,
  });

  final bool selected;
  final Duration time;

  /// Montre la case vide, là où rien d'autre ne dit qu'on peut cocher.
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final mark = AnimatedScale(
      scale: selected ? 1 : 0,
      duration: time,
      curve: Curves.easeOutBack,
      child: Container(
        width: 24,
        height: 24,
        decoration: const BoxDecoration(
          color: KatchiColors.blue,
          borderRadius: BorderRadius.all(Radius.circular(8)),
          // Se détache d'une image de la même couleur.
          border: Border.fromBorderSide(
            BorderSide(color: KatchiColors.white, width: 1.5),
          ),
        ),
        child: const Icon(
          KatchiIcons.coche,
          size: 18,
          color: KatchiColors.white,
        ),
      ),
    );
    if (!outlined) return mark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(8)),
        border: Border.all(color: palette.soft, width: 1.5),
      ),
      child: mark,
    );
  }
}

/// La sacoche : ce qui est choisi, et le départ.
class _Bag extends ConsumerWidget {
  const _Bag({
    required this.bagKey,
    required this.selection,
    required this.enabled,
  });

  final GlobalKey bagKey;
  final SendSelection selection;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final checked = selection.checked;
    final count = checked.length;
    final textTheme = Theme.of(context).textTheme;
    final palette = context.palette;
    final last = checked.length > 3
        ? checked.sublist(checked.length - 3)
        : checked;
    final stack = SizedBox(
      key: MediaQuery.textScalerOf(context).scale(1) >= 1.3 ? null : bagKey,
      width: 58,
      height: 48,
      child: ExcludeSemantics(
        child: count == 0
            ? Icon(KatchiIcons.pile, size: 32, color: palette.accent)
            : Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final (i, item) in last.indexed)
                    Positioned(
                      left: i * 7,
                      top: i * 3,
                      child: Transform.rotate(
                        angle: -0.15 + i * 0.12,
                        child: Container(
                          width: 40,
                          height: 40,
                          clipBehavior: Clip.antiAlias,
                          foregroundDecoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: palette.card, width: 2.5),
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: FileThumb(item: item, iconSize: 20),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
    final summary = MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(switch (count) {
            0 => 'Rien de choisi',
            1 => '1 élément',
            _ => '$count éléments',
          }, style: textTheme.titleSmall),
          if (count > 0)
            Text(
              formatBytes(totalBytes(checked)),
              style: textTheme.bodySmall?.copyWith(color: palette.soft),
            ),
        ],
      ),
    );
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    final button = FilledButton(
      onPressed: enabled && count > 0
          ? () {
              ref.read(playSoundProvider)(KatchiSound.tap);
              context.go(AppRoutes.bag);
            }
          : null,
      child: large
          // Pas la place d'un résumé à côté : il tient dans le bouton.
          ? Text(
              count == 0
                  ? 'Continuer'
                  : 'Continuer, ${formatBytes(totalBytes(checked))}',
              textAlign: TextAlign.center,
            )
          : const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Continuer'),
                SizedBox(width: 10),
                Icon(KatchiIcons.suite, size: 20),
              ],
            ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        context.pageMargin,
        6,
        context.pageMargin,
        context.isWide ? 16 : 10,
      ),
      child: Surface(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
          child: large
              // Le vol des vignettes y arrive aussi.
              ? KeyedSubtree(key: bagKey, child: button)
              : Row(
                  children: [
                    stack,
                    const SizedBox(width: 12),
                    Expanded(child: summary),
                    const SizedBox(width: 10),
                    button,
                  ],
                ),
        ),
      ),
    );
  }
}
