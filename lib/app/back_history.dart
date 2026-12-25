import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'destinations.dart';

/// Sections quittées, de la plus ancienne à la plus récente. Le bouton retour
/// du téléphone les rouvre l'une après l'autre, telles qu'elles étaient.
class BackHistory extends Notifier<List<AppDestination>> {
  @override
  List<AppDestination> build() => const [];

  /// À chaque changement de section, quelle qu'en soit la cause.
  void moved(AppDestination from, AppDestination to) {
    // L'accueil est le point de départ : on ne revient pas au-delà.
    if (to == AppDestination.home) {
      state = const [];
    } else {
      // Aller et venir entre deux sections ne doit pas allonger le retour.
      state = [
        for (final section in state)
          if (section != from && section != to) section,
        if (from != AppDestination.home) from,
      ];
    }
  }

  /// Section où revenir, retirée de la liste.
  AppDestination back() {
    if (state.isEmpty) return AppDestination.home;
    final previous = state.last;
    state = state.sublist(0, state.length - 1);
    return previous;
  }

  void clear() => state = const [];
}

final backHistoryProvider = NotifierProvider<BackHistory, List<AppDestination>>(
  BackHistory.new,
);
