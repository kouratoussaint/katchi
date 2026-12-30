import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../layout.dart';

/// Colonne qui remplit la hauteur, et ne défile que si la place manque.
class FillOrScroll extends StatelessWidget {
  const FillOrScroll({
    super.key,
    required this.padding,
    required this.children,
  });

  final EdgeInsets padding;

  /// Peut contenir des [Expanded], avec une hauteur minimale.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight),
        child: IntrinsicHeight(
          child: Padding(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Comme [FillOrScroll], avec des boutons toujours visibles en bas.
class WithFooter extends StatelessWidget {
  const WithFooter({super.key, required this.children, required this.footer});

  final List<Widget> children;
  final Widget footer;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: FillOrScroll(
          padding: const EdgeInsets.only(bottom: 10),
          children: children,
        ),
      ),
      BottomPanel(children: [footer]),
      const SizedBox(height: 16),
    ],
  );
}

/// Consignes et boutons sous un visuel qui occupe toute la largeur.
class BottomPanel extends StatelessWidget {
  const BottomPanel({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: context.pageMargin),
    child: Center(
      child: MaxWidth(
        460,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

/// Boutons sous une liste, alignés comme elle : à gauche sur ordinateur, au
/// centre sur téléphone.
class PageFooter extends StatelessWidget {
  const PageFooter({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      context.pageMargin,
      10,
      context.pageMargin,
      12,
    ),
    child: Align(
      alignment: context.isWide ? Alignment.centerRight : Alignment.center,
      heightFactor: 1,
      child: MaxWidth(460, child: child),
    ),
  );
}

/// Largeur maximale, prise en compte aussi pour mesurer la hauteur : sans
/// cela, un texte plus étroit que la page dépasserait.
class MaxWidth extends SingleChildRenderObjectWidget {
  const MaxWidth(this.width, {super.key, required Widget super.child});

  final double width;

  @override
  RenderConstrainedBox createRenderObject(BuildContext context) =>
      _RenderMaxWidth(width);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderConstrainedBox renderObject,
  ) => renderObject.additionalConstraints = BoxConstraints(maxWidth: width);
}

class _RenderMaxWidth extends RenderConstrainedBox {
  _RenderMaxWidth(double width)
    : super(additionalConstraints: BoxConstraints(maxWidth: width));

  double _clamp(double width) => min(width, additionalConstraints.maxWidth);

  @override
  double computeMinIntrinsicHeight(double width) =>
      super.computeMinIntrinsicHeight(_clamp(width));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      super.computeMaxIntrinsicHeight(_clamp(width));
}
