import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/network/pairing/rescue_code.dart';

void main() {
  test('un code redonne l’adresse et le port', () {
    for (final (address, port) in [
      ('192.168.1.20', 51820),
      ('10.0.0.1', 1),
      ('172.31.255.254', 65535),
      ('169.254.7.9', 49152),
    ]) {
      final code = rescueCode(address, port);
      expect(code, matches(RegExp(r'^[0-9A-Z]{5} [0-9A-Z]{5}$')));
      for (final typed in [code, code.toLowerCase().replaceAll(' ', '-')]) {
        expect(readRescueCode(typed), (address, port));
      }
    }
  });

  test('lettres confondues et anciennes versions', () {
    final code = rescueCode('10.0.0.1', 1);
    expect(readRescueCode(code.replaceAll('0', 'O')), ('10.0.0.1', 1));
    expect(readRescueCode('192.168.1.20:51820'), ('192.168.1.20', 51820));
    expect(readRescueCode('192.168.1.20 51820'), ('192.168.1.20', 51820));
  });

  test('Internet, codes faux et incomplets sont refusés', () {
    for (final text in [
      rescueCode('8.8.8.8', 443),
      '8.8.8.8:443',
      '192.168.1.20:70000',
      'ABC',
      'UUUUU UUUUU',
      '',
    ]) {
      expect(readRescueCode(text), isNull, reason: text);
    }
  });
}
