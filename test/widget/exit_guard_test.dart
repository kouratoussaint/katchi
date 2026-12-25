import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/models/file_item.dart';
import 'package:katchi/core/models/transfer.dart';
import 'package:katchi/features/transfers/transfers_state.dart';

import '../test_app.dart';

void main() {
  setUpAll(loadFonts);

  Future<AppExitResponse> requestExit() =>
      WidgetsBinding.instance.handleRequestAppExit();

  testWidgets('sans transfert, KATCHI se ferme sans question', (tester) async {
    await pumpKatchi(tester, size: desktop, platform: DevicePlatform.windows);
    expect(await requestExit(), AppExitResponse.exit);
  });

  testWidgets('pendant un transfert, une confirmation est demandée', (
    tester,
  ) async {
    await pumpKatchi(
      tester,
      size: desktop,
      platform: DevicePlatform.windows,
      overrides: [
        activeTransferProvider.overrideWithValue(
          ActiveTransfer(
            direction: TransferDirection.send,
            peer: const Device(
              id: 'x',
              name: 'Mac',
              platform: DevicePlatform.macos,
            ),
            status: TransferStatus.running,
            items: [FileItem.file(id: 'a', name: 'a.pdf', bytes: 10)],
            transferredBytes: 5,
            totalBytes: 10,
          ),
        ),
      ],
    );
    for (final (button, expected) in [
      ('Continuer', AppExitResponse.cancel),
      ('Arrêter et quitter', AppExitResponse.exit),
    ]) {
      final answer = requestExit();
      await settle(tester);
      expect(find.text('Quitter pendant le partage\u00A0?'), findsOneWidget);
      await tester.tap(find.text(button));
      await settle(tester);
      expect(await answer, expected);
    }
  });
}
