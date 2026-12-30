import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/sounds.dart';
import '../palette.dart';

/// Attitudes de Tchi, le pigeon messager. Chacune est une courte animation
/// préparée à partir de son modèle 3D.
enum TchiPose {
  idle,
  wave,
  point,
  show,
  seek,
  hear,
  think,
  wait,
  fly,
  sleep,
  sad,
  cheer,
  offer,
  yes,
}

class Tchi extends ConsumerStatefulWidget {
  const Tchi({
    super.key,
    required this.pose,
    this.size = 112,
    this.playful = true,
    this.onTouched,
  });

  final TchiPose pose;
  final double size;

  /// Vrai s'il répond quand on le touche.
  final bool playful;
  final VoidCallback? onTouched;

  static String asset(TchiPose pose, {required bool still}) =>
      'assets/tchi/${pose.name}${still ? '_fixe' : ''}.webp';

  @override
  ConsumerState<Tchi> createState() => _TchiState();
}

class _TchiState extends ConsumerState<Tchi> {
  Timer? _laughing;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.playful) _load(TchiPose.yes);
  }

  /// Prête d'avance, pour changer d'attitude sans clignoter.
  void _load(TchiPose pose) {
    final still = MediaQuery.disableAnimationsOf(context);
    unawaited(
      precacheImage(
        AssetImage(Tchi.asset(pose, still: still)),
        context,
        onError: (_, _) {},
      ),
    );
  }

  @override
  void dispose() {
    _laughing?.cancel();
    super.dispose();
  }

  void _laugh() {
    widget.onTouched?.call();
    ref.read(playSoundProvider)(KatchiSound.tchiLaugh);
    unawaited(HapticFeedback.lightImpact());
    _laughing?.cancel();
    setState(
      () => _laughing = Timer(const Duration(milliseconds: 1120), () {
        if (mounted) setState(() => _laughing = null);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final pose = _laughing == null ? widget.pose : TchiPose.yes;
    final bird = _Arrival(
      child: Image.asset(
        Tchi.asset(pose, still: still),
        width: widget.size,
        height: widget.size,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      ),
    );
    final sized = SizedBox.square(dimension: widget.size, child: bird);
    if (!widget.playful) return ExcludeSemantics(child: sized);
    return ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _laugh,
        child: sized,
      ),
    );
  }
}

/// Tchi se pose quand un écran s'ouvre.
class _Arrival extends StatelessWidget {
  const _Arrival({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutBack,
      child: child,
      builder: (context, t, child) => Transform.translate(
        offset: Offset(-46 * (1 - t), -30 * (1 - t)),
        child: Transform.scale(scale: 0.6 + 0.4 * t, child: child),
      ),
    );
  }
}

/// Tchi et sa bulle : il dit quoi faire et réagit à ce qui se passe.
class TchiGuide extends StatelessWidget {
  const TchiGuide({
    super.key,
    required this.pose,
    required this.text,
    this.size = 112,
    this.onTouched,
  });

  final TchiPose pose;
  final String text;
  final double size;
  final VoidCallback? onTouched;

  @override
  Widget build(BuildContext context) {
    // Avec un texte très agrandi, la bulle a besoin de toute la place.
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final bird = size / scale.clamp(1, 2);
    return Row(
      children: [
        Tchi(pose: pose, size: bird, onTouched: onTouched),
        const SizedBox(width: 4),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: SpeechBubble(text: text),
          ),
        ),
      ],
    );
  }
}

class SpeechBubble extends StatelessWidget {
  const SpeechBubble({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => ScaleTransition(
        scale: Tween<double>(begin: 0.9, end: 1).animate(animation),
        alignment: Alignment.centerLeft,
        child: FadeTransition(opacity: animation, child: child),
      ),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previous, ?current],
      ),
      child: CustomPaint(
        key: ValueKey(text),
        painter: _BubblePainter(palette.card, palette.line, palette.shadow),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 14, 10),
          child: Semantics(
            liveRegion: true,
            child: Text(
              text,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: palette.ink, height: 1.35),
            ),
          ),
        ),
      ),
    );
  }
}

class _BubblePainter extends CustomPainter {
  const _BubblePainter(this.color, this.line, this.shadow);

  final Color color;
  final Color line;
  final Color shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    final shape = Path.combine(
      PathOperation.union,
      Path()..addRRect(
        RRect.fromLTRBR(
          7,
          0,
          size.width,
          size.height,
          const Radius.circular(16),
        ),
      ),
      Path()
        ..moveTo(9, middle - 8)
        ..quadraticBezierTo(0, middle - 1, 0, middle)
        ..quadraticBezierTo(0, middle + 1, 9, middle + 8)
        ..close(),
    );
    canvas
      ..drawPath(
        shape.shift(const Offset(0, 4)),
        Paint()
          ..color = shadow
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      )
      ..drawPath(shape, Paint()..color = color)
      ..drawPath(
        shape,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke,
      );
  }

  @override
  bool shouldRepaint(_BubblePainter old) =>
      old.color != color || old.line != line || old.shadow != shadow;
}
