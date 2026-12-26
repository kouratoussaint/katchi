import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../core/format.dart';
import '../../core/models/file_item.dart';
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
    final low = MediaQuery.sizeOf(context).height < 520;
    final media = library == null ? null : tab.media;

    Widget page = KatchiPage.fill(
      title: 'Que voulez-vous envoyer\u00A0?',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!low)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: side),
              child: Align(
                alignment: Alignment.centerLeft,
                child: MaxWidth(
                  460,
                  child: TchiGuide(pose: pose, text: text, size: 84),
                ),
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
                    onToggle: _toggle,
                    onOther: actions == null ? null : () => actions.add(tab),
                  )
                : tab == SendTab.apps && ref.watch(appLibraryProvider) != null
                ? _AppsPane(
                    selection: selection,
                    onToggle: _toggle,
                    onOther: actions == null ? null : () => actions.add(tab),
                  )
                : _ChosenPane(
                    tab: tab,
                    selection: selection,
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
      child: Material(
        color: selected ? KatchiColors.blue : palette.tint,
        borderRadius: KatchiRadius.small,
        child: InkWell(
          borderRadius: KatchiRadius.small,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 13, 0),
              child: Row(
                children: [
                  DrawnIcon(tab.icon, size: 20, onAccent: selected),
                  const SizedBox(width: 5),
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
                    _Slanted(
                      child: Text(
                        '$count',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: KatchiColors.night),
                      ),
                    ),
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

/// Étiquette orange, penchée comme le point du logo.
class _Slanted extends StatelessWidget {
  const _Slanted({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Transform(
    transform: Matrix4.skewX(-0.18),
    alignment: Alignment.center,
    child: Container(
      constraints: const BoxConstraints(minWidth: 24, minHeight: 21),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: KatchiColors.orange,
        borderRadius: BorderRadius.all(Radius.circular(7)),
      ),
      child: child,
    ),
  );
}

typedef OnToggle = void Function(BuildContext tile, FileItem item);

/// Photos, vidéos ou musiques du téléphone.
class _MediaPane extends ConsumerStatefulWidget {
  const _MediaPane({
    super.key,
    required this.kind,
    required this.selection,
    required this.onToggle,
    required this.onOther,
  });

  final MediaKind kind;
  final SendSelection selection;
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
    final known = {for (final item in state.items) item.file.id};
    final extra = [
      for (final item in widget.selection.items)
        if ((widget.kind == MediaKind.all ||
                SendTab.of(item.kind).media == widget.kind) &&
            !known.contains(item.id))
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
          title: state.failed ? 'Je n’y arrive pas' : 'Rien par ici',
          message: state.failed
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
              MediaKind.audio => SliverList.separated(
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
    required this.onToggle,
    required this.onOther,
  });

  final SendSelection selection;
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
    final found = apps.value ?? const <InstalledApp>[];
    final known = {for (final app in found) app.id};
    final extra = [
      for (final item in selection.items)
        if (item.kind == FileKind.app && !known.contains(item.id)) item,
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
          sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 124,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              mainAxisExtent: 76 + MediaQuery.textScalerOf(context).scale(48),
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
    required this.onToggle,
    required this.onAdd,
    required this.canDrop,
  });

  final SendTab tab;
  final SendSelection selection;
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
        if (tab.accepts(item.kind)) item,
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
            compact: items.isNotEmpty || !canDrop,
            onTap: onAdd,
          ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 12),
            _files(tab, items),
          ],
        ],
      ),
    );
  }

  Widget _files(SendTab type, List<FileItem> items) {
    final checked = selection.checkedIds;
    // Tout mélangé, en vignettes ; la sacoche range ensuite par type.
    if (type == SendTab.all ||
        type == SendTab.photos ||
        type == SendTab.videos) {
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
        DrawnIcon(type.icon, size: 20),
        const SizedBox(width: 6),
        Expanded(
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
    required this.onTap,
  });

  final String label;
  final String? hint;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: onTap != null,
        child: Material(
          color: palette.tint,
          borderRadius: KatchiRadius.medium,
          child: InkWell(
            onTap: onTap,
            borderRadius: KatchiRadius.medium,
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: compact ? 14 : 44,
                horizontal: 16,
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.add_circle_rounded,
                    size: compact ? 30 : 44,
                    color: palette.accent,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: textTheme.titleMedium,
                  ),
                  if (hint case final hint?)
                    Text(
                      hint,
                      textAlign: TextAlign.center,
                      style: textTheme.bodySmall?.copyWith(color: palette.soft),
                    ),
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
  });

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
              color: context.palette.tint,
              borderRadius: KatchiRadius.medium,
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: KatchiRadius.medium,
              border: selected
                  ? Border.all(color: KatchiColors.blue, width: 4)
                  : null,
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                FileThumb(item: item, iconSize: 36),
                // Sans image à voir, il faut au moins un nom.
                if (item.kind != FileKind.image && item.kind != FileKind.video)
                  Positioned(
                    left: 6,
                    right: 6,
                    bottom: duration == null ? 6 : 26,
                    child: Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                if (duration case final duration?)
                  Positioned(
                    left: 7,
                    bottom: 7,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: Color(0xD9071B49),
                        borderRadius: BorderRadius.all(Radius.circular(7)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        child: Text(
                          formatDuration(duration),
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: KatchiColors.white),
                        ),
                      ),
                    ),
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
            color: palette.tint,
            borderRadius: KatchiRadius.medium,
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: KatchiRadius.medium,
            border: selected
                ? Border.all(color: palette.accent, width: 3)
                : null,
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
      child: Material(
        color: palette.tint,
        shape: RoundedRectangleBorder(
          borderRadius: KatchiRadius.medium,
          side: selected
              ? BorderSide(color: palette.accent, width: 3)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: KatchiRow(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          leading: Container(
            width: 42,
            height: 42,
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: palette.page,
              borderRadius: const BorderRadius.all(Radius.circular(13)),
            ),
            child: DrawnIcon(fileIcon(item.kind)),
          ),
          title: item.name,
          subtitle: detail,
          trailing: _Check(selected: selected, time: time),
          onTap: () => onTap(context, item),
        ),
      ),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({required this.selected, required this.time});

  final bool selected;
  final Duration time;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: selected ? 1 : 0,
    duration: time,
    curve: Curves.easeOutBack,
    child: const _Slanted(
      child: Icon(Icons.check_rounded, size: 18, color: KatchiColors.night),
    ),
  );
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
    final last = checked.length > 3
        ? checked.sublist(checked.length - 3)
        : checked;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.palette.line)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          context.pageMargin,
          10,
          context.pageMargin,
          10,
        ),
        child: Row(
          children: [
            SizedBox(
              key: bagKey,
              width: count == 0 ? 0 : 58,
              height: 48,
              child: ExcludeSemantics(
                child: Stack(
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
                              border: Border.all(
                                color: context.palette.page,
                                width: 2.5,
                              ),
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
            ),
            if (count > 0) const SizedBox(width: 10),
            if (context.isWide) const Spacer(),
            Flexible(
              flex: context.isWide ? 0 : 1,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: context.isWide ? 320 : double.infinity,
                ),
                child: FilledButton(
                  onPressed: enabled && count > 0
                      ? () {
                          ref.read(playSoundProvider)(KatchiSound.tap);
                          context.go(AppRoutes.bag);
                        }
                      : null,
                  child: count == 0
                      ? const Text('Choisissez d’abord un fichier')
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Voir ma sacoche'),
                                    Text(
                                      '$count '
                                      '${count < 2 ? 'élément' : 'éléments'}, '
                                      '${formatBytes(totalBytes(checked))}',
                                      style: textTheme.bodySmall?.copyWith(
                                        color: KatchiColors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Icon(Icons.arrow_forward_rounded, size: 20),
                          ],
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
