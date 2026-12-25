import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/router.dart';
import '../../core/feature_availability.dart';
import '../../core/format.dart';
import '../../core/models/file_item.dart';
import '../../design_system/design_system.dart';
import 'send_state.dart';

/// Sélection des fichiers. Une commande sans action réelle reste désactivée.
class SendPage extends ConsumerWidget {
  const SendPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = context.isWide;
    final selection = ref.watch(sendSelectionProvider);
    final actions = ref.watch(sendActionsProvider);
    return KatchiPage(
      title: 'Envoyer des fichiers',
      onBack: () => context.go(AppDestination.home.path),
      footer: _Footer(selection: selection, enabled: actions != null),
      children: [
        const FeatureNotice(
          feature: KatchiFeature.fileSelection,
          message:
              'La sélection et l’envoi de fichiers ne sont pas encore '
              'disponibles dans cette version.',
        ),
        if (wide)
          _WideSelection(selection: selection, actions: actions)
        else
          _MobileSelection(selection: selection, actions: actions),
      ],
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.selection, required this.enabled});

  final SendSelection selection;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final checked = selection.checked;
    final summary = checked.isEmpty
        ? null
        : Semantics(
            liveRegion: true,
            child: Text.rich(
              TextSpan(
                text: checked.length == 1
                    ? '1 élément sélectionné'
                    : '${checked.length} éléments sélectionnés',
                style: textTheme.bodyMedium,
                children: [
                  TextSpan(
                    text: '\n${formatBytes(totalBytes(checked))}',
                    style: textTheme.titleSmall,
                  ),
                ],
              ),
            ),
          );
    final button = FilledButton.icon(
      onPressed: enabled && checked.isNotEmpty
          ? () => context.go(AppRoutes.recipient)
          : null,
      iconAlignment: IconAlignment.end,
      icon: const Icon(Icons.arrow_forward_rounded, size: 20),
      label: const Text('Continuer'),
    );
    if (context.isWide) {
      return Row(
        children: [
          Expanded(child: summary ?? const SizedBox.shrink()),
          button,
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (summary != null) ...[summary, const SizedBox(height: 10)],
        button,
      ],
    );
  }
}

const _emptySelection = KatchiCard(
  child: EmptyState(
    icon: Icons.insert_drive_file_outlined,
    title: 'Aucun fichier sélectionné',
    message: 'Les fichiers que vous choisirez s’afficheront ici.',
  ),
);

enum _Category {
  all('Tout', Icons.apps_rounded),
  photos('Photos', Icons.image_outlined),
  videos('Vidéos', Icons.videocam_outlined),
  documents('Docs', Icons.description_outlined);

  const _Category(this.label, this.icon);

  final String label;
  final IconData icon;

  bool accepts(FileKind kind) => switch (this) {
    all => true,
    photos => kind == FileKind.image,
    videos => kind == FileKind.video,
    documents => kind.isDocument,
  };
}

class _MobileSelection extends StatefulWidget {
  const _MobileSelection({required this.selection, required this.actions});

  final SendSelection selection;
  final SendActions? actions;

  @override
  State<_MobileSelection> createState() => _MobileSelectionState();
}

class _MobileSelectionState extends State<_MobileSelection> {
  _Category _category = _Category.all;

  @override
  Widget build(BuildContext context) {
    final SendSelection(:items, :checkedIds) = widget.selection;
    final actions = widget.actions;
    final visible = items.where((item) => _category.accepts(item.kind));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (final category in _Category.values) ...[
              if (category.index > 0) const SizedBox(width: 10),
              Expanded(
                child: _CategoryChip(
                  category: category,
                  selected: items.isNotEmpty && category == _category,
                  onTap: items.isEmpty
                      ? null
                      : () => setState(() => _category = category),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        if (items.isEmpty)
          _emptySelection
        else if (visible.isEmpty)
          const KatchiCard(
            child: EmptyState(
              icon: Icons.filter_alt_off_outlined,
              title: 'Rien dans cette catégorie',
              message: 'Choisissez « Tout » pour revoir votre sélection.',
            ),
          )
        else
          KatchiCard(
            padding: EdgeInsets.zero,
            child: RowList(
              children: [
                for (final item in visible)
                  MergeSemantics(
                    child: FileRow(
                      item: item,
                      onTap: actions == null
                          ? null
                          : () => actions.toggle(item),
                      trailing: Checkbox(
                        value: checkedIds.contains(item.id),
                        onChanged: actions == null
                            ? null
                            : (_) => actions.toggle(item),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (actions != null) ...[
          const SizedBox(height: 14),
          ButtonPair(
            first: OutlinedButton.icon(
              onPressed: actions.addFiles,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Fichiers'),
            ),
            second: OutlinedButton.icon(
              onPressed: actions.addFolder,
              icon: const Icon(Icons.create_new_folder_outlined, size: 20),
              label: const Text('Dossier'),
            ),
          ),
        ],
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final _Category category;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? KatchiColors.white : KatchiColors.night;
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: onTap != null,
        selected: selected,
        child: Opacity(
          opacity: onTap == null ? 0.55 : 1,
          child: Material(
            color: selected ? KatchiColors.blue : KatchiColors.white,
            shape: const RoundedRectangleBorder(
              borderRadius: KatchiRadius.medium,
              side: BorderSide(color: KatchiColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 12,
                ),
                child: Column(
                  children: [
                    Icon(
                      category.icon,
                      color: selected ? KatchiColors.white : KatchiColors.blue,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      category.label,
                      maxLines: 1,
                      style: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(color: foreground),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WideSelection extends StatelessWidget {
  const _WideSelection({required this.selection, required this.actions});

  final SendSelection selection;
  final SendActions? actions;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final items = selection.items;
    final actions = this.actions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              onPressed: actions?.addFiles,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Ajouter des fichiers'),
            ),
            OutlinedButton.icon(
              onPressed: actions?.addFolder,
              icon: const Icon(Icons.create_new_folder_outlined, size: 20),
              label: const Text('Ajouter un dossier'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Opacity(
          opacity: actions == null ? 0.55 : 1,
          child: CustomPaint(
            painter: const _DashedBorderPainter(),
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: items.isEmpty ? 24 : 12,
                horizontal: 16,
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.cloud_upload_outlined,
                    size: items.isEmpty ? 38 : 28,
                    color: KatchiColors.blue,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    actions == null
                        ? 'Glisser-déposer'
                        : 'Glissez-déposez vos fichiers ici',
                    textAlign: TextAlign.center,
                    style: textTheme.titleSmall,
                  ),
                  Text(
                    actions == null
                        ? 'Bientôt, vous pourrez déposer vos fichiers ici.'
                        : 'ou cliquez sur Ajouter des fichiers',
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        if (items.isEmpty)
          _emptySelection
        else ...[
          Text('Sélection (${items.length})', style: textTheme.titleMedium),
          const SizedBox(height: 8),
          KatchiCard(
            padding: EdgeInsets.zero,
            child: RowList(
              children: [
                for (final item in items)
                  FileRow(
                    item: item,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          semanticLabel: 'Envoyer ${item.name}',
                          value: selection.checkedIds.contains(item.id),
                          onChanged: actions == null
                              ? null
                              : (_) => actions.toggle(item),
                        ),
                        IconButton(
                          tooltip: 'Retirer ${item.name}',
                          onPressed: actions == null
                              ? null
                              : () => actions.remove(item),
                          icon: const Icon(Icons.close_rounded, size: 20),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = KatchiColors.blue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final outline = Path()
      ..addRRect(KatchiRadius.medium.toRRect(Offset.zero & size));
    for (final metric in outline.computeMetrics()) {
      for (var start = 0.0; start < metric.length; start += 11) {
        canvas.drawPath(metric.extractPath(start, start + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) => false;
}
