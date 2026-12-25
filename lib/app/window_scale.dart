import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Sur ordinateur, agrandit ou réduit toute l'interface avec la fenêtre :
/// textes, icônes, boutons et marges gardent leurs proportions.
///
/// L'interface dispose toujours d'au moins [designSize]. Tout ce qui tient à
/// cette taille tient donc à toutes les autres. La place gagnée dans une seule
/// direction profite au contenu, qui occupe toute la largeur.
class WindowScale extends StatelessWidget {
  const WindowScale({super.key, required this.child});

  /// Zone utile de la fenêtre au démarrage. Même valeur dans
  /// macos/Runner/MainFlutterWindow.swift et windows/runner/main.cpp.
  static const designSize = Size(1120, 740);
  static const _min = 0.8;
  static const _max = 1.7;

  static double factorFor(Size window) => math
      .min(window.width / designSize.width, window.height / designSize.height)
      .clamp(_min, _max);

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final media = MediaQuery.of(context);
      final window = constraints.biggest;
      final factor = factorFor(window);
      final size = window / factor;
      // Même arbre à toutes les tailles, pour ne pas perdre l'état des écrans.
      return MediaQuery(
        data: media.copyWith(
          size: size,
          devicePixelRatio: media.devicePixelRatio * factor,
          padding: media.padding / factor,
          viewPadding: media.viewPadding / factor,
          viewInsets: media.viewInsets / factor,
        ),
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox.fromSize(size: size, child: child),
        ),
      );
    },
  );
}
