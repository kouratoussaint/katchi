import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/file_item.dart';
import 'package:katchi/core/models/transfer.dart';
import 'package:katchi/design_system/design_system.dart';
import 'package:katchi/features/transfers/received_file_state.dart';
import 'package:katchi/features/transfers/received_thumbs.dart';
import 'package:material_ui/material_ui.dart';

import '../../catalogue/samples.dart';
import '../test_app.dart';

void main() {
  setUpAll(loadFonts);

  SharedItem item(String name, FileKind kind) =>
      SharedItem(name: name, kind: kind, bytes: 10, place: name);

  Future<List<String>> show(WidgetTester tester, List<SharedItem> items) async {
    final opened = <String>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          receivedSourceProvider.overrideWith(
            (_, item) => item.place == 'photo.webp'
                ? 'assets/icones/photo_clair.webp'
                : null,
          ),
          receivedFileActionsProvider.overrideWithValue(
            ReceivedFileActions(
              open: (place) async {
                opened.add(place);
                return null;
              },
              forward: (_) async => null,
            ),
          ),
        ],
        child: MaterialApp(
          theme: buildKatchiTheme(KatchiPalette.receive),
          home: Scaffold(body: ReceivedThumbs(items)),
        ),
      ),
    );
    await settle(tester);
    return opened;
  }

  testWidgets('les images devant, et le reste compté', (tester) async {
    final opened = await show(tester, [
      item('a.pdf', FileKind.document),
      item('b.pdf', FileKind.document),
      item('c.pdf', FileKind.document),
      item('d.pdf', FileKind.document),
      item('photo.webp', FileKind.image),
    ]);
    expect(find.text('+2'), findsOneWidget);
    final photo = tester.widget<Image>(
      find
          .descendant(
            of: find.bySemanticsLabel('Ouvrir photo.webp'),
            matching: find.byType(Image),
          )
          .first,
    );
    // Le vrai fichier reçu, pas une icône.
    final provider = (photo.image as ResizeImage).imageProvider as FileImage;
    expect(provider.file.path, File('assets/icones/photo_clair.webp').path);
    await tester.tap(find.bySemanticsLabel('Ouvrir photo.webp'));
    expect(opened, ['photo.webp']);
  });

  testWidgets('quatre fichiers se montrent tous', (tester) async {
    await show(tester, [
      for (final name in ['a', 'b', 'c', 'd'])
        item('$name.pdf', FileKind.document),
    ]);
    expect(find.textContaining('+'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('^Ouvrir ')), findsNWidgets(4));
  });

  testWidgets('fin d’une réception : ce qui est arrivé se voit', (
    tester,
  ) async {
    for (final (id, count) in [('termine', 1), ('echec', 0)]) {
      final scenario = scenarios.firstWhere((s) => s.id == id);
      await pumpKatchi(
        tester,
        size: const Size(360, 640),
        overrides: scenario.allOverrides,
      );
      expect(find.byType(ReceivedThumbs), findsNWidgets(count), reason: id);
      if (count == 1) {
        expect(
          tester.getBottomLeft(find.text('Retour à l’accueil')).dy,
          lessThan(tester.getTopLeft(find.byType(NavigationBar)).dy),
        );
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('une image démesurée garde son icône', (tester) async {
    await tester.runAsync(() async {
      final folder = await Directory.systemTemp.createTemp('katchi');
      addTearDown(() => folder.delete(recursive: true));
      final small = File('assets/icones/photo_clair.webp');
      expect(await isLightImage(small, await small.length()), isTrue);
      expect(await isLightImage(small, 41000000), isFalse);

      // PNG de quelques octets qui annonce 50 000 × 50 000 points.
      final header = ByteData(13)
        ..setUint32(0, 50000)
        ..setUint32(4, 50000)
        ..setUint8(8, 8)
        ..setUint8(9, 2);
      List<int> chunk(String type, List<int> data) {
        final body = [...type.codeUnits, ...data];
        final size = ByteData(4)..setUint32(0, data.length);
        final sum = ByteData(4)..setUint32(0, _crc(body));
        return [
          ...size.buffer.asUint8List(),
          ...body,
          ...sum.buffer.asUint8List(),
        ];
      }

      final huge = File('${folder.path}/geante.png');
      await huge.writeAsBytes([
        ...[137, 80, 78, 71, 13, 10, 26, 10],
        ...chunk('IHDR', header.buffer.asUint8List()),
        ...chunk('IDAT', zlib.encode([0, 0, 0, 0])),
        ...chunk('IEND', const []),
      ]);
      expect(await isLightImage(huge, await huge.length()), isFalse);
    });
    // Les images du test précédent finissent de se lire ici.
    await tester.pump(const Duration(seconds: 1));
  });
}

int _crc(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      crc = crc & 1 == 1 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}
