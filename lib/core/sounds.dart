import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'preferences.dart';

/// Sons de KATCHI, construits autour de deux notes.
enum KatchiSound {
  tap('toucher'),
  pick1('choisir_1'),
  pick2('choisir_2'),
  pick3('choisir_3'),
  pick4('choisir_4'),
  pick5('choisir_5'),
  unpick('retirer'),
  send('envoyer'),
  receive('recevoir'),
  found('trouve'),
  request('demande'),
  pause('pause'),
  no('non'),
  done('arrive'),
  tchi('tchi'),
  tchiLaugh('tchi_rit');

  const KatchiSound(this.file);

  final String file;

  /// Monte d'une note à chaque fichier choisi.
  static KatchiSound pick(int count) =>
      values[pick1.index + (count - 1).clamp(0, 4)];
}

abstract interface class SoundPlayer {
  void play(KatchiSound sound);
}

class SystemSoundPlayer implements SoundPlayer {
  final _players = <KatchiSound, AudioPlayer>{};
  Future<void>? _ready;

  /// Discret : ne coupe pas la musique et se tait en mode silencieux.
  static Future<void> _prepare() => AudioPlayer.global.setAudioContext(
    AudioContextConfig(
      respectSilence: true,
      focus: AudioContextConfigFocus.mixWithOthers,
    ).build(),
  );

  @override
  void play(KatchiSound sound) => unawaited(_play(sound));

  Future<void> _play(KatchiSound sound) async {
    try {
      await (_ready ??= _prepare());
      final player = _players[sound] ??= AudioPlayer(
        playerId: 'katchi-${sound.name}',
        // Suivre la position redessinerait l'écran sans fin, pour rien.
      )..positionUpdater = null;
      await player.stop();
      await player.play(
        AssetSource('sons/${sound.file}.wav'),
        mode: defaultTargetPlatform == TargetPlatform.android
            ? PlayerMode.lowLatency
            : PlayerMode.mediaPlayer,
      );
    } on Object {
      // Un son manqué ne doit jamais gêner un transfert.
    }
  }
}

final soundPlayerProvider = Provider<SoundPlayer>((ref) => SystemSoundPlayer());

/// Joue un son, sauf si la personne les a coupés.
final playSoundProvider = Provider<ValueChanged<KatchiSound>>((ref) {
  final player = ref.watch(soundPlayerProvider);
  return (sound) {
    if (ref.read(preferencesProvider).sounds) player.play(sound);
  };
});
