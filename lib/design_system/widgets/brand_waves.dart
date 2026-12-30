import 'package:material_ui/material_ui.dart';

import '../palette.dart';

/// Vagues douces dans un coin de l'écran, tirées du logo.
enum PageWaves {
  /// En haut à droite, derrière Tchi.
  top,

  /// En bas à droite.
  bottom,
}

class BrandWaves extends StatelessWidget {
  const BrandWaves(this.waves, {super.key});

  final PageWaves waves;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      painter: _WavesPainter(waves, dark: context.palette.dark),
      child: const SizedBox.expand(),
    ),
  );
}

class _WavesPainter extends CustomPainter {
  const _WavesPainter(this.waves, {required this.dark});

  final PageWaves waves;
  final bool dark;

  static const _blue = Color(0xFF7FB0FF);
  static const _orange = Color(0xFFFF9A2B);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    void wave(Color color, double strength, double fade, Path path) {
      final bounds = path.getBounds();
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [
              color.withValues(alpha: strength * (dark ? 0.55 : 1)),
              color.withValues(alpha: fade * (dark ? 0.4 : 1)),
            ],
          ).createShader(bounds),
      );
    }

    if (waves == PageWaves.top) {
      final reach = (w * 0.62).clamp(220.0, 620.0);
      final low = (size.height * 0.3).clamp(150.0, 230.0);
      wave(
        _blue,
        0.34,
        0,
        Path()
          ..moveTo(w - reach, low)
          ..cubicTo(
            w - reach * 0.7,
            low * 0.55,
            w - reach * 0.42,
            low * 0.8,
            w,
            low * 0.62,
          )
          ..lineTo(w, low)
          ..close(),
      );
      wave(
        _orange,
        0.6,
        0.04,
        Path()
          ..moveTo(w - reach * 0.42, low)
          ..cubicTo(
            w - reach * 0.26,
            low * 0.9,
            w - reach * 0.18,
            low * 0.5,
            w,
            low * 0.4,
          )
          ..lineTo(w, low)
          ..close(),
      );
      return;
    }
    final h = size.height;
    final reach = (w * 0.4).clamp(150.0, 420.0);
    wave(
      _orange,
      0.28,
      0.1,
      Path()
        ..moveTo(w - reach * 1.5, h)
        ..cubicTo(w - reach * 0.9, h - 30, w - reach * 0.6, h - 190, w, h - 230)
        ..lineTo(w, h)
        ..close(),
    );
    wave(
      _orange,
      0.8,
      0.5,
      Path()
        ..moveTo(w - reach, h)
        ..cubicTo(
          w - reach * 0.62,
          h - 26,
          w - reach * 0.4,
          h - 120,
          w,
          h - 136,
        )
        ..lineTo(w, h)
        ..close(),
    );
  }

  @override
  bool shouldRepaint(_WavesPainter old) =>
      old.waves != waves || old.dark != dark;
}
