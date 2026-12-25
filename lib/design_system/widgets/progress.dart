import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../colors.dart';
import '../palette.dart';
import 'katchi_icon.dart';
import 'tchi.dart';

/// Avancement d'un transfert : la barre se remplit et Tchi avance avec elle,
/// de l'appareil qui envoie vers celui qui reçoit.
class TransferTrack extends StatefulWidget {
  const TransferTrack({
    super.key,
    required this.value,
    required this.amount,
    required this.pose,
    required this.moving,
    required this.color,
    required this.from,
    required this.to,
  });

  final double value;

  /// Par exemple « 135 Mo sur 252 Mo ».
  final String amount;
  final TchiPose pose;

  /// Faux en pause : la barre devient grise et ne brille plus.
  final bool moving;
  final Color color;
  final (KatchiIcon, String) from;
  final (KatchiIcon, String) to;

  @override
  State<TransferTrack> createState() => _TransferTrackState();
}

class _TransferTrackState extends State<TransferTrack>
    with SingleTickerProviderStateMixin {
  late final _shine = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  static const _bird = 108.0;
  static const _bar = 16.0;

  void _follow() {
    final run = widget.moving && !MediaQuery.disableAnimationsOf(context);
    if (run && !_shine.isAnimating) {
      _shine.repeat();
    } else if (!run && _shine.isAnimating) {
      _shine.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(TransferTrack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _follow();
  }

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final palette = context.palette;
    final percent = formatPercent(widget.value);
    final number = percent.substring(0, percent.length - 2);
    final flying = widget.pose == TchiPose.fly;
    return Column(
      children: [
        ExcludeSemantics(
          child: Text.rich(
            TextSpan(
              text: number,
              children: [
                TextSpan(
                  text: '\u00A0%',
                  style: textTheme.titleLarge?.copyWith(fontSize: 20),
                ),
              ],
            ),
            style: textTheme.headlineMedium?.copyWith(
              fontSize: 42,
              height: 1.1,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        Text(
          widget.amount,
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium?.copyWith(color: palette.soft),
        ),
        const SizedBox(height: 10),
        Semantics(
          label: 'Progression totale',
          value: percent,
          excludeSemantics: true,
          child: LayoutBuilder(
            builder: (context, box) => TweenAnimationBuilder<double>(
              tween: Tween(end: widget.value),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 260),
              builder: (context, value, _) {
                final width = box.maxWidth;
                final x = (value * width).clamp(
                  _bird * 0.4,
                  width - _bird * 0.4,
                );
                return SizedBox(
                  height: _bird + (flying ? 14 : 0) + 10,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: _bar,
                        child: AnimatedBuilder(
                          animation: _shine,
                          builder: (context, _) => CustomPaint(
                            painter: _BarPainter(
                              value: value,
                              track: palette.track,
                              color: widget.moving
                                  ? widget.color
                                  : const Color(0xFF8EA1CC),
                              shine: widget.moving ? _shine.value : null,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: x - _bird / 2,
                        bottom: flying ? _bar + 2 : _bar - 8,
                        child: Tchi(pose: widget.pose, size: _bird),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _End(widget.from)),
            const SizedBox(width: 12),
            Expanded(child: _End(widget.to, last: true)),
          ],
        ),
      ],
    );
  }
}

class _End extends StatelessWidget {
  const _End(this.end, {this.last = false});

  final (KatchiIcon, String) end;
  final bool last;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: last ? MainAxisAlignment.end : MainAxisAlignment.start,
    children: [
      DrawnIcon(end.$1, size: 18),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          end.$2,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(fontSize: 13),
        ),
      ),
    ],
  );
}

class _BarPainter extends CustomPainter {
  const _BarPainter({
    required this.value,
    required this.track,
    required this.color,
    required this.shine,
  });

  final double value;
  final Color track;
  final Color color;

  /// Position du reflet, nulle à l'arrêt.
  final double? shine;

  @override
  void paint(Canvas canvas, Size size) {
    final round = Radius.circular(size.height / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, round),
      Paint()..color = track,
    );
    if (value <= 0) return;
    final done = Rect.fromLTWH(
      0,
      0,
      (size.width * value).clamp(size.height, size.width),
      size.height,
    );
    final shape = RRect.fromRectAndRadius(done, round);
    canvas.drawRRect(shape, Paint()..color = color);
    if (shine case final shine?) {
      canvas
        ..save()
        ..clipRRect(shape);
      const step = 120.0;
      final paint = Paint()..color = KatchiColors.white.withValues(alpha: 0.28);
      for (var x = -step + shine * step; x < done.width; x += step) {
        canvas.drawPath(
          Path()
            ..moveTo(x + 12, 0)
            ..lineTo(x + 26, 0)
            ..lineTo(x + 18, size.height)
            ..lineTo(x + 4, size.height)
            ..close(),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.value != value ||
      old.shine != shine ||
      old.color != color ||
      old.track != track;
}

/// Barre d'un fichier.
class ProgressBar extends StatelessWidget {
  const ProgressBar({
    super.key,
    required this.value,
    required this.label,
    required this.color,
  });

  final double value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
    value: value,
    minHeight: 5,
    color: color,
    backgroundColor: context.palette.track,
    borderRadius: const BorderRadius.all(Radius.circular(5)),
    semanticsLabel: label,
    semanticsValue: '${(value * 100).floor()}',
  );
}

/// Mesure d'un transfert : vitesse, temps restant, fichiers.
class Stat extends StatelessWidget {
  const Stat({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: textTheme.bodySmall?.copyWith(color: context.palette.soft),
          ),
          Text(value, style: textTheme.titleMedium),
        ],
      ),
    );
  }
}
