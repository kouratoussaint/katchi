import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/navigation.dart';
import '../../app/router.dart';
import '../../core/models/file_item.dart';
import '../../core/models/transfer.dart';
import '../../core/services.dart';
import '../../design_system/design_system.dart';
import 'received_file_state.dart';

/// Ouvre un élément reçu. Une application d'Android mène à son installation.
Future<void> openReceived(
  BuildContext context,
  WidgetRef ref,
  SharedItem item,
) async {
  if (item.kind == FileKind.app && ref.read(appLibraryProvider) != null) {
    return context.go(AppRoutes.receivedApps);
  }
  final problem = await ref.read(receivedFileActionsProvider).open(item.place!);
  if (problem != null && context.mounted) showNotice(context, problem);
}

/// Met un élément reçu dans la sacoche, puis la montre.
Future<void> forwardReceived(
  BuildContext context,
  WidgetRef ref,
  SharedItem item,
) async {
  final problem = await ref
      .read(receivedFileActionsProvider)
      .forward(item.place!);
  if (!context.mounted) return;
  if (problem != null) {
    showNotice(context, problem);
    return;
  }
  announceSection(ref, AppDestination.send);
  context.go(AppRoutes.bag);
}
