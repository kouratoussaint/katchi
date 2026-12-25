import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';
import '../features/pairing/pairing_dialog.dart';
import '../features/transfers/transfers_state.dart';
import 'destinations.dart';
import 'exit_guard.dart';
import 'transfer_host.dart';

/// Cadre commun : barre inférieure sur mobile, barre latérale au format large.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  /// Toucher la section déjà ouverte ramène à sa première page.
  void _open(AppDestination destination) => shell.goBranch(
    destination.index,
    initialLocation: destination.index == shell.currentIndex,
  );

  @override
  Widget build(BuildContext context) {
    final current = AppDestination.values[shell.currentIndex];
    return PopScope(
      // Retour système : revenir à l'accueil avant de quitter l'application.
      canPop: current == AppDestination.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.goBranch(AppDestination.home.index);
      },
      child: PairingHost(
        child: TransferHost(
          child: ExitGuard(
            child: context.isWide
                ? Scaffold(
                    body: Row(
                      children: [
                        _Sidebar(current: current, onOpen: _open),
                        Expanded(child: shell),
                      ],
                    ),
                  )
                : Scaffold(
                    body: shell,
                    bottomNavigationBar: _BottomBar(
                      current: current,
                      onOpen: _open,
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
    // « Appareils » s'ouvre depuis l'accueil, qui reste donc sélectionné.
    final index = current.inBottomBar ? items.indexOf(current) : 0;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: KatchiColors.white,
        border: Border(top: BorderSide(color: KatchiColors.border)),
      ),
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
      decoration: const BoxDecoration(
        color: KatchiColors.white,
        border: Border(right: BorderSide(color: KatchiColors.border)),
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
          if (MediaQuery.sizeOf(context).height >= 560) const BrandWaves(),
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
    final color = selected ? KatchiColors.white : KatchiColors.night;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        button: true,
        selected: selected,
        child: FocusRing(
          borderRadius: KatchiRadius.small,
          child: Material(
            color: selected ? KatchiColors.blue : Colors.transparent,
            borderRadius: KatchiRadius.small,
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
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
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
    );
  }
}

/// Icône d'une section, avec le nombre de demandes en attente sur « Recevoir ».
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
    final count = ref.watch(incomingRequestsProvider).length;
    if (count == 0) return child;
    return Badge(
      backgroundColor: KatchiColors.orange,
      textColor: KatchiColors.night,
      label: Text('$count'),
      child: child,
    );
  }
}
