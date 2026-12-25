import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/file_item.dart';
import 'package:katchi/transfer/engine/speed_meter.dart';
import 'package:katchi/transfer/protocol/manifest.dart';

void main() {
  List<String> clean(List<String> paths) => [
    for (final entry in sanitizeManifest([
      for (final path in paths) ManifestEntry.file(path, 1),
    ]))
      entry.path,
  ];

  test('un chemin ne peut pas sortir du dossier de réception', () {
    for (final path in [
      '../secret',
      'a/../../b',
      '/etc/passwd',
      'a//b',
      'a/',
      '.',
      '..',
      '',
      'a/./b',
      'nom\u0000.txt',
      'nom\n.txt',
      List.filled(40, 'a').join('/'),
    ]) {
      expect(
        () => clean([path]),
        throwsA(isA<InvalidManifest>()),
        reason: path,
      );
    }
    // La barre inverse sépare les dossiers sur Windows.
    expect(clean([r'..\..\x']), ['.._.._x']);
    expect(clean([r'C:\x']), ['C__x']);
  });

  test('noms interdits par Windows et marques invisibles', () {
    expect(clean(['CON', 'nul.txt', 'com1', 'console']), [
      '_CON',
      '_nul.txt',
      '_com1',
      'console',
    ]);
    expect(clean(['fin. .', '...']), ['fin', '_']);
    expect(clean(['a<b>:"|?*.txt']), ['a_b______.txt']);
    expect(clean(['photo\u202Egpj.exe']), ['photo_gpj.exe']);
    expect(clean(['Été à Bobo (1).jpg', 'écran 👩‍💻.png']), [
      'Été à Bobo (1).jpg',
      'écran 👩‍💻.png',
    ]);
  });

  test('un nom trop long garde son extension', () {
    final name = clean(['${'é' * 300}.jpeg']).single;
    expect(name.runes.length, 180);
    expect(name, endsWith('.jpeg'));
  });

  test('deux chemins ne se confondent jamais', () {
    expect(clean(['a.txt', 'A.TXT', 'a.txt', 'd/x', 'd/X']), [
      'a.txt',
      'A (2).TXT',
      'a (3).txt',
      'd/x',
      'd/X (2)',
    ]);
  });

  test('nombre d’entrées limité', () {
    expect(() => sanitizeManifest(const []), throwsA(isA<InvalidManifest>()));
    expect(
      () => clean([for (var i = 0; i <= maxManifestEntries; i++) '$i']),
      throwsA(isA<InvalidManifest>()),
    );
  });

  test('résumé montré à la personne', () {
    final items = summarizeManifest(const [
      ManifestEntry.file('a.jpg', 10),
      ManifestEntry.file('Cours/1.pdf', 5),
      ManifestEntry.file('Cours/sous/2.pdf', 7),
      ManifestEntry.emptyFolder('Cours/vide'),
      ManifestEntry.emptyFolder('Rien'),
    ]);
    expect(items.map((i) => (i.name, i.bytes, i.childCount)), [
      ('a.jpg', 10, null),
      ('Cours', 12, 2),
      ('Rien', 0, 0),
    ]);
    expect(items[1].kind, FileKind.folder);
  });

  test('vitesse : rien sans mesure suffisante, puis valeur récente', () {
    final meter = SpeedMeter()..add(Duration.zero, 0);
    expect(meter.bytesPerSecond, isNull);
    meter.add(const Duration(milliseconds: 500), 500);
    expect(meter.bytesPerSecond, isNull);
    expect(meter.remaining(1000), isNull);
    meter.add(const Duration(seconds: 1), 1000);
    expect(meter.bytesPerSecond, 1000);
    expect(meter.remaining(2500), const Duration(seconds: 3));
    for (var s = 2; s < 20; s++) {
      meter.add(Duration(seconds: s), 1000);
    }
    expect(meter.bytesPerSecond, 0);
    expect(meter.remaining(1), isNull);
  });
}
