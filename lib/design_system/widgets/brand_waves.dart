import 'package:material_ui/material_ui.dart';

import '../colors.dart';

/// Vagues bleue et orange au pied de la barre latérale des maquettes.
class BrandWaves extends StatelessWidget {
  const BrandWaves({super.key});

  @override
  Widget build(BuildContext context) {
    return const ExcludeSemantics(
      child: SizedBox(
        height: 130,
        width: double.infinity,
        child: CustomPaint(painter: _WavesPainter()),
      ),
    );
  }
}

class _WavesPainter extends CustomPainter {
  const _WavesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    void wave(Color color, Path path) =>
        canvas.drawPath(path, Paint()..color = color);

    wave(
      KatchiColors.blue.withValues(alpha: 0.22),
      Path()
        ..moveTo(0, h * 0.72)
        ..cubicTo(w * 0.42, h * 0.66, w * 0.58, h * 0.14, w, 0)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
    );
    wave(
      KatchiColors.blue,
      Path()
        ..moveTo(w * 0.2, h)
        ..cubicTo(w * 0.6, h * 0.84, w * 0.66, h * 0.36, w, h * 0.2)
        ..lineTo(w, h)
        ..close(),
    );
    wave(
      KatchiColors.orange,
      Path()
        ..moveTo(0, h * 0.82)
        ..cubicTo(w * 0.2, h * 0.62, w * 0.42, h * 0.66, w * 0.62, h)
        ..lineTo(0, h)
        ..close(),
    );
  }

  @override
  bool shouldRepaint(_WavesPainter oldDelegate) => false;
}
