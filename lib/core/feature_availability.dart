import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Fonctions prévues par le dossier technique.
enum KatchiFeature {
  fileSelection,
  receiving,
  discovery,
  transfer,
  history,
  trustedDevices,
}

/// Fonctions réellement implémentées et vérifiées.
///
/// Une fonction n'entre ici qu'avec le lot qui la livre. Tant qu'elle est
/// absente, l'interface annonce qu'elle n'est pas disponible.
final availableFeaturesProvider = Provider<Set<KatchiFeature>>(
  (ref) => const {
    KatchiFeature.discovery,
    KatchiFeature.fileSelection,
    KatchiFeature.transfer,
    KatchiFeature.receiving,
  },
);
