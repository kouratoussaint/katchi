import 'package:material_ui/material_ui.dart';

import '../colors.dart';
import '../layout.dart';
import '../palette.dart';

/// Phrase courte en bas de l'écran, qui disparaît toute seule.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showNotice(
  BuildContext context,
  String text, {
  Duration duration = const Duration(seconds: 4),
}) {
  final palette = context.palette;
  return ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      duration: duration,
      behavior: SnackBarBehavior.floating,
      backgroundColor: palette.dark ? palette.tint : KatchiColors.night,
      shape: const RoundedRectangleBorder(borderRadius: KatchiRadius.small),
      content: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(color: KatchiColors.white),
      ),
    ),
  );
}
