import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/models/file_item.dart';
import 'package:katchi/core/models/transfer.dart';
import 'package:katchi/features/transfers/transfers_state.dart';

import '../test_app.dart';

class _Scripted extends TransferController {
  @override
  TransfersState build() => const TransfersState();

  void show(TransfersState next) => state = next;
}

void main() {
  setUpAll(loadFonts);

  for (final (platform, size) in [
    (DevicePlatform.android, phone),
    (DevicePlatform.macos, desktop),
  ]) {
    testWidgets('demande, transfert et résultat s’affichent seuls : '
        '${platform.label}', (tester) async {
      const peer = Device(id: 'x', name: 'Mac', platform: DevicePlatform.macos);
      final items = [FileItem.file(id: 'a', name: 'a.pdf', bytes: 10)];
      final controller = _Scripted();
      await pumpKatchi(
        tester,
        size: size,
        platform: platform,
        overrides: [transferControllerProvider.overrideWith(() => controller)],
      );
      // Lu une première fois par l'application elle-même.
      ProviderScope.containerOf(tester.element(find.text('Accueil').first))
          .read(transferControllerProvider);

      controller.show(
        TransfersState(
          request: IncomingRequest(id: 'r', sender: peer, items: items),
        ),
      );
      await settle(tester);
      expect(find.text('Mac veut vous envoyer'), findsOneWidget);

      final active = ActiveTransfer(
        direction: TransferDirection.receive,
        peer: peer,
        status: TransferStatus.running,
        items: items,
        transferredBytes: 5,
        totalBytes: 10,
      );
      controller.show(TransfersState(active: active));
      await settle(tester);
      expect(find.text('Transfert depuis : Mac'), findsOneWidget);
      expect(find.text('Pause'), findsNothing, reason: 'Lot 05');

      controller.show(
        TransfersState(
          last: TransferRecord(
            direction: TransferDirection.receive,
            peerName: 'Mac',
            outcome: TransferOutcome.completed,
            fileCount: 1,
            bytes: 10,
            finishedAt: DateTime(2026),
            savedIn: 'Téléchargements/KATCHI',
          ),
        ),
      );
      await settle(tester);
      expect(find.text('Transfert terminé'), findsOneWidget);
      expect(find.textContaining('Téléchargements/KATCHI'), findsOneWidget);

      // Un deuxième transfert ramène à « En cours ».
      controller.show(TransfersState(active: active));
      await settle(tester);
      expect(find.text('Transfert depuis : Mac'), findsOneWidget);
    });
  }
}
