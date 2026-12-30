/// Catalogue des états de l'interface, pour la revue visuelle.
///
/// Outil de développement, séparé de l'application : les versions livrées
/// partent de `lib/main.dart` et ne contiennent aucune de ces données.
/// Lancer : flutter run -t catalogue/main.dart
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:katchi/app/app.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/services.dart';
import 'package:katchi/design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

import 'samples.dart';

void main() => runApp(const Catalogue());

class Catalogue extends StatefulWidget {
  const Catalogue({super.key});

  @override
  State<Catalogue> createState() => _CatalogueState();
}

class _CatalogueState extends State<Catalogue> {
  // Sur le web, ?etat=<id> ouvre directement un état.
  late Scenario? _current = scenarios
      .where((s) => s.id == Uri.base.queryParameters['etat'])
      .firstOrNull;

  @override
  Widget build(BuildContext context) {
    final current = _current;
    if (current == null) {
      return MaterialApp(
        theme: buildKatchiTheme(),
        home: Scaffold(
          appBar: AppBar(title: const Text('Catalogue KATCHI')),
          body: ListView(
            children: [
              for (final scenario in scenarios)
                ListTile(
                  title: Text(scenario.title),
                  onTap: () => setState(() => _current = scenario),
                ),
            ],
          ),
        ),
      );
    }
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        children: [
          GestureDetector(
            onTap: () => setState(() => _current = null),
            child: Container(
              width: double.infinity,
              color: KatchiColors.night,
              padding: EdgeInsets.only(
                top: MediaQuery.paddingOf(context).top + 6,
                bottom: 6,
              ),
              child: Text(
                'DONNÉES D’EXEMPLE : ${current.title}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: KatchiColors.white,
                ),
              ),
            ),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: ProviderScope(
                key: ValueKey(current.id),
                overrides: [
                  ...current.allOverrides,
                  mediaLibraryProvider.overrideWithValue(current.media),
                  previewsProvider.overrideWithValue(null),
                  appLibraryProvider.overrideWithValue(current.apps),
                  devicePlatformProvider.overrideWithValue(
                    switch (defaultTargetPlatform) {
                      TargetPlatform.android => DevicePlatform.android,
                      TargetPlatform.iOS => DevicePlatform.ios,
                      TargetPlatform.macOS => DevicePlatform.macos,
                      _ => DevicePlatform.windows,
                    },
                  ),
                ],
                child: const KatchiApp(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
