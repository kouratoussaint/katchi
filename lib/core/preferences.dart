import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'services.dart';

/// Choix d'affichage et de sons, gardés sur l'appareil.
class Preferences {
  const Preferences({
    this.sounds = true,
    this.dark = false,
    this.menuBar = true,
  });

  final bool sounds;
  final bool dark;

  /// Sur Mac : KATCHI reste dans la barre du haut, même fenêtre fermée.
  final bool menuBar;

  Preferences copyWith({bool? sounds, bool? dark, bool? menuBar}) =>
      Preferences(
        sounds: sounds ?? this.sounds,
        dark: dark ?? this.dark,
        menuBar: menuBar ?? this.menuBar,
      );
}

class PreferencesController extends Notifier<Preferences> {
  static const _sounds = 'sons';
  static const _dark = 'sombre';
  static const _menuBar = 'barre';

  @override
  Preferences build() {
    final store = ref.watch(localStoreProvider).value;
    return Preferences(
      sounds: store?.setting(_sounds) != 'non',
      dark: store?.setting(_dark) == 'oui',
      menuBar: store?.setting(_menuBar) != 'non',
    );
  }

  Future<void> setSounds(bool value) async {
    state = state.copyWith(sounds: value);
    await _save(_sounds, value);
  }

  Future<void> setDark(bool value) async {
    state = state.copyWith(dark: value);
    await _save(_dark, value);
  }

  Future<void> setMenuBar(bool value) async {
    state = state.copyWith(menuBar: value);
    await _save(_menuBar, value);
  }

  Future<void> _save(String key, bool value) async =>
      (await ref.read(localStoreProvider.future))
          .saveSetting(key, value ? 'oui' : 'non');
}

final preferencesProvider =
    NotifierProvider<PreferencesController, Preferences>(
      PreferencesController.new,
    );
