import 'package:material_ui/material_ui.dart';

import '../palette.dart';

/// Entoure un élément lorsqu'il est atteint au clavier.
class FocusRing extends StatefulWidget {
  const FocusRing({super.key, required this.borderRadius, required this.child});

  final BorderRadius borderRadius;
  final Widget child;

  @override
  State<FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<FocusRing> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final visible =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: widget.borderRadius,
          border: visible
              ? Border.all(color: context.palette.ink, width: 3)
              : null,
        ),
        child: widget.child,
      ),
    );
  }
}
