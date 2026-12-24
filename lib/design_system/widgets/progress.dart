import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../colors.dart';
import 'katchi_card.dart';

/// Anneau de progression des maquettes mobiles.
class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.value, required this.label});

  final double value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      value: formatPercent(value),
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: 176,
        child: CustomPaint(
          painter: _RingPainter(value),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: FittedBox(
                child: Text(
                  formatPercent(value),
                  style: Theme.of(context).textTheme.headlineMedium
                      ?.copyWith(fontSize: 38),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.value);

  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 13.0;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(rect, paint..color = const Color(0x260755D9));
    if (value > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        value * 2 * math.pi,
        false,
        paint..color = KatchiColors.blue,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) => oldDelegate.value != value;
}

class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.value, required this.label});

  final double value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return LinearProgressIndicator(
      value: value,
      semanticsLabel: label,
      semanticsValue: '${(value * 100).floor()}',
    );
  }
}

/// Mesure d'un transfert : vitesse, temps restant, nombre de fichiers.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    this.color = KatchiColors.blue,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return MergeSemantics(
      child: KatchiCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: textTheme.titleSmall),
                  Text(
                    label,
                    style: textTheme.labelMedium?.copyWith(
                      color: KatchiColors.nightMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
