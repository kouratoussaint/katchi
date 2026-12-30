import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'services.dart';

/// Écran sombre : suivre l'appareil, ou choisir.
enum DarkMode { system, on, off }

/// Choix d'affichage et de sons, gardés sur l'appareil.
class Preferences {
  const Preferences({
    this.sounds = true,
    this.dark = DarkMode.system,
    this.menuBar = true,
    this.background = true,
  });

  final bool sounds;
  final DarkMode dark;

  /// Sur Mac : KATCHI reste dans la barre du haut, même fenêtre fermée.
  final bool menuBar;

  /// Sur Android : KATCHI reste à l'écoute quand son écran disparaît.
  final bool background;

  Preferences copyWith({
    bool? sounds,
    DarkMode? dark,
    bool? menuBar,
    bool? background,
  }) => Preferences(
    sounds: sounds ?? this.sounds,
    dark: dark ?? this.dark,
    menuBar: menuBar ?? this.menuBar,
    background: background ?? this.background,
  );
}

class PreferencesController extends Notifier<Preferences> {
  static const _sounds = 'sons';
  static const _dark = 'sombre';
  static const _menuBar = 'barre';
  static const _background = 'écoute';

  @override
  Preferences build() {
    final store = ref.watch(localStoreProvider).value;
    return Preferences(
      sounds: store?.setting(_sounds) != 'non',
      // Un choix fait avant l'écran sombre automatique reste valable.
      dark: switch (store?.setting(_dark)) {
        'oui' => DarkMode.on,
        'non' => DarkMode.off,
        _ => DarkMode.system,
      },
      menuBar: store?.setting(_menuBar) != 'non',
      background: store?.setting(_background) != 'non',
    );
  }

  Future<void> setSounds(bool value) async {
    state = state.copyWith(sounds: value);
    await _save(_sounds, value);
  }

  Future<void> setDark(DarkMode mode) async {
    state = state.copyWith(dark: mode);
    (await ref.read(localStoreProvider.future))
        .saveSetting(_dark, switch (mode) {
          DarkMode.on => 'oui',
          DarkMode.off => 'non',
          DarkMode.system => 'auto',
        });
  }

  Future<void> setBackground(bool value) async {
    state = state.copyWith(background: value);
    await _save(_background, value);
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
