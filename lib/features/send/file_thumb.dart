import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/file_item.dart';
import '../../design_system/design_system.dart';
import '../../storage/app_library.dart';
import 'media_state.dart';

/// Aperçu d'un fichier choisi sur cet appareil : sa vignette si elle existe,
/// sinon l'icône de son type.
class FileThumb extends ConsumerWidget {
  const FileThumb({
    super.key,
    required this.item,
    this.iconSize = 25,
    this.background,
  });

  final Color? background;

  final FileItem item;
  final double iconSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final icon = ColoredBox(
      color: background ?? context.palette.tint,
      child: Center(child: DrawnIcon(fileIcon(item.kind), size: iconSize)),
    );
    if (item case InstalledApp(:final package)) {
      final cache = ref.watch(appIconCacheProvider);
      if (cache == null) return icon;
      return ColoredBox(
        color: context.palette.tint,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: _Thumbnail(
            load: () => cache.of(package),
            id: item.id,
            icon: icon,
            fit: BoxFit.contain,
          ),
        ),
      );
    }
    final previews = ref.watch(previewCacheProvider);
    final preview = previews == null || !item.kind.hasPreview
        ? icon
        : _Thumbnail(
            load: () => previews.of((item.id, item.name, item.bytes)),
            id: item.id,
            icon: icon,
            // Un document se reconnaît à son titre.
            alignment:
                item.kind.isDocument && item.kind != FileKind.presentation
                ? Alignment.topCenter
                : Alignment.center,
            film: item.kind == FileKind.video,
            iconSize: iconSize,
          );
    if (item.kind == FileKind.image || item.kind == FileKind.video) {
      final cache = ref.watch(thumbnailCacheProvider);
      if (item.id.startsWith('content://') && cache != null) {
        return _Thumbnail(
          load: () => cache.of(item.id),
          id: item.id,
          icon: preview,
          film: item.kind == FileKind.video,
          iconSize: iconSize,
        );
      }
      if (item.kind == FileKind.image && !kIsWeb) {
        return Image.file(
          File(item.id),
          fit: BoxFit.cover,
          cacheWidth: 256,
          excludeFromSemantics: true,
          // Un format que Flutter ne lit pas, le système le connaît peut-être.
          errorBuilder: (_, _, _) => preview,
        );
      }
    }
    return preview;
  }
}

class _Thumbnail extends StatefulWidget {
  const _Thumbnail({
    required this.load,
    required this.id,
    required this.icon,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.film = false,
    this.iconSize = 25,
  });

  final Alignment alignment;

  /// Vrai pour une vidéo, reconnaissable à son bouton de lecture.
  final bool film;
  final double iconSize;

  final BoxFit fit;

  final Future<Uint8List?> Function() load;
  final String id;
  final Widget icon;

  @override
  State<_Thumbnail> createState() => _ThumbnailState();
}

class _ThumbnailState extends State<_Thumbnail> {
  late Future<Uint8List?> _bytes = widget.load();

  @override
  void didUpdateWidget(_Thumbnail old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) _bytes = widget.load();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _bytes,
    builder: (context, snapshot) => switch (snapshot.data) {
      null => widget.icon,
      final bytes => Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(
            bytes,
            fit: widget.fit,
            alignment: widget.alignment,
            gaplessPlayback: true,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => widget.icon,
          ),
          if (widget.film) Center(child: _Play(size: widget.iconSize)),
        ],
      ),
    },
  );
}

class _Play extends StatelessWidget {
  const _Play({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: const BoxDecoration(
      color: Color(0xB3071B49),
      shape: BoxShape.circle,
    ),
    child: Icon(
      Icons.play_arrow_rounded,
      size: size * 0.72,
      color: KatchiColors.white,
    ),
  );
}
