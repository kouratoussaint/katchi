import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/device_name.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/features/devices/local_device.dart';
import 'package:katchi/network/discovery/service_discovery.dart';
import 'package:katchi/network/local_network.dart';
import 'package:katchi/network/pairing/pairing_models.dart';
import 'package:katchi/security/device_identity.dart';
import 'package:katchi/security/handshake.dart';

void main() {
  test('seules les adresses privées sont locales', () {
    for (final ok in [
      '10.1.2.3',
      '172.20.10.2',
      '192.168.43.1',
      '169.254.1.1',
    ]) {
      expect(isLocalAddress(ok), isTrue, reason: ok);
    }
    for (final no in [
      '8.8.8.8',
      '172.32.0.1',
      '192.169.0.1',
      '::1',
      'a.b',
      '',
    ]) {
      expect(isLocalAddress(no), isFalse, reason: no);
    }
  });

  test('QR Code : aller-retour et contenus refusés', () {
    final payload = QrPayload(
      addresses: const ['192.168.1.20', '10.0.0.5'],
      port: 51820,
      fingerprint: List.generate(32, (i) => i),
      secret: List.generate(16, (i) => 255 - i),
    );
    final text = payload.encode();
    final read = QrPayload.parse(text);
    expect(read.addresses, payload.addresses);
    expect(read.port, payload.port);
    expect(read.fingerprint, payload.fingerprint);
    expect(read.secret, payload.secret);

    PairingFailure failure(String text) {
      try {
        QrPayload.parse(text);
      } on PairingException catch (error) {
        return error.failure;
      }
      fail('accepté : $text');
    }

    expect(failure('https://example.com'), PairingFailure.invalidQr);
    expect(failure(''), PairingFailure.invalidQr);
    expect(
      failure(text.replaceFirst('192.168.1.20', '8.8.8.8')),
      PairingFailure.invalidQr,
    );
    expect(
      failure(text.replaceFirst('p=51820', 'p=99999')),
      PairingFailure.invalidQr,
    );
    expect(
      failure(text.replaceFirst('v=$protocolVersion', 'v=1')),
      PairingFailure.incompatible,
    );
  });

  test('les noms reçus sont nettoyés', () {
    expect(cleanDeviceName('  Mon\n\u202EPC \u0000 '), 'Mon PC');
    expect(cleanDeviceName('\u200B\n'), isNull);
    expect(cleanDeviceName('é' * 100)!.runes.length, lessThanOrEqualTo(40));
  });

  test('nom par défaut', () {
    final print = List.filled(32, 0);
    String name(String system) =>
        defaultDeviceName(system, DevicePlatform.android, print);
    expect(name('MacBook Pro de Awa'), 'MacBook Pro de Awa');
    expect(name('DESKTOP-7F3K2L'), 'DESKTOP-7F3K2L');
    expect(name('localhost'), 'Android 100');
    expect(name('192.168.1.5'), 'Android 100');
  });

  test('nom du téléphone : réglages, sinon modèle', () {
    String android(String name, String manufacturer, String model) =>
        androidDeviceName(name: name, manufacturer: manufacturer, model: model);
    expect(
      android('Galaxy A54 de Awa', 'samsung', 'SM-A546E'),
      'Galaxy A54 de Awa',
    );
    expect(android('SM-A546E', 'samsung', 'SM-A546E'), 'Samsung SM-A546E');
    expect(android(' ', 'INFINIX', 'Infinix X6711'), 'Infinix X6711');
    expect(android('', '', 'X1'), 'X1');
    expect(
      iosDeviceName(name: 'iPhone', modelName: 'iPhone 15 Pro'),
      'iPhone 15 Pro',
    );
    expect(iosDeviceName(name: 'Tel de Jo', modelName: 'x'), 'Tel de Jo');
  });

  test('annonce : IPv6 seule, incomplète ou adresse Internet', () {
    const record = ServiceRecord(
      name: 'Mac',
      port: 51820,
      platform: DevicePlatform.macos,
      addresses: ['192.168.1.20'],
    );
    final attributes = recordAttributes(record);
    ServiceRecord? parse(
      int port,
      List<String> hosts,
      Map<String, String> attributes,
    ) => parseRecord(
      name: 'Mac',
      port: port,
      hostAddresses: hosts,
      attributes: attributes,
    );
    final ipv6Only = parse(51820, ['fe80::1'], attributes)!;
    expect(ipv6Only.addresses, ['192.168.1.20']);
    expect(parse(0, const [], attributes)!.port, 51820);
    expect(parse(51820, ['10.0.0.2'], {'p': 'ios'})!.addresses, ['10.0.0.2']);
    expect(parse(51820, ['8.8.8.8'], {'p': 'ios'}), isNull);
    expect(parse(51820, ['10.0.0.2'], const {}), isNull);
  });

  test('nom de service mDNS de 60 octets au plus', () {
    expect(mdnsName('é' * 40).length, 30);
    expect(mdnsName('...'), 'KATCHI');
  });

  test('l’identité se relit et ne révèle pas sa clé', () async {
    final identity = await DeviceIdentity.generate();
    final again = DeviceIdentity.deserialize(identity.serialize());
    expect(again.fingerprint, identity.fingerprint);
    expect('$identity', isNot(contains('KEY')));
  });
}
