import 'package:material_ui/material_ui.dart';

import '../design_system/katchi_icons.dart';

/// Sections principales, dans l'ordre des branches du routeur.
///
/// Mobile : barre inférieure à cinq entrées. Ordinateur : barre latérale, qui
/// ajoute « Appareils ».
enum AppDestination {
  home('Accueil', '/', KatchiIcons.accueil),
  send('Envoyer', '/envoyer', KatchiIcons.envoyer),
  receive('Recevoir', '/recevoir', KatchiIcons.recevoir),
  transfers('Transferts', '/transferts', KatchiIcons.transferts),
  devices('Appareils', '/appareils', KatchiIcons.appareils, inBottomBar: false),
  settings('Réglages', '/reglages', KatchiIcons.reglages);

  const AppDestination(
    this.label,
    this.path,
    this.icon, {
    this.inBottomBar = true,
  });

  final String label;
  final String path;
  final IconData icon;
  final bool inBottomBar;

  static final List<AppDestination> bottomBar = values
      .where((destination) => destination.inBottomBar)
      .toList(growable: false);
}
