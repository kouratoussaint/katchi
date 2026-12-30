import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';
import '../features/pairing/pairing_sheet.dart';
import '../features/receive/receive_state.dart';
import 'back_button.dart';
import 'destinations.dart';
import 'exit_guard.dart';
import 'first_name_host.dart';
import 'group_host.dart';
import 'menu_bar_host.dart';
import 'navigation.dart';
import 'share_host.dart';
import 'shortcut_host.dart';
import 'transfer_host.dart';

/// Cadre commun : barre inférieure sur mobile, barre latérale au format large.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  /// Toucher la section déjà ouverte ramène à sa première page.
  void _open(WidgetRef ref, AppDestination destination) {
    announceSection(ref, destination);
    shell.goBranch(
      destination.index,
      initialLocation: destination.index == shell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = AppDestination.values[shell.currentIndex];
    void open(AppDestination destination) => _open(ref, destination);
    return BackButtonHandler(
      shell: shell,
      child: PairingHost(
        child: TransferHost(
          child: GroupHost(
            child: ShortcutHost(
              child: FirstNameHost(
                child: MenuBarHost(
                  child: ShareHost(
                    child: ExitGuard(
                      child: context.isWide
                          ? Scaffold(
                              body: Row(
                                children: [
                                  _Sidebar(current: current, onOpen: open),
                                  Expanded(child: shell),
                                ],
                              ),
                            )
                          : Scaffold(
                              body: shell,
                              bottomNavigationBar: _BottomBar(
                                current: current,
                                onOpen: open,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.current, required this.onOpen});

  final AppDestination current;
  final ValueChanged<AppDestination> onOpen;

  @override
  Widget build(BuildContext context) {
    final items = AppDestination.bottomBar;
    // « Appareils » s'ouvre depuis les réglages, qui restent sélectionnés.
    final index = items.indexOf(
      current.inBottomBar ? current : AppDestination.settings,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.palette.card,
        border: Border(top: BorderSide(color: context.palette.line)),
        boxShadow: context.palette.lift,
      ),
      child: MediaQuery.withClampedTextScaling(
        // Un nom ne se coupe jamais en deux : il grandit tant qu'il tient.
        maxScaleFactor: (MediaQuery.sizeOf(context).width / items.length / 64)
            .clamp(1, 1.3),
        child: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (i) => onOpen(items[i]),
          destinations: [
            for (final item in items)
              NavigationDestination(
                icon: _DestinationIcon(item: item, icon: item.icon),
                selectedIcon: _DestinationIcon(
                  item: item,
                  icon: item.selectedIcon,
                ),
                label: item.label,
              ),
          ],
        ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.current, required this.onOpen});

  final AppDestination current;
  final ValueChanged<AppDestination> onOpen;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 228,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [context.palette.panel, context.palette.panelEnd],
        ),
        border: Border(right: BorderSide(color: context.palette.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SafeArea(
              right: false,
              bottom: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 24, 14, 16),
                children: [
                  const Padding(
                    padding: EdgeInsets.only(left: 6, bottom: 26),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: KatchiHorizontalLogo(),
                    ),
                  ),
                  for (final item in AppDestination.values)
                    _SidebarItem(
                      item: item,
                      selected: item == current,
                      onTap: () => onOpen(item),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final AppDestination item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? KatchiColors.white : context.palette.ink;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        button: true,
        selected: selected,
        child: FocusRing(
          borderRadius: KatchiRadius.small,
          child: Material(
            type: MaterialType.transparency,
            child: Ink(
              decoration: BoxDecoration(
                gradient: selected ? KatchiColors.blueFill : null,
                borderRadius: KatchiRadius.small,
              ),
              child: InkWell(
                onTap: onTap,
                borderRadius: KatchiRadius.small,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      _DestinationIcon(
                        item: item,
                        icon: selected ? item.selectedIcon : item.icon,
                        size: 21,
                        color: color,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          item.label,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                color: color,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Icône d'une section. Un point orange rappelle que cet appareil écoute.
class _DestinationIcon extends ConsumerWidget {
  const _DestinationIcon({
    required this.item,
    required this.icon,
    this.size,
    this.color,
  });

  final AppDestination item;
  final IconData icon;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final child = Icon(icon, size: size, color: color);
    if (item != AppDestination.receive) return child;
    final listening = ref.watch(
      receiveStateProvider.select((state) => state is ReceiveReady),
    );
    if (!listening) return child;
    return Badge(
      backgroundColor: KatchiColors.orange,
      smallSize: 9,
      child: child,
    );
  }
}
