import 'package:material_ui/material_ui.dart';

import 'action_buttons.dart';
import 'katchi_sheet.dart';
import 'tchi.dart';

/// Demande confirmation avant une action qui ne peut pas être annulée.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  required String cancelLabel,
}) async {
  final confirmed = await showKatchiSheet<bool>(
    context,
    builder: (context) => SheetContent(
      pose: TchiPose.think,
      title: title,
      message: message,
      children: [
        ButtonPair(
          first: SoftButton(
            label: confirmLabel,
            onPressed: () => Navigator.pop(context, true),
          ),
          second: FilledButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(cancelLabel, textAlign: TextAlign.center),
          ),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
