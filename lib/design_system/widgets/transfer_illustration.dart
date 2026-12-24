import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../colors.dart';

/// Deux appareils reliés par un arc pointillé, comme sur les maquettes.
/// Purement décoratif : ne représente aucune connexion réelle.
class TransferIllustration extends StatelessWidget {
  const TransferIllustration({super.key});

  @override
  Widget build(BuildContext context) {
    return const ExcludeSemantics(
      child: SizedBox(
        width: 240,
        height: 84,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Icon(Icons.smartphone_rounded, size: 52, color: KatchiColors.night),
            Expanded(
              child: SizedBox(
                height: 84,
                child: CustomPaint(painter: _DottedArcPainter()),
              ),
            ),
            Icon(
              Icons.laptop_windows_rounded,
              size: 68,
              color: KatchiColors.night,
            ),
          ],
        ),
      ),
    );
  }
}

class _DottedArcPainter extends CustomPainter {
  const _DottedArcPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = KatchiColors.blue;
    const dots = 11;
    for (var i = 0; i < dots; i++) {
      final t = i / (dots - 1);
      canvas.drawCircle(
        Offset(
          6 + t * (size.width - 12),
          size.height * (0.5 - 0.36 * math.sin(t * math.pi)),
        ),
        2,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DottedArcPainter oldDelegate) => false;
}
