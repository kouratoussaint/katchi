import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/device.dart';
import '../../design_system/design_system.dart';
import '../devices/devices_state.dart';

/// À droite de sa phrase, Tchi accueille, montre quoi faire si l'on hésite, puis s'endort.
class HomeGuide extends ConsumerStatefulWidget {
  const HomeGuide({super.key, required this.size});

  static const welcome = 'Envoyez et recevez vos fichiers en toute simplicité';

  final double size;

  @override
  ConsumerState<HomeGuide> createState() => _HomeGuideState();
}

class _HomeGuideState extends ConsumerState<HomeGuide> {
  static const _steps = [
    (Duration(milliseconds: 5200), TchiPose.wave, HomeGuide.welcome),
    (
      Duration(milliseconds: 4200),
      TchiPose.point,
      'Touchez Envoyer ou Recevoir, je vous accompagne.',
    ),
    (Duration(milliseconds: 9000), TchiPose.idle, HomeGuide.welcome),
    (null, TchiPose.sleep, 'Zzz… Touchez-moi pour me réveiller.'),
  ];

  Timer? _timer;
  int _step = 0;
  bool _visible = false;

  /// Appareil qui vient d'apparaître, annoncé quelques secondes.
  String? _found;

  void _show(int step) {
    _timer?.cancel();
    _found = null;
    _step = step;
    final wait = _steps[step].$1;
    if (wait == null || !_visible) return;
    _timer = Timer(wait, () {
      if (mounted) setState(() => _show(step + 1));
    });
  }

  static Set<Device> _devices(DiscoveryState? state) =>
      state is DiscoveryResults ? {...state.devices} : const {};

  void _announce(DiscoveryState? before, DiscoveryState now) {
    final known = {for (final device in _devices(before)) device.id};
    final fresh = _devices(now)
        .where((device) => !known.contains(device.id))
        .firstOrNull;
    if (fresh == null || !_visible) return;
    _timer?.cancel();
    setState(() => _found = fresh.name);
    _timer = Timer(const Duration(seconds: 7), () {
      if (mounted) setState(() => _show(2));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Il recommence à chaque retour à l'accueil.
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    _show(0);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(discoveryProvider, _announce);
    final (pose, text) = switch (_found) {
      final name? => (
        TchiPose.yes,
        'Voilà $name\u00A0! Touchez-le pour lui envoyer vos fichiers.',
      ),
      null => (_steps[_step].$2, _steps[_step].$3),
    };
    final textTheme = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1, 2);
    return Row(
      children: [
        Expanded(
          child: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 320),
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.centerLeft,
              children: [...previous, ?current],
            ),
            child: Semantics(
              key: ValueKey(text),
              liveRegion: true,
              child: MaxWidth(
                400,
                child: Text(
                  text,
                  style: context.isWide
                      ? textTheme.headlineSmall?.copyWith(height: 1.35)
                      : textTheme.titleMedium?.copyWith(height: 1.4),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Tchi(
          pose: pose,
          size: widget.size / scale,
          onTouched: () => setState(() => _show(2)),
        ),
        if (context.isWide) const SizedBox(width: 56),
      ],
    );
  }
}
