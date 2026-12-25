import 'package:material_ui/material_ui.dart';

/// Fait voler une copie de [child] depuis le fichier touché jusqu'à la pile.
void flyTo(BuildContext from, GlobalKey target, {required Widget child}) {
  if (MediaQuery.disableAnimationsOf(from)) return;
  final overlay = Overlay.maybeOf(from);
  final start = from.findRenderObject();
  final end = target.currentContext?.findRenderObject();
  final frame = overlay?.context.findRenderObject();
  if (overlay == null ||
      start is! RenderBox ||
      end is! RenderBox ||
      frame is! RenderBox) {
    return;
  }
  final a = start.localToGlobal(
    start.size.center(Offset.zero),
    ancestor: frame,
  );
  final b = end.localToGlobal(end.size.center(Offset.zero), ancestor: frame);
  final theme = Theme.of(from);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Theme(
      data: theme,
      child: _Flight(from: a, to: b, onEnd: () => entry.remove(), child: child),
    ),
  );
  overlay.insert(entry);
}

class _Flight extends StatelessWidget {
  const _Flight({
    required this.from,
    required this.to,
    required this.onEnd,
    required this.child,
  });

  final Offset from;
  final Offset to;
  final VoidCallback onEnd;
  final Widget child;

  static const _size = 64.0;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeIn,
        onEnd: onEnd,
        builder: (_, t, child) {
          final top = (from.dy < to.dy ? from.dy : to.dy) - 70;
          final middle = Offset((from.dx + to.dx) / 2 + 30, top);
          final spot = Offset.lerp(
            Offset.lerp(from, middle, t),
            Offset.lerp(middle, to, t),
            t,
          )!;
          return Stack(
            children: [
              Positioned(
                left: spot.dx - _size / 2,
                top: spot.dy - _size / 2,
                child: Transform.rotate(
                  angle: -0.25 * t,
                  child: Transform.scale(scale: 1.25 - 0.6 * t, child: child),
                ),
              ),
            ],
          );
        },
        child: Container(
          width: _size,
          height: _size,
          clipBehavior: Clip.antiAlias,
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: Colors.white, width: 3),
          ),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(17)),
          child: child,
        ),
      ),
    ),
  );
}
