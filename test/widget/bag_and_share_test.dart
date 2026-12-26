import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/menu_bar.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/models/file_item.dart';
import 'package:katchi/core/models/transfer.dart';
import 'package:katchi/features/pairing/pairing_state.dart';
import 'package:katchi/features/send/send_state.dart';
import 'package:katchi/features/transfers/transfers_state.dart';
import 'package:material_ui/material_ui.dart' hide MenuBar;

import '../../catalogue/samples.dart';
import '../test_app.dart';

class _Pairing extends PairingController {
  _Pairing(this.first);

  final PairingState first;
  final typed = <String>[];
  final remembered = <bool>[];

  @override
  PairingState build() => first;

  @override
  void enterCode(String code) => typed.add(code);

  @override
  void remember({required bool value}) => remembered.add(value);
}

class _Bar implements MenuBar {
  final updates = <(bool, bool, String?)>[];
  int shown = 0;
  final _actions = StreamController<MenuBarAction>.broadcast();

  @override
  Stream<MenuBarAction> get actions => _actions.stream;

  @override
  Future<void> showIfHidden() async => shown++;

  @override
  Future<void> update({
    required bool enabled,
    required bool receiving,
    String? transfer,
  }) async => updates.add((enabled, receiving, transfer));
}

class _Transfers extends TransferController {
  @override
  TransfersState build() => const TransfersState();

  void show(TransfersState next) => state = next;
}

void main() {
  setUpAll(loadFonts);

  const peer = Device(id: 'x', name: 'Awa', platform: DevicePlatform.android);

  test('la sélection part rangée par type', () {
    FileItem file(String name) => FileItem.file(id: name, name: name, bytes: 1);
    final items = [
      file('note.pdf'),
      file('b.jpg'),
      file('son.mp3'),
      file('a.jpg'),
      file('film.mp4'),
    ];
    final selection = SendSelection(
      items: items,
      checkedIds: {'note.pdf', 'b.jpg', 'son.mp3', 'a.jpg', 'film.mp4'},
    );
    expect(selection.checked.map((item) => item.name), [
      'b.jpg',
      'a.jpg',
      'film.mp4',
      'son.mp3',
      'note.pdf',
    ]);
  });

  testWidgets('sacoche : retirer un élément', (tester) async {
    final removed = <String>[];
    await pumpKatchi(
      tester,
      size: phone,
      overrides: scenario('sacoche').withSend(
        SendActions(
          add: (_) {},
          toggle: (_) {},
          sendTo: (_) {},
          uncheck: (items) => removed.addAll(items.map((item) => item.name)),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Retirer Projets'));
    expect(removed, ['Projets']);
  });

  testWidgets('le détail s’ouvre depuis l’accueil, et retour y ramène', (
    tester,
  ) async {
    await pumpKatchi(
      tester,
      size: phone,
      overrides: [
        for (final override in scenario('partage-envoye').overrides) override,
        ...scenario('historique').allOverrides,
      ],
    );
    await tester.tap(find.text('Envoyé à Mon PC'));
    await settle(tester);
    expect(find.text('Rapport.pdf'), findsOneWidget);
    expect(find.textContaining('5,6\u00A0Mo, à 14:04'), findsOneWidget);
    expect(find.textContaining('de 14:03 à 14:05'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Rapport.pdf'), findsNothing);
    expect(find.text('Envoyé à Mon PC'), findsWidgets);
  });

  testWidgets('la liste des fichiers s’ouvre dès la fin du partage', (
    tester,
  ) async {
    await pumpKatchi(
      tester,
      size: phone,
      overrides: scenario('termine').allOverrides,
    );
    await tester.tap(find.text('Voir les fichiers'));
    await settle(tester);
    expect(find.text('Détail du partage'), findsOneWidget);
    expect(find.text('IMG_20261220.jpg'), findsOneWidget);
    await tester.tap(find.byTooltip('Retour'));
    await settle(tester);
    expect(find.text('Tout est arrivé\u00A0!'), findsOneWidget);
  });

  testWidgets('code : celui qui reçoit le tape, sans le voir', (tester) async {
    final pairing = _Pairing(const PairingCode(peer: peer));
    await pumpKatchi(
      tester,
      size: phone,
      overrides: [pairingControllerProvider.overrideWith(() => pairing)],
    );
    expect(find.text('Awa veut se relier à vous'), findsOneWidget);
    Finder validate() => find.ancestor(
      of: find.text('Valider'),
      matching: find.bySubtype<FilledButton>(),
    );
    await tester.enterText(find.byType(TextField), '12ab3');
    await tester.pump();
    expect(tester.widget<FilledButton>(validate()).onPressed, isNull);
    await tester.enterText(find.byType(TextField), '482913');
    await tester.pump();
    await tester.tap(find.byType(CheckboxListTile));
    await tester.tap(validate());
    expect(pairing.typed, ['482913']);
    expect(pairing.remembered, [true, false]);
  });

  testWidgets('code : celui qui demande le montre', (tester) async {
    await pumpKatchi(
      tester,
      size: phone,
      overrides: [
        pairingControllerProvider.overrideWith(
          () => _Pairing(const PairingCode(peer: peer, code: '482913')),
        ),
      ],
    );
    expect(find.text('Donnez ce code à Awa'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.bySemanticsLabel('Code 4 8 2 9 1 3'), findsOneWidget);
  });

  testWidgets('Mac : la barre du haut suit et commande KATCHI', (tester) async {
    final bar = _Bar();
    final transfers = _Transfers();
    final added = <SendTab>[];
    await pumpKatchi(
      tester,
      size: desktop,
      platform: DevicePlatform.macos,
      menuBar: bar,
      overrides: [
        transferControllerProvider.overrideWith(() => transfers),
        sendActionsProvider.overrideWithValue(
          SendActions(add: added.add, toggle: (_) {}, sendTo: (_) {}),
        ),
      ],
    );
    expect(bar.updates, [(true, false, null)]);

    bar._actions.add(MenuBarAction.send);
    await settle(tester);
    expect(find.text('Que voulez-vous envoyer\u00A0?'), findsOneWidget);
    expect(added, [SendTab.all]);

    transfers.show(
      TransfersState(
        request: IncomingRequest(
          id: 'r',
          sender: peer,
          items: [FileItem.file(id: 'a', name: 'a.pdf', bytes: 10)],
        ),
      ),
    );
    await settle(tester);
    expect(bar.shown, 1);

    transfers.show(
      TransfersState(
        active: ActiveTransfer(
          direction: TransferDirection.receive,
          peer: peer,
          status: TransferStatus.running,
          items: [FileItem.file(id: 'a', name: 'a.pdf', bytes: 10)],
          transferredBytes: 5,
          totalBytes: 10,
        ),
      ),
    );
    await settle(tester);
    expect(bar.updates.last, (true, false, 'Réception de Awa, 50\u00A0%'));
    transfers.show(const TransfersState());

    bar._actions.add(MenuBarAction.settings);
    await settle(tester);
    await tester.tap(find.text('Rester en haut de l’écran'));
    await settle(tester);
    expect(bar.updates.last, (false, false, null));
  });
}
