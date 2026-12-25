import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/network/pairing/pairing_client.dart';
import 'package:katchi/network/pairing/pairing_models.dart';
import 'package:katchi/network/pairing/pairing_server.dart';
import 'package:katchi/network/transport/message_channel.dart';
import 'package:katchi/security/device_identity.dart';
import 'package:katchi/security/handshake.dart';

import 'fakes.dart';

void main() {
  const client = PairingClient();
  const here = ['127.0.0.1'];
  late LocalDevice mac;
  late LocalDevice phone;
  late DeviceIdentity attacker;
  late PairingServer server;
  late DateTime now;

  setUpAll(() async {
    mac = await localDevice('Mac', DevicePlatform.macos);
    phone = await localDevice('Téléphone');
    attacker = await DeviceIdentity.generate();
  });
  setUp(() async {
    now = DateTime(2026, 12, 25);
    server = await PairingServer.start(
      mac,
      address: InternetAddress.loopbackIPv4,
      now: () => now,
    );
  });
  tearDown(() => server.close());

  Matcher failsWith(PairingFailure failure) => throwsA(
    isA<PairingException>().having((e) => e.failure, 'failure', failure),
  );

  group('QR Code', () {
    test(
      'associe les deux appareils, chacun avec la bonne empreinte',
      () async {
        final seen = server.paired.first;
        final paired = await client.pairWithQr(phone, server.qrPayload(here));
        expect(paired.fingerprint, mac.identity.fingerprint);
        expect(paired.device.name, 'Mac');
        expect((await seen).fingerprint, phone.identity.fingerprint);
        expect((await seen).device.name, 'Téléphone');
      },
    );

    test('ne sert qu’une fois', () async {
      final payload = server.qrPayload(here);
      await client.pairWithQr(phone, payload);
      await expectLater(
        client.pairWithQr(phone, payload),
        failsWith(PairingFailure.qrExpired),
      );
    });

    test('expire après deux minutes', () async {
      final payload = server.qrPayload(here);
      now = now.add(const Duration(minutes: 2));
      await expectLater(
        client.pairWithQr(phone, payload),
        failsWith(PairingFailure.qrExpired),
      );
    });

    test('résiste à quatre essais faux, tombe au cinquième', () async {
      final good = server.qrPayload(here);
      final wrong = QrPayload(
        addresses: here,
        port: good.port,
        fingerprint: good.fingerprint,
        secret: secureRandomBytes(16),
      );
      Future<void> tryWrong() => expectLater(
        client.pairWithQr(phone, wrong),
        failsWith(PairingFailure.qrExpired),
      );
      for (var i = 0; i < 4; i++) {
        await tryWrong();
      }
      expect(server.invitation.isValid(now), isTrue);
      await tryWrong();
      await expectLater(
        client.pairWithQr(phone, good),
        failsWith(PairingFailure.qrExpired),
      );
    });

    test('un intermédiaire est reconnu avant tout échange', () async {
      final relay = await startRelay(attacker, server.port);
      addTearDown(relay.close);
      final good = server.qrPayload(here);
      await expectLater(
        client.pairWithQr(
          phone,
          QrPayload(
            addresses: here,
            port: relay.port,
            fingerprint: good.fingerprint,
            secret: good.secret,
          ),
        ),
        failsWith(PairingFailure.wrongIdentity),
      );
      expect(server.invitation.isValid(now), isTrue);
    });
  });

  group('code à comparer', () {
    test('même code des deux côtés, puis association', () async {
      final shown = <String>[];
      server.comparisons.listen((pending) {
        shown.add(pending.code);
        pending.decide(identical: true);
      });
      final paired = await client.pairWithCode(
        phone,
        address: '127.0.0.1',
        port: server.port,
        onComparison: (pending) {
          shown.add(pending.code);
          pending.decide(identical: true);
        },
      );
      expect(paired.fingerprint, mac.identity.fingerprint);
      expect(shown, hasLength(2));
      expect(shown.toSet(), hasLength(1));
      expect(shown.first, matches(RegExp(r'^\d{6}$')));
    });

    for (final clientRefuses in [true, false]) {
      test('refus ${clientRefuses ? 'du téléphone' : 'du Mac'}', () async {
        final paired = <PairedDevice>[];
        server.paired.listen(paired.add);
        final failure = server.comparisonFailures.first;
        server.comparisons.listen(
          (pending) => pending.decide(identical: clientRefuses),
        );
        await expectLater(
          client.pairWithCode(
            phone,
            address: '127.0.0.1',
            port: server.port,
            onComparison: (p) => p.decide(identical: !clientRefuses),
          ),
          failsWith(PairingFailure.refused),
        );
        expect(await failure, PairingFailure.refused);
        expect(paired, isEmpty);
      });
    }

    test('un relais qui recopie les messages est refusé', () async {
      final relay = await startRelay(attacker, server.port);
      addTearDown(relay.close);
      await expectLater(
        client.pairWithCode(
          phone,
          address: '127.0.0.1',
          port: relay.port,
          onComparison: (p) => p.decide(identical: true),
        ),
        failsWith(PairingFailure.refused),
      );
    });

    test('un intermédiaire actif fait apparaître deux codes', () async {
      final fakeMac = await PairingServer.start(
        LocalDevice(
          identity: attacker,
          name: 'Mac',
          platform: DevicePlatform.macos,
        ),
        address: InternetAddress.loopbackIPv4,
      );
      addTearDown(fakeMac.close);
      final fakePhone = LocalDevice(
        identity: attacker,
        name: 'Téléphone',
        platform: DevicePlatform.android,
      );
      fakeMac.comparisons.listen((p) => p.decide(identical: true));
      final onMac = <String>[];
      server.comparisons.listen((p) {
        onMac.add(p.code);
        p.decide(identical: true);
      });
      final onPhone = <String>[];
      for (var i = 0; i < 20; i++) {
        await client.pairWithCode(
          phone,
          address: '127.0.0.1',
          port: fakeMac.port,
          onComparison: (p) {
            onPhone.add(p.code);
            p.decide(identical: true);
          },
        );
        await client.pairWithCode(
          fakePhone,
          address: '127.0.0.1',
          port: server.port,
          onComparison: (p) => p.decide(identical: true),
        );
        expect(onPhone.last, isNot(onMac.last));
      }
    });

    test('une seule comparaison à la fois', () async {
      final first = Completer<PendingComparison>();
      server.comparisons.listen(first.complete);
      final ongoing = client.pairWithCode(
        phone,
        address: '127.0.0.1',
        port: server.port,
        onComparison: (p) => p.decide(identical: true),
      );
      final pending = await first.future;
      await expectLater(
        client.pairWithCode(
          phone,
          address: '127.0.0.1',
          port: server.port,
          onComparison: (_) => fail('ne doit pas s’afficher'),
        ),
        failsWith(PairingFailure.busy),
      );
      pending.decide(identical: true);
      await ongoing;
    });

    test('identité différente du test de présence : refus', () async {
      await expectLater(
        client.pairWithCode(
          phone,
          address: '127.0.0.1',
          port: server.port,
          expected: attacker.fingerprint,
          onComparison: (_) => fail('ne doit pas s’afficher'),
        ),
        failsWith(PairingFailure.wrongIdentity),
      );
    });
  });

  group('connexion', () {
    test('le test de présence donne nom et empreinte', () async {
      final found = await client.probe('127.0.0.1', server.port);
      expect(found.device.name, 'Mac');
      expect(found.device.platform, DevicePlatform.macos);
      expect(found.fingerprint, mac.identity.fingerprint);
    });

    test('un port fermé ou une adresse Internet est injoignable', () async {
      final port = server.port;
      await server.close();
      for (final address in ['127.0.0.1', '8.8.8.8']) {
        await expectLater(
          client.probe(address, port),
          failsWith(PairingFailure.unreachable),
        );
      }
    });

    test('des données invalides ne bloquent pas le service', () async {
      final raw = await Socket.connect('127.0.0.1', server.port);
      raw.add(List.filled(200, 0x41));
      await raw.flush();
      raw.destroy();
      final tls = await SecureSocket.connect(
        '127.0.0.1',
        server.port,
        onBadCertificate: (_) => true,
      );
      // Longueur annoncée de 4 Gio.
      tls.add([255, 255, 255, 255]);
      await tls.flush();
      await tls.drain<void>();
      expect((await client.probe('127.0.0.1', server.port)).device.name, 'Mac');
    });

    test('une signature d’une autre clé est refusée', () async {
      final socket = await SecureSocket.connect(
        '127.0.0.1',
        server.port,
        onBadCertificate: (_) => true,
      );
      final channel = MessageChannel(socket);
      final hello = await channel.receive();
      expect(hello['t'], 'hello');
      final nonce = secureRandomBytes(32);
      channel.send({
        't': 'hello',
        'v': protocolVersion,
        'mode': 'qr',
        // Certificat du téléphone, sans posséder sa clé.
        'cert': base64.encode(phone.identity.certificate),
        'nonce': base64.encode(nonce),
        ...phone.describe(),
      });
      final reveal = await channel.receive();
      final transcript = HandshakeTranscript(
        serverFingerprint: mac.identity.fingerprint,
        clientFingerprint: phone.identity.fingerprint,
        serverNonce: base64.decode(reveal['nonce']! as String),
        clientNonce: nonce,
      );
      channel.send({
        't': 'proof',
        'sig': base64.encode(attacker.sign(transcript.clientProof('qr'))),
        'mac': base64.encode(transcript.qrProof(server.invitation.secret)),
      });
      expect((await channel.receive())['code'], 'refused');
      expect(server.invitation.isValid(now), isTrue);
      await channel.close();
    });
  });

  test('TLS 1.2 est refusé', () async {
    final result = await Process.run('sh', [
      '-c',
      'echo | openssl s_client -connect 127.0.0.1:${server.port} -tls1_2 2>&1',
    ]);
    expect(result.stdout, contains('Cipher is (NONE)'));
  }, skip: !Platform.isLinux);
}
