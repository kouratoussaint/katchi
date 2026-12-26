import 'package:flutter/material.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:katchi/app/app.dart';
import 'package:katchi/core/services.dart';
import 'package:katchi/features/receive/hotspot_state.dart';
import 'package:katchi/features/receive/receive_state.dart';
import 'package:katchi/network/local_network.dart';
import 'package:katchi/network/local_wifi.dart';
import 'package:katchi/storage/local_store.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';

const net = SystemLocalNetwork();
void say(String text) => debugPrint(
  'DIAG ${DateTime.now().toUtc().toIso8601String().substring(11, 19)} $text',
);

class Spy implements LocalWifi {
  final real = SystemLocalWifi();
  @override
  Future<bool> canHost() => real.canHost();
  @override
  Future<bool> canJoin() => real.canJoin();
  @override
  Stream<void> get hostingStopped => real.hostingStopped;
  @override
  Future<void> join(WifiAccess access) => real.join(access);
  @override
  Future<WifiAccess> host() async {
    say('host()');
    try {
      final a = await real.host();
      say('host ok ${a.ssid}');
      return a;
    } on Object catch (e) {
      say('host échec $e');
      rethrow;
    }
  }

  @override
  Future<void> stopHosting() async {
    say('stopHosting()');
    await real.stopHosting();
    say('stopHosting fini');
  }
}

class NewOnly implements LocalNetwork {
  NewOnly(this.hidden);
  final Set<String> hidden;
  @override
  Future<List<String>> addresses() async => [
    for (final a in await net.addresses())
      if (!hidden.contains(a)) a,
  ];
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (var n = 0; n < 3; n++) {
    test('brut $n', () async {
      final wifi = Spy();
      say('brut $n avant ${await net.addresses()}');
      await wifi.host();
      await Future<void>.delayed(const Duration(seconds: 4));
      say('brut $n créé ${await net.addresses()}');
      await wifi.stopHosting();
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(seconds: 3));
        say('brut $n après ${(i + 1) * 3} s ${await net.addresses()}');
      }
    }, timeout: const Timeout(Duration(minutes: 3)));
  }

  for (var n = 0; n < 3; n++) {
    testWidgets('app $n', (tester) async {
      final before = {...await net.addresses()};
      say('app $n avant $before');
      final box = ProviderContainer(
        overrides: [
          localNetworkProvider.overrideWithValue(NewOnly(before)),
          localWifiProvider.overrideWithValue(Spy()),
          localStoreProvider.overrideWith((_) => LocalStore.temporary()),
        ],
      );
      box.listen(
        hotspotStateProvider,
        (_, s) => say('wifi → ${s.runtimeType}'),
      );
      box.listen(
        receiveStateProvider,
        (_, s) => say('recevoir → ${s.runtimeType}'),
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(container: box, child: const KatchiApp()),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.text('Recevoir').first);
      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 500));
        if (find.byType(PrettyQrView).evaluate().isNotEmpty) break;
      }
      say('app $n créé ${await net.addresses()}');
      say('app $n appui sur Arrêter');
      await tester.tap(find.text('Arrêter'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(seconds: 3));
        say('app $n après ${(i + 1) * 3} s ${await net.addresses()}');
      }
      box.dispose();
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
}
