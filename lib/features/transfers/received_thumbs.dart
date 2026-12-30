import 'dart:io';
import 'dart:math';
import 'dart:ui' show ImageDescriptor, ImmutableBuffer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../core/models/file_item.dart';
import '../../core/models/transfer.dart';
import '../../core/services.dart';
import '../../design_system/design_system.dart';
import '../send/file_thumb.dart';
import 'open_received.dart';

/// Ce qu'il faut savoir d'un élément pour en montrer l'aperçu.
typedef ReceivedPreview = ({String place, FileKind kind, int bytes});

/// Où lire l'aperçu d'un fichier reçu. Nul s'il n'en a pas, s'il n'est plus
/// là, ou s'il serait trop lourd à dessiner : son icône le remplace.
final receivedSourceProvider = FutureProvider.autoDispose
    .family<String?, ReceivedPreview>((ref, item) async {
      if (!item.kind.hasPreview) return null;
      try {
        final files = await ref.watch(receivedFilesProvider.future);
        final source = await files.source(item.place);
        // Sur Android, c'est le système qui prépare la vignette.
        if (source == null || source.startsWith('content://')) return source;
        return item.kind != FileKind.image ||
                await isLightImage(File(source), item.bytes)
            ? source
            : null;
      } on Object {
        return null;
      }
    });

/// Vrai si l'image se dessine sans risque pour la mémoire : une petite image
/// peut cacher des dimensions démesurées.
Future<bool> isLightImage(File file, int bytes) async {
  const maxBytes = 40 * 1000 * 1000;
  const maxPixels = 120 * 1000 * 1000;
  if (bytes > maxBytes || await file.length() > maxBytes) return false;
  final buffer = await ImmutableBuffer.fromFilePath(file.path);
  try {
    final image = await ImageDescriptor.encoded(buffer);
    try {
      return image.width * image.height <= maxPixels;
    } finally {
      image.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

/// Ce qui vient d'arriver, à toucher pour l'ouvrir.
class ReceivedThumbs extends ConsumerWidget {
  const ReceivedThumbs(this.items, {super.key});

  final List<SharedItem> items;

  static const _places = 4;

  /// Ce qui se reconnaît à l'image passe devant.
  static bool _visual(SharedItem item) =>
      item.kind == FileKind.image || item.kind == FileKind.video;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sorted = [
      ...items.where(_visual),
      ...items.where((item) => !_visual(item)),
    ];
    final all = sorted.length <= _places;
    final shown = sorted.take(all ? _places : _places - 1);
    final more = sorted.length - shown.length;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final item in shown)
          _Tile(
            label: 'Ouvrir ${item.name}',
            onTap: () => openReceived(context, ref, item),
            child: ReceivedPreviewImage(item),
          ),
        if (!all)
          _Tile(
            label: 'Voir les $more autres',
            onTap: () => context.go(AppRoutes.lastShare),
            child: Center(
              child: Text(
                '+$more',
                textScaler: TextScaler.noScaling,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
      ],
    );
  }
}

/// Aperçu d'un élément reçu et rangé, sinon l'icône de son type.
class ReceivedPreviewImage extends ConsumerWidget {
  const ReceivedPreviewImage(this.item, {super.key, this.iconSize = 30});

  final SharedItem item;
  final double iconSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = ref
        .watch(
          receivedSourceProvider((
            place: item.place!,
            kind: item.kind,
            bytes: item.bytes,
          )),
        )
        .value;
    return source == null
        ? Center(child: DrawnIcon(fileIcon(item.kind), size: iconSize))
        : FileThumb(
            item: item.file(source),
            iconSize: iconSize,
            background: Colors.transparent,
          );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.onTap, required this.child});

  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final room = MediaQuery.sizeOf(context).width - 2 * context.pageMargin;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: SizedBox.square(
        dimension: min(68, room / ReceivedThumbs._places - 8),
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          onTap: onTap,
          child: Material(
            color: context.palette.tint,
            borderRadius: KatchiRadius.medium,
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                child,
                Material(
                  type: MaterialType.transparency,
                  child: InkWell(onTap: onTap),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
