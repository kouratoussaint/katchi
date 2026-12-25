import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/models/file_item.dart';
import 'package:katchi/core/models/transfer.dart';
import 'package:katchi/core/sounds.dart';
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
      final sounds = FakeSounds();
      await pumpKatchi(
        tester,
        size: size,
        platform: platform,
        overrides: [transferControllerProvider.overrideWith(() => controller)],
        sounds: sounds,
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
      expect(find.text('Mac vous envoie 1\u00A0élément'), findsOneWidget);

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
      expect(find.text('Mac vous envoie 1\u00A0élément'), findsNothing);
      expect(find.text('Réception de Mac'), findsOneWidget);
      expect(find.text('Pause'), findsOneWidget);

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
      expect(find.text('Tout est arrivé\u00A0!'), findsOneWidget);
      expect(find.textContaining('Téléchargements/KATCHI'), findsOneWidget);

      expect(sounds.played, [
        KatchiSound.request,
        KatchiSound.receive,
        KatchiSound.done,
      ]);

      // Une fois vu, il laisse la place à la liste.
      await tester.tap(find.text('Transferts').first);
      await settle(tester);
      expect(find.text('Tout est arrivé\u00A0!'), findsNothing);

      // Un deuxième transfert reprend la place du résultat.
      controller.show(TransfersState(active: active));
      await settle(tester);
      expect(find.text('Réception de Mac'), findsOneWidget);
    });
  }
}
