import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/models/file_item.dart';
import 'package:katchi/design_system/design_system.dart';
import 'package:katchi/features/send/file_thumb.dart';
import 'package:katchi/storage/previews.dart';
import 'package:material_ui/material_ui.dart';

import '../../catalogue/samples.dart';
import '../test_app.dart';

class _Previews implements Previews {
  final asked = <String>[];

  @override
  Future<Uint8List?> of(FileItem item) async {
    asked.add(item.name);
    return item.kind == FileKind.pdf
        ? File('assets/tchi/show_fixe.webp').readAsBytesSync()
        : null;
  }
}

void main() {
  setUpAll(loadFonts);

  testWidgets('un PDF montre sa page, une vidéo sans aperçu son icône', (
    tester,
  ) async {
    final previews = _Previews();
    await pumpKatchi(
      tester,
      size: desktop,
      platform: DevicePlatform.windows,
      previews: previews,
      overrides: scenarios.singleWhere((s) => s.id == 'envoi').allOverrides,
    );
    await settle(tester);
    Finder tile(String name) => find.byWidgetPredicate(
      (widget) => widget is FileThumb && widget.item.name == name,
    );
    expect(
      find.descendant(of: tile('Rapport.pdf'), matching: find.byType(Image)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: tile('Vidéo_vacances.mp4').first,
        matching: find.byIcon(KatchiIcons.video),
      ),
      findsOneWidget,
    );
    // Un dossier n'est jamais ouvert, et chaque fichier l'est une seule fois.
    expect(previews.asked.toSet(), hasLength(previews.asked.length));
    expect(previews.asked, isNot(contains('Cours')));
  });

  testWidgets('un fichier proposé garde son icône avant l’accord', (
    tester,
  ) async {
    final previews = _Previews();
    await pumpKatchi(
      tester,
      size: phone,
      previews: previews,
      overrides: scenarios.singleWhere((s) => s.id == 'demande').allOverrides,
    );
    await settle(tester);
    expect(previews.asked, isEmpty);
  });
}
