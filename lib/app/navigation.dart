import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/sounds.dart';
import '../features/groups/group_share_state.dart';
import '../features/transfers/transfers_state.dart';
import 'destinations.dart';

/// À chaque ouverture d'une section : son propre son, et le dernier résultat
/// laisse la place à la liste des partages.
void announceSection(WidgetRef ref, AppDestination destination) {
  if (ref.read(groupShareProvider)?.isOver ?? false) {
    unawaited(ref.read(groupShareActionsProvider).close());
  }
  ref.read(playSoundProvider)(switch (destination) {
    AppDestination.send => KatchiSound.send,
    AppDestination.receive => KatchiSound.receive,
    _ => KatchiSound.tap,
  });
  ref.read(seenResultProvider.notifier).dismiss();
}

void openSection(
  BuildContext context,
  WidgetRef ref,
  AppDestination destination,
) {
  announceSection(ref, destination);
  context.go(destination.path);
}
