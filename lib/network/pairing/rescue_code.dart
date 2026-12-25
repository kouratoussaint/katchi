import '../local_network.dart';
import 'pairing_models.dart';

/// Code court à recopier quand la recherche et l'appareil photo ne suffisent
/// pas. Il dit seulement où joindre l'appareil : le code à six chiffres reste
/// comparé ensuite.
const _letters = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

String rescueCode(String address, int port) {
  var value = port;
  final parts = address.split('.');
  for (var i = 0; i < 4; i++) {
    value += int.parse(parts[3 - i]) * (1 << (16 + 8 * i));
  }
  // Deux bits de contrôle, contre une lettre mal recopiée.
  value = value * 4 + value % 3 + 1;
  final code = StringBuffer();
  for (var i = 9; i >= 0; i--) {
    code.write(_letters[(value >> (5 * i)) & 31]);
    if (i == 5) code.write(' ');
  }
  return code.toString();
}

/// Adresse et port d'un code, ou nul s'il n'est pas valable. Accepte aussi
/// l'adresse et le port affichés par les anciennes versions.
(String, int)? readRescueCode(String text) {
  final plain = RegExp(r'^\s*(\d+\.\d+\.\d+\.\d+)[\s:]+(\d{1,5})\s*$')
      .firstMatch(text);
  if (plain != null) return _checked(plain[1]!, int.parse(plain[2]!));
  final code = text
      .toUpperCase()
      .replaceAll(RegExp(r'[\s\-.]'), '')
      .replaceAll('O', '0')
      .replaceAll(RegExp('[IL]'), '1');
  if (code.length != 10) return null;
  var value = 0;
  for (final letter in code.split('')) {
    final digit = _letters.indexOf(letter);
    if (digit < 0) return null;
    value = value << 5 | digit;
  }
  final check = value & 3;
  value >>= 2;
  if (value % 3 + 1 != check) return null;
  return _checked(
    [for (var i = 3; i >= 0; i--) (value >> (16 + 8 * i)) & 255].join('.'),
    value & 65535,
  );
}

(String, int)? _checked(String address, int port) =>
    isLocalAddress(address) && isValidPort(port) ? (address, port) : null;
