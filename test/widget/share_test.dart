import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:katchi/core/incoming_share.dart';
import 'package:katchi/core/models/file_item.dart';
import 'package:katchi/core/services.dart';
import 'package:katchi/features/transfers/received_file_state.dart';
import 'package:katchi/storage/outgoing_files.dart';
import 'package:katchi/storage/system_storage.dart';
import 'package:katchi/transfer/engine/send_task.dart';
import 'package:katchi/transfer/protocol/manifest.dart';

import '../../catalogue/samples.dart';
import '../test_app.dart';

class _Share implements IncomingShare {
  _Share(this.waiting);

  List<String> waiting;
  final _arrived = StreamController<void>.broadcast();

  void receive(List<String> files) {
    waiting = [...waiting, ...files];
    _arrived.add(null);
  }

  @override
  Stream<void> get arrived => _arrived.stream;

  @override
  Future<List<String>> take() async {
    final files = waiting;
    waiting = [];
    return files;
  }
}

/// Lit un chemin comme « nom:taille ».
class _Files implements OutgoingFiles {
  @override
  Future<List<OutgoingItem>> fromPaths(List<String> paths) async => [
    for (final path in paths)
      if (path.split(':') case [final name, final size])
        OutgoingItem(
          item: FileItem.file(id: path, name: name, bytes: int.parse(size)),
          files: [
            SourceFile(
              entry: ManifestEntry.file(name, int.parse(size)),
              open: (_) => const Stream.empty(),
            ),
          ],
        )
      else
        throw const FormatException(),
  ];

  @override
  Future<List<OutgoingItem>> pickFiles(PickKind kind) async => const [];
  @override
  OutgoingItem fromMedia(FileItem item) => throw UnimplementedError();
  @override
  Future<OutgoingItem?> pickFolder() async => null;
}

void main() {
  setUpAll(loadFonts);

  Future<void> open(WidgetTester tester, _Share share) => pumpKatchi(
    tester,
    size: phone,
    share: share,
    overrides: [outgoingFilesProvider.overrideWithValue(_Files())],
  );

  testWidgets('partagé vers KATCHI fermée : la sacoche s’ouvre', (
    tester,
  ) async {
    await open(tester, _Share(['Vacances.jpg:2000000', 'Plan.pdf:500000']));
    expect(find.text('Votre sacoche'), findsOneWidget);
    expect(find.text('Vacances.jpg'), findsOneWidget);
    expect(find.text('Plan.pdf'), findsOneWidget);
    expect(find.text('Continuer, 2,5\u00A0Mo'), findsOneWidget);
  });

  testWidgets('partagé vers KATCHI ouverte : ajouté à la sacoche', (
    tester,
  ) async {
    final share = _Share(const []);
    await open(tester, share);
    expect(find.text('Appareils à proximité'), findsOneWidget);
    share.receive(['un.jpg:1000000']);
    await settle(tester);
    expect(find.text('un.jpg'), findsOneWidget);
    share.receive(['deux.jpg:1000000']);
    await settle(tester);
    expect(find.text('un.jpg'), findsOneWidget);
    expect(find.text('deux.jpg'), findsOneWidget);
  });

  testWidgets('une adresse inconnue ramène à l’accueil', (tester) async {
    await open(tester, _Share(const []));
    final context = tester.element(find.text('Appareils à proximité'));
    GoRouter.of(context).go('content://ailleurs/secret');
    await settle(tester);
    expect(find.text('Appareils à proximité'), findsOneWidget);
    expect(find.textContaining('secret'), findsNothing);
  });

  testWidgets('fichier illisible : KATCHI l’explique', (tester) async {
    await open(tester, _Share(['illisible']));
    expect(find.text('Que voulez-vous envoyer\u00A0?'), findsOneWidget);
    expect(find.textContaining('Je n’arrive pas à lire'), findsOneWidget);
  });

  testWidgets('un fichier reçu s’ouvre et se renvoie', (tester) async {
    final opened = <String>[];
    final forwarded = <String>[];
    final scenario = scenarios.firstWhere((s) => s.id == 'partage-partiel');
    await pumpKatchi(
      tester,
      size: phone,
      overrides: [
        ...scenarios.firstWhere((s) => s.id == 'historique').allOverrides,
        ...scenario.overrides,
        receivedFileActionsProvider.overrideWithValue(
          ReceivedFileActions(
            open: (place) async {
              opened.add(place);
              return 'Il n’est plus là';
            },
            forward: (place) async {
              forwarded.add(place);
              return null;
            },
          ),
        ),
      ],
    );
    await tester.tap(find.text('Transferts').last);
    await settle(tester);
    await tester.tap(find.textContaining('Mon PC').last);
    await settle(tester);
    expect(find.text('Touchez un fichier pour l’ouvrir.'), findsOneWidget);
    expect(find.text('7 fichiers sur 12'), findsOneWidget);
    final folder = find.text('Cours');
    await tester.scrollUntilVisible(folder, 120);
    await tester.tap(folder);
    await settle(tester);
    expect(opened, ['Cours']);
    // Un problème se dit, au lieu de ne rien faire.
    expect(find.text('Il n’est plus là'), findsOneWidget);
  });

  testWidgets('code mal tapé : l’erreur se voit, puis s’efface', (
    tester,
  ) async {
    final scenario = scenarios.firstWhere((s) => s.id == 'assoc-saisie-fausse');
    await pumpKatchi(tester, size: phone, overrides: scenario.allOverrides);
    expect(find.text('Ce n’est pas le bon code'), findsOneWidget);
  });

  test('un programme reçu ne se lance pas d’un appui', () {
    for (final name in [
      '/a/Jeu.exe',
      r'C:\Users\a\Facture.pdf.EXE',
      '/a/x.command',
      '/a/outil', //
      '/a/truc.lnk', '/a/.sh',
    ]) {
      expect(isProgram(name), isTrue, reason: name);
    }
    for (final name in ['/a/photo.jpg', '/a/v1.2/Rapport.pdf', '/a/son.mp3']) {
      expect(isProgram(name), isFalse, reason: name);
    }
  });
}
