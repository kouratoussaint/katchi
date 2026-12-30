import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/app/window_scale.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

import '../../catalogue/samples.dart';
import '../test_app.dart';

void main() {
  setUpAll(loadFonts);

  const windows = [
    ('départ', WindowScale.designSize),
    ('minimale', Size(896, 592)),
    ('haute', Size(900, 1000)),
    ('MacBook 13 pouces, plein écran', Size(1440, 870)),
    ('Full HD', Size(1920, 1050)),
    ('très large', Size(2560, 1000)),
  ];

  // La galerie n'existe que sur téléphone, et défile par nature.
  const phoneOnly = {
    'photos',
    'photos-sombre',
    'photos-liste',
    'tout',
    'musique',
    'applications',
    'applications-sombre',
  };

  for (final scenario in scenarios) {
    if (phoneOnly.contains(scenario.id)) continue;
    testWidgets('tout est visible sans défiler : ${scenario.title}', (
      tester,
    ) async {
      for (final (name, size) in windows) {
        await pumpKatchi(
          tester,
          size: size,
          platform: DevicePlatform.macos,
          overrides: scenario.allOverrides,
          media: scenario.media,
          apps: scenario.apps,
        );
        expect(tester.takeException(), isNull, reason: name);
        for (final state in tester.stateList<ScrollableState>(
          find.byType(Scrollable),
        )) {
          if (state.position.axis == Axis.horizontal) continue;
          expect(
            state.position.maxScrollExtent,
            0,
            reason: 'fenêtre $name $size',
          );
        }
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('les éléments grandissent avec la fenêtre', (tester) async {
    await pumpKatchi(
      tester,
      size: WindowScale.designSize,
      platform: DevicePlatform.windows,
    );
    Rect card() => tester.getRect(find.byType(ActionCard).first);
    Rect title() => tester.getRect(find.text('Appareils à proximité'));
    final (smallCard, smallTitle) = (card(), title());

    tester.view.physicalSize = WindowScale.designSize * 1.4;
    await settle(tester);
    expect(card().width / smallCard.width, closeTo(1.4, 0.01));
    expect(card().height / smallCard.height, closeTo(1.4, 0.01));
    expect(title().height / smallTitle.height, closeTo(1.4, 0.01));

    // Agrandie en largeur seulement : le contenu occupe la place gagnée.
    tester.view.physicalSize = const Size(1500, 740);
    await settle(tester);
    expect(card().width, greaterThan(smallCard.width + 150));
    expect(card().height, closeTo(smallCard.height, 0.5));
  });

  testWidgets('redimensionner garde l’écran ouvert et ses boutons', (
    tester,
  ) async {
    await pumpKatchi(
      tester,
      size: WindowScale.designSize,
      platform: DevicePlatform.macos,
    );
    await tester.tap(find.text('Recevoir').first);
    await settle(tester);
    for (final (_, size) in windows) {
      tester.view.physicalSize = size;
      await settle(tester);
      expect(find.textContaining('Pas de Wi-Fi ici'), findsOneWidget);
    }
    await tester.tap(find.text('Réessayer'));
    await settle(tester);
    expect(find.textContaining('Pas de Wi-Fi ici'), findsOneWidget);
  });

  test('mêmes dimensions dans le code natif', () {
    final Size(:width, :height) = WindowScale.designSize;
    expect(
      File('macos/Runner/MainFlutterWindow.swift').readAsStringSync(),
      contains('NSSize(width: ${width.round()}, height: ${height.round()})'),
    );
    // Bordures et titre d'une fenêtre Windows : 16 et 39 pixels.
    expect(
      File('windows/runner/main.cpp').readAsStringSync(),
      contains('size(${width.round() + 16}, ${height.round() + 39})'),
    );
  });
}
