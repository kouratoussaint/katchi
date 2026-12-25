import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design_system/design_system.dart';

/// Tchi accueille, montre quoi faire si l'on hésite, puis s'endort.
class HomeGuide extends StatefulWidget {
  const HomeGuide({super.key, required this.size});

  static const welcome = 'Envoyez et recevez vos fichiers en toute simplicité';

  final double size;

  @override
  State<HomeGuide> createState() => _HomeGuideState();
}

class _HomeGuideState extends State<HomeGuide> {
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

  void _show(int step) {
    _timer?.cancel();
    _step = step;
    final wait = _steps[step].$1;
    if (wait == null || !_visible) return;
    _timer = Timer(wait, () {
      if (mounted) setState(() => _show(step + 1));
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
    final (_, pose, text) = _steps[_step];
    return TchiGuide(
      pose: pose,
      text: text,
      size: widget.size,
      onTouched: () => setState(() => _show(2)),
    );
  }
}
