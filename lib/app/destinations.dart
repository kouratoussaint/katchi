import 'package:material_ui/material_ui.dart';

/// Sections principales, dans l'ordre des branches du routeur.
///
/// Mobile : barre inférieure à cinq entrées. Ordinateur : barre latérale, qui
/// ajoute « Appareils ».
enum AppDestination {
  home('Accueil', '/', Icons.home_outlined, Icons.home_rounded),
  send('Envoyer', '/envoyer', Icons.send_outlined, Icons.send_rounded),
  receive(
    'Recevoir',
    '/recevoir',
    Icons.file_download_outlined,
    Icons.file_download_rounded,
  ),
  transfers(
    'Transferts',
    '/transferts',
    Icons.swap_horiz_rounded,
    Icons.swap_horiz_rounded,
  ),
  devices(
    'Appareils',
    '/appareils',
    Icons.devices_outlined,
    Icons.devices_rounded,
    inBottomBar: false,
  ),
  settings(
    'Réglages',
    '/reglages',
    Icons.settings_outlined,
    Icons.settings_rounded,
  );

  const AppDestination(
    this.label,
    this.path,
    this.icon,
    this.selectedIcon, {
    this.inBottomBar = true,
  });

  final String label;
  final String path;
  final IconData icon;
  final IconData selectedIcon;
  final bool inBottomBar;

  static final List<AppDestination> bottomBar = values
      .where((destination) => destination.inBottomBar)
      .toList(growable: false);
}
