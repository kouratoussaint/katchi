import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../layout.dart';
import '../palette.dart';

/// Ondes autour d'un centre. [children] sont placés par leur position, de
/// (-1, -1) en haut à gauche à (1, 1) en bas à droite.
class Radar extends StatefulWidget {
  const Radar({
    super.key,
    required this.center,
    this.children = const [],
    this.active = true,
    this.inward = false,
  });

  /// Places autour du centre, assez écartées pour ne jamais se couvrir.
  static const spots = [
    Alignment(-0.92, -0.9),
    Alignment(0.92, -0.7),
    Alignment(-0.85, 0.95),
    Alignment(0.85, 1),
  ];

  final Widget center;
  final List<(Alignment, Widget)> children;

  /// Faux quand rien n'est réellement cherché ni écouté.
  final bool active;

  /// Vers le centre pour une réception.
  final bool inward;

  @override
  State<Radar> createState() => _RadarState();
}

class _RadarState extends State<Radar> with SingleTickerProviderStateMixin {
  late final _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  );

  void _follow() {
    final run = widget.active && !MediaQuery.disableAnimationsOf(context);
    if (run && !_wave.isAnimating) {
      _wave.repeat();
    } else if (!run && _wave.isAnimating) {
      _wave.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(Radar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _follow();
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          child: AnimatedBuilder(
            animation: _wave,
            builder: (context, _) => CustomPaint(
              painter: _WavePainter(
                widget.inward ? 1 - _wave.value : _wave.value,
                context.palette.icons == 'nuit'
                    ? Colors.white
                    : context.palette.accent,
              ),
            ),
          ),
        ),
        // Positionné, donc sans hauteur imposée : le centre rétrécit au besoin.
        Positioned.fill(child: Center(child: widget.center)),
        // Près des ondes, même dans une fenêtre très large.
        if (widget.children.isNotEmpty)
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, box) => Center(
                child: SizedBox(
                  width: min(box.maxWidth, max(560, box.maxHeight * 1.7)),
                  height: box.maxHeight,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      for (final (place, child) in widget.children)
                        Align(
                          alignment: place,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: context.pageMargin,
                            ),
                            child: _PopIn(key: child.key, child: child),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _PopIn extends StatelessWidget {
  const _PopIn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 480),
      curve: Curves.easeOutBack,
      builder: (_, t, child) => Transform.scale(scale: t, child: child),
      child: child,
    );
  }
}

class _WavePainter extends CustomPainter {
  const _WavePainter(this.phase, this.color);

  final double phase;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final reach = size.height * 0.54;
    for (var i = 0; i < 3; i++) {
      final t = (phase + i / 3) % 1;
      canvas.drawCircle(
        size.center(Offset.zero),
        reach * (0.12 + 0.88 * t),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color.withValues(alpha: 0.75 * (1 - t)),
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.phase != phase || old.color != color;
}
