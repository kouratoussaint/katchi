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
    final visual = item.kind == FileKind.image || item.kind == FileKind.video;
    if (!visual) return icon;
    if (item.id.startsWith('content://')) {
      final cache = ref.watch(thumbnailCacheProvider);
      if (cache == null) return icon;
      return _Thumbnail(load: () => cache.of(item.id), id: item.id, icon: icon);
    }
    if (item.kind == FileKind.image && !kIsWeb) {
      return Image.file(
        File(item.id),
        fit: BoxFit.cover,
        cacheWidth: 256,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => icon,
      );
    }
    return icon;
  }
}

class _Thumbnail extends StatefulWidget {
  const _Thumbnail({
    required this.load,
    required this.id,
    required this.icon,
    this.fit = BoxFit.cover,
  });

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
      final bytes => Image.memory(
        bytes,
        fit: widget.fit,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => widget.icon,
      ),
    },
  );
}
