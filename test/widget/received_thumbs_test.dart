import 'dart:io';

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
}
