import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/models/share_group.dart';
import 'package:katchi/core/models/transfer.dart';
import 'package:katchi/core/services.dart';
import 'package:katchi/features/devices/devices_state.dart';
import 'package:katchi/features/devices/local_device.dart';
import 'package:katchi/features/groups/group_share_state.dart';
import 'package:katchi/features/groups/groups_state.dart';
import 'package:katchi/features/history/history_state.dart';
import 'package:katchi/features/pairing/pairing_state.dart';
import 'package:katchi/features/receive/hotspot_state.dart';
import 'package:katchi/features/receive/receive_state.dart';
import 'package:katchi/features/send/send_state.dart';
import 'package:katchi/features/transfers/transfers_state.dart';
import 'package:katchi/network/groups/group_roster.dart';
import 'package:katchi/network/pairing/pairing_models.dart';
import 'package:katchi/security/device_identity.dart';
import 'package:katchi/storage/local_store.dart';
import 'package:katchi/storage/outgoing_files.dart';
import 'package:katchi/storage/received_files.dart';

import '../network/fakes.dart';

/// Plusieurs applications complètes, sur de vraies connexions chiffrées.
void main() {
  late Directory base;
  late FakeLan lan;

  setUp(() async {
    base = await Directory.systemTemp.createTemp('katchi');
    lan = FakeLan();
  });
  tearDown(() => base.delete(recursive: true));

  ProviderContainer app(
    String name, {
    MemoryStore? secrets,
    FakeBackground? background,
    FakeNotifications? notifications,
    bool visible = true,
  }) {
    final container = ProviderContainer(
      overrides: [
        secretStoreProvider.overrideWithValue(secrets ?? MemoryStore()),
        localStoreProvider.overrideWith((ref) {
          final store = LocalStore.open(File('${base.path}/$name.db'));
          ref.onDispose(store.close);
          return store;
        }),
        localWifiProvider.overrideWithValue(FakeWifi()),
        bluetoothDiscoveryProvider.overrideWithValue(FakeBluetooth()),
        transferBackgroundProvider.overrideWithValue(
          background ?? FakeBackground(),
        ),
        notificationsProvider.overrideWithValue(
          notifications ?? FakeNotifications(),
        ),
        appVisibleProvider.overrideWithValue(() => visible),
        localNetworkProvider.overrideWithValue(FakeNetwork()),
        serviceDiscoveryProvider.overrideWithValue(FakeDiscovery(lan)),
        devicePlatformProvider.overrideWithValue(DevicePlatform.android),
        systemDeviceNameProvider.overrideWith((_) => name),
        outgoingFilesProvider.overrideWithValue(const SystemOutgoingFiles()),
        keepAwakeProvider.overrideWithValue((_) async {}),
        standByProvider.overrideWithValue(null),
        receivedFilesProvider.overrideWith(
          (ref) => DirectoryReceivedFiles(
            label: 'Téléchargements/KATCHI',
            locate: () async => Directory('${base.path}/$name'),
            openFolder: (_) async {},
            openFile: (_) async {},
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    for (final provider in <ProviderListenable<Object?>>[
      discoveryProvider,
      receiveStateProvider,
      pairingStateProvider,
      pairedIdsProvider,
      sendSelectionProvider,
      transferControllerProvider,
      historyProvider,
      hotspotStateProvider,
      groupsProvider,
      groupShareProvider,
      groupInviteProvider,
    ]) {
      container.listen(provider, (_, _) {});
    }
    return container;
  }

  Future<void> until(bool Function() condition) async {
    final caller = StackTrace.current;
    for (var i = 0; i < 1600; i++) {
      if (condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    fail('condition jamais atteinte\n$caller');
  }

  /// Code affiché par le créateur, tel que l'écran le construit.
  String codeOf(ProviderContainer owner, ShareGroup group) {
    final own = QrPayload.parse(
      (owner.read(receiveStateProvider) as ReceiveReady).qrData,
    );
    return QrPayload(
      addresses: own.addresses,
      port: own.port,
      fingerprint: own.fingerprint,
      secret: owner
          .read(groupsControllerProvider.notifier)
          .openInvitation(group.id)
          .secret,
      group: (group.id, group.name),
    ).encode();
  }

  Future<ShareGroup> create(ProviderContainer owner, String name) async {
    final group = await owner
        .read(groupsControllerProvider.notifier)
        .create(name);
    await until(() => owner.read(receiveStateProvider) is ReceiveReady);
    return group!;
  }

  Future<PairingState> scan(ProviderContainer app, String code) async {
    final pairing = app.read(pairingControllerProvider.notifier);
    await pairing.pairWithQr(code);
    final result = app.read(pairingStateProvider);
    pairing.close();
    return result;
  }

  List<ShareGroup> groupsOf(ProviderContainer app) => app.read(groupsProvider);

  Set<String> namesIn(ProviderContainer app) => {
    for (final group in groupsOf(app))
      for (final member in group.members) member.device.name,
  };

  Future<void> choose(ProviderContainer app, String name, int size) async {
    final file = File('${base.path}/$name');
    await file.writeAsBytes(
      Uint8List.fromList(List.generate(size, (i) => i * 7 % 251)),
    );
    await app.read(selectionControllerProvider.notifier).addPaths([file.path]);
  }

  Future<bool> share(ProviderContainer app) =>
      app.read(sendActionsProvider)!.sendToGroup!(groupsOf(app).single);

  MemberStage stageOf(ProviderContainer app, String name) => app
      .read(groupShareProvider)!
      .members
      .firstWhere((member) => member.device.name == name)
      .stage;

  Future<void> accept(ProviderContainer app) async {
    await until(() => app.read(incomingRequestsProvider).isNotEmpty);
    app.read(transferControllerProvider.notifier).accept();
  }

  bool received(String name, String file) {
    final copy = File('${base.path}/$name/$file');
    return copy.existsSync() &&
        base64.encode(copy.readAsBytesSync()) ==
            base64.encode(File('${base.path}/$file').readAsBytesSync());
  }

  /// Groupe « Famille » : Toussaint l'a créé, les autres ont scanné le code au
  /// même moment.
  Future<List<ProviderContainer>> family(List<ProviderContainer> apps) async {
    final group = await create(apps.first, 'Famille');
    final code = codeOf(apps.first, group);
    final results = await Future.wait([
      for (final app in apps.skip(1)) scan(app, code),
    ]);
    for (final result in results) {
      expect(
        result,
        isA<PairingSucceeded>().having(
          (r) => r.group?.name,
          'groupe',
          'Famille',
        ),
      );
    }
    for (final app in apps) {
      await app.read(discoveryControllerProvider.notifier).start();
    }
    for (final app in apps) {
      await until(
        () =>
            groupsOf(app).length == 1 &&
            groupsOf(app).single.members.length == apps.length,
      );
    }
    return apps;
  }

  test(
    'trois personnes scannent ensemble, puis l’une d’elles partage à tous',
    () async {
      final background = FakeBackground();
      final awa = app('Awa', background: background);
      final others = await family([
        app('Toussaint'),
        awa,
        app('Issouf'),
        app('Jo'),
      ]);
      expect(namesIn(awa), {'Toussaint', 'Awa', 'Issouf', 'Jo'});

      // Awa n'a pas créé le groupe et n'a jamais été reliée à Issouf ni à Jo.
      await choose(awa, 'photo.jpg', 3000000);
      expect(await share(awa), isTrue);
      expect(awa.read(sendSelectionProvider).items, isEmpty);
      final toussaint = others[0], issouf = others[2], jo = others[3];
      await until(() => toussaint.read(incomingRequestsProvider).isNotEmpty);
      expect(toussaint.read(incomingRequestsProvider).single.group, 'Famille');
      for (final app in [toussaint, issouf, jo]) {
        await accept(app);
      }
      await until(() => awa.read(groupShareProvider)!.isComplete);
      for (final name in ['Toussaint', 'Issouf', 'Jo']) {
        expect(received(name, 'photo.jpg'), isTrue, reason: name);
      }
      expect(awa.read(groupShareProvider)!.progress, 1);
      await until(() => awa.read(historyProvider).isNotEmpty);
      final record = awa.read(historyProvider).single;
      expect(record.peerName, 'Famille, 3 sur 3');
      expect(record.outcome, TransferOutcome.completed);
      // Le téléphone n'est relâché qu'une fois, quand plus rien ne part.
      await until(() => background.calls.contains('fin'));
      expect(background.calls.where((call) => call == 'fin'), hasLength(1));

      await awa.read(groupShareControllerProvider.notifier).close();
      expect(awa.read(groupShareProvider), isNull);
      expect(awa.read(historyProvider), hasLength(1));
    },
  );

  test(
    'chacun décide : un refus se relance, un absent est servi à son arrivée',
    () async {
      final secrets = MemoryStore();
      final jo = app('Jo', secrets: secrets);
      final [toussaint, awa, _] = await family([
        app('Toussaint'),
        app('Awa'),
        jo,
      ]);
      // Jo ferme KATCHI.
      await jo.read(receiveControllerProvider.notifier).suspend();
      jo.dispose();

      await choose(toussaint, 'cours.pdf', 700000);
      expect(await share(toussaint), isTrue);
      await until(() => awa.read(incomingRequestsProvider).isNotEmpty);
      awa.read(transferControllerProvider.notifier).refuse();
      await until(() => stageOf(toussaint, 'Awa') == MemberStage.refused);
      expect(stageOf(toussaint, 'Jo'), MemberStage.absent);
      expect(toussaint.read(groupShareProvider)!.isOver, isFalse);

      // Un second partage attend que celui-ci soit refermé.
      await choose(toussaint, 'autre.pdf', 10);
      expect(await share(toussaint), isFalse);
      expect(toussaint.read(sendSelectionProvider).items, hasLength(1));

      toussaint
          .read(groupShareActionsProvider)
          .retry(
            toussaint
                .read(groupShareProvider)!
                .members
                .firstWhere((member) => member.device.name == 'Awa')
                .device,
          );
      await accept(awa);
      await until(() => stageOf(toussaint, 'Awa') == MemberStage.done);

      // Jo revient : son groupe est toujours là, et la demande arrive seule.
      final back = app('Jo', secrets: secrets);
      await until(() => groupsOf(back).isNotEmpty);
      await back.read(receiveControllerProvider.notifier).start();
      await accept(back);
      await until(() => toussaint.read(groupShareProvider)!.isComplete);
      expect(received('Jo', 'cours.pdf'), isTrue);
    },
  );

  test('un membre occupé est servi ensuite', () async {
    final [toussaint, awa, jo] = await family([
      app('Toussaint'),
      app('Awa'),
      app('Jo'),
    ]);
    await choose(toussaint, 'a.bin', 100000);
    await choose(awa, 'b.bin', 100000);
    // Tous les deux partagent au même moment.
    expect(await share(toussaint), isTrue);
    await until(() => jo.read(incomingRequestsProvider).isNotEmpty);
    expect(await share(awa), isTrue);
    for (final app in [jo, awa, toussaint, jo]) {
      await accept(app);
      await until(() => app.read(incomingRequestsProvider).isEmpty);
    }
    await until(() => toussaint.read(groupShareProvider)!.isComplete);
    await until(() => awa.read(groupShareProvider)!.isComplete);
    expect(received('Jo', 'a.bin'), isTrue);
    expect(received('Jo', 'b.bin'), isTrue);
    expect(received('Awa', 'a.bin'), isTrue);
    expect(received('Toussaint', 'b.bin'), isTrue);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('arrêter le partage prévient ceux qui n’ont pas répondu', () async {
    final [toussaint, awa] = await family([app('Toussaint'), app('Awa')]);
    await choose(toussaint, 'a.bin', 100);
    expect(await share(toussaint), isTrue);
    await until(() => awa.read(incomingRequestsProvider).isNotEmpty);
    await toussaint.read(groupShareControllerProvider.notifier).close();
    await until(() => awa.read(incomingRequestsProvider).isEmpty);
    expect(toussaint.read(groupShareProvider), isNull);
    await until(() => toussaint.read(historyProvider).isNotEmpty);
    expect(
      toussaint.read(historyProvider).single.outcome,
      TransferOutcome.cancelled,
    );
  });

  test('retirer, quitter et supprimer se voient chez les autres', () async {
    final [toussaint, awa, jo, issouf] = await family([
      app('Toussaint'),
      app('Awa'),
      app('Jo'),
      app('Issouf'),
    ]);
    final group = groupsOf(toussaint).single;
    Device member(String name) =>
        group.members.firstWhere((member) => member.device.name == name).device;

    toussaint
        .read(groupsControllerProvider.notifier)
        .remove(group.id, member('Jo'));
    await until(() => groupsOf(jo).isEmpty);
    await until(() => !namesIn(awa).contains('Jo'));
    await until(() => !namesIn(issouf).contains('Jo'));
    // Retiré, Jo n'est plus reconnu par les membres jamais reliés avec lui.
    expect(
      awa.read(knownPeersProvider).values.map((p) => p.device.name),
      isNot(contains('Jo')),
    );

    await issouf.read(groupsControllerProvider.notifier).leave(group.id);
    expect(groupsOf(issouf), isEmpty);
    await until(() => namesIn(toussaint).length == 2);
    await until(() => namesIn(awa).length == 2);

    await toussaint.read(groupsControllerProvider.notifier).leave(group.id);
    await until(() => groupsOf(awa).isEmpty);
  });

  test('quitter pendant une mise à jour se voit quand même', () async {
    final toussaint = app('Toussaint');
    final awa = app('Awa');
    final owner = await create(toussaint, 'Famille');
    await awa.read(discoveryControllerProvider.notifier).start();
    final groups = awa.read(groupsControllerProvider.notifier);
    // Le départ tombe à chaque fois à un autre moment de l'échange.
    for (var wait = 0; wait < 200; wait += 20) {
      await scan(awa, codeOf(toussaint, groupsOf(toussaint).single));
      await until(() => namesIn(toussaint).contains('Awa'));
      final update = groups.sync(owner.members.first.device);
      await Future<void>.delayed(Duration(milliseconds: wait));
      await groups.leave(owner.id);
      await update;
      await until(() => !namesIn(toussaint).contains('Awa'));
    }
  });

  test(
    'un appareil sans caméra est ajouté depuis la liste, avec son accord',
    () async {
      final mac = app('Mac');
      final toussaint = app('Toussaint');
      final group = await create(toussaint, 'Bureau');
      await mac.read(receiveControllerProvider.notifier).start();
      await toussaint.read(discoveryControllerProvider.notifier).start();
      Device? found() => switch (toussaint.read(discoveryProvider)) {
        DiscoveryResults(:final devices) =>
          devices.where((device) => device.name == 'Mac').firstOrNull,
        _ => null,
      };
      await until(() => found() != null);
      final groups = toussaint.read(groupsControllerProvider.notifier);
      // Jamais relié : aucune question ne doit apparaître chez lui.
      expect(await groups.invite(group.id, found()!), InviteAnswer.unreachable);
      expect(mac.read(groupInviteProvider), isNull);

      await toussaint
          .read(pairingControllerProvider.notifier)
          .pairWithQr((mac.read(receiveStateProvider) as ReceiveReady).qrData);
      mac.read(pairingControllerProvider.notifier).close();
      var answer = groups.invite(group.id, found()!);
      await until(() => mac.read(groupInviteProvider) != null);
      expect(mac.read(groupInviteProvider)!.name, 'Bureau');
      mac.read(groupInviteProvider.notifier).answer(accepted: false);
      expect(await answer, InviteAnswer.refused);
      expect(groupsOf(mac), isEmpty);

      answer = groups.invite(group.id, found()!);
      await until(() => mac.read(groupInviteProvider) != null);
      mac.read(groupInviteProvider.notifier).answer(accepted: true);
      expect(await answer, InviteAnswer.accepted);
      await until(() => groupsOf(mac).isNotEmpty);
      expect(namesIn(mac), {'Toussaint', 'Mac'});
      expect(namesIn(toussaint), {'Toussaint', 'Mac'});
    },
  );

  test('un code qui n’est plus affiché, ou deviné, n’ouvre rien', () async {
    final toussaint = app('Toussaint'), jo = app('Jo');
    final group = await create(toussaint, 'Famille');
    final code = codeOf(toussaint, group);
    final payload = QrPayload.parse(code);
    final guessed = QrPayload(
      addresses: payload.addresses,
      port: payload.port,
      fingerprint: payload.fingerprint,
      secret: List.filled(16, 1),
      group: payload.group,
    ).encode();
    expect(
      await scan(jo, guessed),
      isA<PairingFailed>().having(
        (s) => s.failure,
        'raison',
        PairingFailure.qrExpired,
      ),
    );
    toussaint.read(groupsControllerProvider.notifier).closeInvitation();
    expect(await scan(jo, code), isA<PairingFailed>());
    expect(groupsOf(jo), isEmpty);
    expect(groupsOf(toussaint).single.members, hasLength(1));
  });

  test(
    'le code d’un groupe ne relie pas deux appareils, et inversement',
    () async {
      final toussaint = app('Toussaint');
      final code = codeOf(toussaint, await create(toussaint, 'Famille'));
      expect(QrPayload.isGroup(code), isTrue);
      expect(QrPayload.parse(code).group?.$2, 'Famille');
      // Un KATCHI plus ancien lit « v » et demande une mise à jour.
      expect(Uri.parse(code).queryParameters['v'], isNot('3'));
      final own = (toussaint.read(receiveStateProvider) as ReceiveReady).qrData;
      expect(QrPayload.isGroup(own), isFalse);
      expect(QrPayload.parse(own).group, isNull);
    },
  );

  group('liste des membres', () {
    late LocalDevice owner, other;
    GroupMember member(LocalDevice device) => GroupMember(
      device: Device(
        id: fingerprintId(device.identity.fingerprint),
        name: device.name,
        platform: device.platform,
      ),
      fingerprint: device.identity.fingerprint,
    );
    setUp(() async {
      owner = await localDevice('Toussaint');
      other = await localDevice('Awa');
    });

    test('relue à l’identique', () {
      final roster = GroupRoster.sign(
        owner,
        id: GroupRoster.newId(),
        name: 'Famille',
        revision: 4,
        others: [member(other)],
      );
      final read = GroupRoster.read(
        jsonDecode(jsonEncode(roster.toJson())) as Map<String, Object?>,
      )!;
      expect(read.group.name, 'Famille');
      expect(read.revision, 4);
      expect(read.group.owner.name, 'Toussaint');
      expect(read.group.contains(member(other).device.id), isTrue);
    });

    test('modifiée ou signée par un autre, elle est refusée', () {
      final json = GroupRoster.sign(
        owner,
        id: GroupRoster.newId(),
        name: 'Famille',
        revision: 1,
      ).toJson();
      expect(GroupRoster.read(json), isNotNull);
      expect(
        GroupRoster.read({
          ...json,
          'liste': (json['liste']! as String).replaceFirst(
            'Famille',
            'Voisins',
          ),
        }),
        isNull,
      );
      final forged = GroupRoster.sign(
        other,
        id: GroupRoster.newId(),
        name: 'Famille',
        revision: 1,
        others: [member(owner)],
      ).toJson();
      expect(GroupRoster.read({...json, 'sig': forged['sig']}), isNull);
      expect(GroupRoster.read({...json, 'cert': forged['cert']}), isNull);
      expect(GroupRoster.read(const {}), isNull);
    });

    test('jamais plus de vingt appareils, ni deux fois le même', () {
      Map<String, Object?> sign(List<GroupMember> others) => GroupRoster.sign(
        owner,
        id: GroupRoster.newId(),
        name: 'Famille',
        revision: 1,
        others: others,
      ).toJson();
      GroupMember fake(int i) => GroupMember(
        device: Device(id: '$i', name: '$i', platform: DevicePlatform.ios),
        fingerprint: Uint8List(32)..[0] = i,
      );
      expect(
        GroupRoster.read(sign([for (var i = 0; i < 19; i++) fake(i)])),
        isNotNull,
      );
      expect(
        GroupRoster.read(sign([for (var i = 0; i < 20; i++) fake(i)])),
        isNull,
      );
      expect(GroupRoster.read(sign([fake(1), fake(1)])), isNull);
      expect(GroupRoster.read(sign([member(owner)])), isNull);
    });
  });

  test(
    'un groupe survit à la fermeture, pas à une nouvelle identité',
    () async {
      final secrets = MemoryStore();
      final first = app('Toussaint', secrets: secrets);
      await create(first, '  Famille \u200b ');
      first.dispose();
      final again = app('Toussaint', secrets: secrets);
      await until(() => groupsOf(again).isNotEmpty);
      expect(groupsOf(again).single.name, 'Famille');
      again.dispose();
      final stranger = app('Toussaint');
      await stranger.read(localDeviceProvider.future);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(groupsOf(stranger), isEmpty);
    },
  );

  test('« Accepter » dans la notification lance la réception', () async {
    final notifications = FakeNotifications();
    final awa = app('Awa', notifications: notifications, visible: false);
    final [toussaint, _] = await family([app('Toussaint'), awa]);
    await choose(toussaint, 'a.bin', 5000);
    expect(await share(toussaint), isTrue);
    await until(() => notifications.requests.isNotEmpty);
    expect(notifications.shown.last.$2, 'Toussaint partage avec Famille');
    notifications.answers.add('une autre demande');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(awa.read(incomingRequestsProvider), isNotEmpty);
    notifications.answers.add(notifications.requests.single);
    await until(() => toussaint.read(groupShareProvider)!.isComplete);
    expect(received('Awa', 'a.bin'), isTrue);
  });
}
