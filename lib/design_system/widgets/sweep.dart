import 'package:material_ui/material_ui.dart';

/// Changement d'écran de KATCHI : le nouvel écran entre derrière un bord
/// penché, comme les lettres du logo.
class SweepClipper extends CustomClipper<Path> {
  const SweepClipper(this.progress, {this.forward = true});

  final double progress;
  final bool forward;

  @override
  Path getClip(Size size) {
    final slant = size.width * 0.22;
    final span = size.width + slant;
    final edge = forward ? span * (1 - progress) : span * progress;
    // Bord allant de (edge, haut) à (edge - slant, bas).
    return forward
        ? (Path()
            ..moveTo(edge, 0)
            ..lineTo(size.width + slant, 0)
            ..lineTo(size.width + slant, size.height)
            ..lineTo(edge - slant, size.height)
            ..close())
        : (Path()
            ..moveTo(0, 0)
            ..lineTo(edge, 0)
            ..lineTo(edge - slant, size.height)
            ..lineTo(0, size.height)
            ..close());
  }

  @override
  bool shouldReclip(SweepClipper old) =>
      old.progress != progress || old.forward != forward;
}

/// Sections de la navigation, avec le balayage entre deux. Chacune garde son
/// état.
class SweepSwitcher extends StatefulWidget {
  const SweepSwitcher({super.key, required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<SweepSwitcher> createState() => _SweepSwitcherState();
}

class _SweepSwitcherState extends State<SweepSwitcher>
    with SingleTickerProviderStateMixin {
  late final _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: 1,
  );
  late int _previous = widget.index;

  @override
  void didUpdateWidget(SweepSwitcher old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    _previous = old.index;
    if (MediaQuery.disableAnimationsOf(context)) {
      _sweep.value = 1;
    } else {
      _sweep.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _sweep,
    builder: (context, _) {
      final running = _sweep.value < 1;
      final t = Curves.easeInOutCubic.transform(_sweep.value);
      final forward = widget.index >= _previous;
      // L'écran qui entre passe au-dessus, sans changer d'identité.
      final order = [
        for (var i = 0; i < widget.children.length; i++)
          if (i != widget.index) i,
        widget.index,
      ];
      return Stack(
        fit: StackFit.expand,
        children: [
          for (final i in order)
            KeyedSubtree(
              key: ValueKey(i),
              child: Offstage(
                offstage: i != widget.index && !(running && i == _previous),
                child: TickerMode(
                  enabled: i == widget.index,
                  child: ClipPath(
                    clipper: running && i == widget.index
                        ? SweepClipper(t, forward: forward)
                        : null,
                    clipBehavior: running && i == widget.index
                        ? Clip.antiAlias
                        : Clip.none,
                    child: widget.children[i],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
