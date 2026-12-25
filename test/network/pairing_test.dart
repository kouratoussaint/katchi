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

  group('code à taper', () {
    /// Demande une connexion ; [tell] reçoit chaque code affiché.
    Future<PairedDevice> ask(
      void Function(PendingCode) tell, {
      LocalDevice? from,
      int? port,
    }) => client.pairWithCode(
      from ?? phone,
      address: '127.0.0.1',
      port: port ?? server.port,
      onCode: tell,
    );

    test('le code affiché d’un côté, tapé de l’autre', () async {
      final shown = Completer<String>();
      final prompts = <PendingCode>[];
      server.codes.listen((pending) async {
        prompts.add(pending);
        pending.enter(await shown.future);
      });
      final seen = server.paired.first;
      final paired = await ask((pending) => shown.complete(pending.code));
      expect(paired.fingerprint, mac.identity.fingerprint);
      expect((await seen).fingerprint, phone.identity.fingerprint);
      expect(await shown.future, matches(RegExp(r'^\d{6}$')));
      // Celui qui tape ne doit jamais voir le code sur son propre écran.
      expect(prompts.single.code, isNull);
    });

    test('une erreur donne un nouveau code, trois erreurs arrêtent', () async {
      for (final errors in [2, 3]) {
        final paired = <PairedDevice>[];
        final listening = server.paired.listen(paired.add);
        final failure = server.codeFailures.first;
        unawaited(failure.then((_) {}, onError: (_) {}));
        final shown = <String>[];
        var prompts = 0;
        final typing = server.codes.listen((pending) async {
          expect(pending.retry, prompts > 0);
          prompts++;
          while (shown.length < prompts) {
            await Future<void>.delayed(const Duration(milliseconds: 5));
          }
          final wrong = (int.parse(shown.last) + 1) % 1000000;
          pending.enter(
            prompts <= errors ? '$wrong'.padLeft(6, '0') : shown.last,
          );
        });
        final result = ask((pending) => shown.add(pending.code!));
        if (errors == 3) {
          await expectLater(result, failsWith(PairingFailure.wrongCode));
          expect(await failure, PairingFailure.wrongCode);
          expect(paired, isEmpty);
        } else {
          await result;
        }
        expect(shown, hasLength(3));
        expect(shown.toSet(), hasLength(3));
        await typing.cancel();
        await listening.cancel();
      }
    });

    test('refuser ou renoncer met fin à l’attente de l’autre', () async {
      for (final byMac in [true, false]) {
        final failure = server.codeFailures.first;
        final typing = server.codes.listen((pending) {
          if (byMac) pending.cancel();
        });
        await expectLater(
          ask((pending) {
            if (!byMac) pending.cancel();
          }),
          failsWith(PairingFailure.refused),
        );
        expect(await failure, PairingFailure.refused);
        await typing.cancel();
      }
    });

    test('un relais qui recopie les messages est refusé', () async {
      final relay = await startRelay(attacker, server.port);
      addTearDown(relay.close);
      await expectLater(
        ask((_) {}, port: relay.port),
        failsWith(PairingFailure.refused),
      );
    });

    test('un intermédiaire ne trompe ni l’un ni l’autre', () async {
      // Il se fait passer pour le Mac, et répond « oui » à tout code.
      final fakeMac = await PairingServer.start(
        LocalDevice(
          identity: attacker,
          name: 'Mac',
          platform: DevicePlatform.macos,
        ),
        address: InternetAddress.loopbackIPv4,
      );
      addTearDown(fakeMac.close);
      fakeMac.codes.listen((pending) => pending.enter('123456'));
      for (var i = 0; i < 5; i++) {
        final shown = <String>[];
        await expectLater(
          ask((pending) => shown.add(pending.code!), port: fakeMac.port),
          failsWith(PairingFailure.wrongCode),
        );
        expect(shown, isNot(contains('123456')));
      }

      // Il se fait passer pour le téléphone : la personne tape sur le Mac le
      // code du vrai téléphone, que l'intermédiaire ne connaît pas.
      final paired = <PairedDevice>[];
      server.paired.listen(paired.add);
      server.codes.listen((pending) => pending.enter('123456'));
      await expectLater(
        ask(
          (pending) => expect(pending.code, isNot('123456')),
          from: LocalDevice(
            identity: attacker,
            name: 'Téléphone',
            platform: DevicePlatform.android,
          ),
        ),
        failsWith(PairingFailure.wrongCode),
      );
      expect(paired, isEmpty);
    });

    test('un appareil qui prétend connaître le code est démasqué', () async {
      // Faux Mac qui déroule l'échange avec des engagements au hasard.
      final fake = await SecureServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
        attacker.serverContext(),
      );
      addTearDown(fake.close);
      var rounds = 0;
      fake.listen((socket) async {
        final channel = MessageChannel(socket);
        final nonce = secureRandomBytes(32);
        channel.send({
          't': 'hello',
          'v': protocolVersion,
          'commit': base64.encode(commitment(nonce)),
          ...mac.describe(),
        });
        try {
          await channel.receive();
          channel.send({'t': 'reveal', 'nonce': base64.encode(nonce)});
          await channel.receive();
          channel
            ..send({'t': 'enter'})
            ..send({'t': 'typed'});
          while (true) {
            await channel.receive();
            channel.send({
              't': 'commit',
              'c': base64.encode(secureRandomBytes(32)),
            });
            await channel.receive();
            rounds++;
            channel.send({
              't': 'open',
              'n': base64.encode(secureRandomBytes(16)),
            });
          }
        } on Object {
          await channel.close();
        }
      });
      await expectLater(
        ask((_) {}, port: fake.port),
        failsWith(PairingFailure.wrongIdentity),
      );
      expect(rounds, 1, reason: 'un seul bit a pu être appris');
    });

    test('une seule saisie à la fois', () async {
      final prompt = server.codes.first;
      final shown = Completer<String>();
      final ongoing = ask((pending) => shown.complete(pending.code));
      final pending = await prompt;
      await expectLater(
        ask((_) => fail('ne doit pas s’afficher')),
        failsWith(PairingFailure.busy),
      );
      pending.enter(await shown.future);
      await ongoing;
    });

    test('une version qui compare encore les codes est refusée', () async {
      final socket = await SecureSocket.connect(
        '127.0.0.1',
        server.port,
        onBadCertificate: (_) => true,
      );
      final channel = MessageChannel(socket);
      await channel.receive();
      channel.send({
        't': 'hello',
        'v': protocolVersion,
        'mode': 'code',
        'cert': base64.encode(phone.identity.certificate),
        'nonce': base64.encode(secureRandomBytes(32)),
        ...phone.describe(),
      });
      expect((await channel.receive())['code'], 'incompatible');
      await channel.close();
    });

    test('identité différente du test de présence : refus', () async {
      await expectLater(
        client.pairWithCode(
          phone,
          address: '127.0.0.1',
          port: server.port,
          expected: attacker.fingerprint,
          onCode: (_) => fail('ne doit pas s’afficher'),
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
