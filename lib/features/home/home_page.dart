import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/navigation.dart';
import '../../core/services.dart';
import '../../design_system/design_system.dart';
import '../devices/local_device.dart';
import '../send/send_state.dart';
import 'home_guide.dart';
import 'nearby.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = context.isWide;
    // Sur un petit écran, garder les appareils proches visibles.
    final short = context.isShort;
    final palette = context.palette;
    void open(AppDestination destination) {
      // « Envoyer » montre tout ; les raccourcis mènent à un seul type.
      if (destination == AppDestination.send) {
        ref.read(sendTabProvider.notifier).show(SendTab.all);
        ref.read(sendTargetControllerProvider.notifier).clear();
      }
      openSection(context, ref, destination);
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: palette.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Material(
        color: palette.page,
        child: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              context.pageMargin,
              wide ? 20 : 12,
              context.pageMargin,
              20,
            ),
            child: Align(
              alignment: wide ? Alignment.topLeft : Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: wide
                      ? KatchiLayout.wideMaxWidth
                      : KatchiLayout.mobileMaxWidth,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!wide) ...[
                      Row(
                        children: [
                          const KatchiHorizontalLogo(),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: _NameChip(
                                onTap: () => open(AppDestination.settings),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: MaxWidth(
                        480,
                        child: HomeGuide(
                          size: wide
                              ? 146
                              : short
                              ? 78
                              : 118,
                        ),
                      ),
                    ),
                    SizedBox(height: short ? 8 : 14),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: ActionCard.send(
                              onTap: () => open(AppDestination.send),
                            ),
                          ),
                          SizedBox(width: wide ? 24 : 14),
                          Expanded(
                            child: ActionCard.receive(
                              onTap: () => open(AppDestination.receive),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: short ? 10 : 18),
                    const _Categories(),
                    SizedBox(height: short ? 6 : 18),
                    const Nearby(),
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

class _NameChip extends ConsumerWidget {
  const _NameChip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(deviceNameProvider);
    if (name == null) return const SizedBox(height: 48);
    final platform = ref.watch(devicePlatformProvider);
    return Semantics(
      button: true,
      label: 'Mon nom pour les autres : $name',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: context.palette.tint,
        borderRadius: KatchiRadius.small,
        child: InkWell(
          onTap: onTap,
          borderRadius: KatchiRadius.small,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DrawnIcon(deviceIcon(platform), size: 17),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(fontSize: 13),
                    ),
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

/// Raccourcis vers chaque sorte de fichier.
class _Categories extends ConsumerWidget {
  const _Categories();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabs = [
      for (final tab in ref.watch(sendActionsProvider)?.tabs ?? SendTab.values)
        if (tab != SendTab.all) tab,
    ];
    final narrow = MediaQuery.sizeOf(context).width < 350;
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(
      fontSize: narrow ? 11 : null,
      letterSpacing: narrow ? -0.2 : null,
    );
    Widget category(SendTab tab) {
      void open() {
        ref.read(sendTabProvider.notifier).show(tab);
        ref.read(sendTargetControllerProvider.notifier).clear();
        announceSection(ref, AppDestination.send);
        context.go(AppDestination.send.path);
      }

      return Semantics(
        button: true,
        label: 'Envoyer : ${tab.label}',
        excludeSemantics: true,
        onTap: open,
        child: InkWell(
          onTap: open,
          borderRadius: KatchiRadius.medium,
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: 4,
              horizontal: narrow ? 0 : 2,
            ),
            child: Column(
              children: [
                IconTile(
                  size: narrow ? 42 : 50,
                  child: DrawnIcon(tab.icon, size: narrow ? 23 : 27),
                ),
                const SizedBox(height: 5),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    switch (tab) {
                      SendTab.documents => 'Docs',
                      _ => tab.label,
                    },
                    maxLines: 1,
                    softWrap: false,
                    style: style,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (MediaQuery.textScalerOf(context).scale(1) >= 1.25) {
      return Wrap(
        spacing: 14,
        runSpacing: 8,
        children: [for (final tab in tabs) category(tab)],
      );
    }
    return Row(
      children: [for (final tab in tabs) Expanded(child: category(tab))],
    );
  }
}
