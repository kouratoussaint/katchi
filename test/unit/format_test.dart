import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/format.dart';
import 'package:katchi/core/models/file_item.dart';

void main() {
  String plain(String text) => text.replaceAll('\u00A0', ' ');

  test('tailles', () {
    expect(plain(formatBytes(0)), '0 octet');
    expect(plain(formatBytes(1)), '1 octet');
    expect(plain(formatBytes(999)), '999 octets');
    expect(plain(formatBytes(1000)), '1 ko');
    expect(plain(formatBytes(5600000)), '5,6 Mo');
    expect(plain(formatBytes(987000000)), '987 Mo');
    expect(plain(formatBytes(999999999)), '1 Go');
    expect(plain(formatBytes(2191800000)), '2,19 Go');
    expect(plain(formatBytes(100000000)), '100 Mo');
  });

  test('vitesse, pourcentage et durée', () {
    expect(plain(formatSpeed(32500000)), '32,5 Mo/s');
    expect(plain(formatPercent(0.999)), '99 %');
    expect(plain(formatPercent(1)), '100 %');
    expect(plain(formatDuration(const Duration(seconds: 19))), '19 s');
    expect(plain(formatDuration(const Duration(seconds: 68))), '1 min 8 s');
    expect(plain(formatDuration(const Duration(minutes: 125))), '2 h 5 min');
  });

  test('jours', () {
    final now = DateTime(2026, 12, 24, 0, 30);
    expect(formatDay(DateTime(2026, 12, 24), now: now), 'Aujourd’hui');
    expect(formatDay(DateTime(2026, 12, 23, 23, 59), now: now), 'Hier');
    expect(formatDay(DateTime(2026, 8, 1), now: now), '1er août 2026');
  });

  test('type de fichier d’après l’extension', () {
    expect(FileKind.fromName('Photo.JPG'), FileKind.image);
    expect(FileKind.fromName('a.b.pdf'), FileKind.pdf);
    expect(FileKind.fromName('sans extension'), FileKind.other);
  });
}
