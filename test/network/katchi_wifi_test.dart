import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/network/katchi_wifi.dart';
import 'package:katchi/network/windows_wifi.dart';
import 'package:katchi/security/device_identity.dart';

void main() {
  final fingerprint = List.generate(32, (i) => i * 7 % 256);

  test('nom reconnaissable, mot de passe court, limites du Wi-Fi', () {
    for (final (name, owner) in [
      ('Samsung Galaxy A14 de Toussaint', 'Toussaint'),
      ('Téléphone d’Élise', 'Elise'),
      ('TECNO SPARK 20', 'TECNO SPAR'),
      ('مريم', null),
    ]) {
      final wifi = KatchiWifi.of(fingerprint: fingerprint, name: name);
      expect(wifi.owner, owner);
      expect(wifi.access.isValid, isTrue);
      // La forme exigée par Android pour un groupe Wi-Fi Direct.
      expect(wifi.ssid, matches(RegExp(r'^DIRECT-[a-zA-Z0-9]{2}.*')));
      expect(wifi.access.passphrase, 'katchi${wifi.code}');
      expect(KatchiWifi.parse(wifi.ssid), wifi);
      expect(KatchiWifi.parse(wifi.ssid)!.code, wifi.code);
      // Un ordinateur retrouve le numéro d'un appareil retenu.
      expect(KatchiWifi.codeOfId(fingerprintId(fingerprint)), wifi.code);
    }
  });

  test('les autres Wi-Fi ne sont pas pris pour un KATCHI', () {
    for (final ssid in [
      'KATCHI',
      'DIRECT-xy-HP Imprimante',
      'DIRECT-KA-KATCHI-12',
      'DIRECT-KA-KATCHI-12345',
      'DIRECT-KA-KATCHI-1234-un nom beaucoup trop long',
      'DIRECT-KA-KATCHI-1234-a\nb',
      'AndroidShare_4821',
    ]) {
      expect(KatchiWifi.parse(ssid), isNull, reason: ssid);
    }
  });

  test('voisins : seuls ceux qui écoutent répondent', () async {
    final server = await ServerSocket.bind('127.0.0.7', 0);
    addTearDown(server.close);
    final group = GroupNetwork(prefix: '127.0.0.', port: server.port);
    expect(await group.neighbours(), ['127.0.0.7']);
  }, skip: !Platform.isLinux);

  test('profil Windows : les caractères spéciaux sont protégés', () {
    final profile = wifiProfile('A&B <1>', 'katchi1234');
    expect(profile, contains('<name>A&amp;B &lt;1&gt;</name>'));
    expect(profile, contains('<keyMaterial>katchi1234</keyMaterial>'));
  });
}
