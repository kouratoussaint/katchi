import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/models/file_item.dart';
import 'package:katchi/storage/office_preview.dart';
import 'package:katchi/storage/previews.dart';
import 'package:katchi/storage/windows_previews.dart';
import 'package:flutter/services.dart';

/// Archive ZIP d'un seul fichier.
Uint8List _zip(String name, List<int> data, {int? announced, int method = 8}) {
  final packed = method == 8 ? ZLibEncoder(raw: true).convert(data) : data;
  final size = announced ?? data.length;
  Uint8List part(int length, Map<int, (int, int)> fields) {
    final view = ByteData(length);
    for (final MapEntry(:key, value: (bytes, value)) in fields.entries) {
      bytes == 2
          ? view.setUint16(key, value, Endian.little)
          : view.setUint32(key, value, Endian.little);
    }
    return view.buffer.asUint8List();
  }

  final local = [
    ...part(30, {
      0: (4, 0x04034b50),
      8: (2, method),
      18: (4, packed.length),
      22: (4, size),
      26: (2, name.length),
    }),
    ...name.codeUnits,
    ...packed,
  ];
  final table = [
    ...part(46, {
      0: (4, 0x02014b50),
      10: (2, method),
      20: (4, packed.length),
      24: (4, size),
      28: (2, name.length),
    }),
    ...name.codeUnits,
  ];
  return Uint8List.fromList([
    ...local,
    ...table,
    ...part(22, {
      0: (4, 0x06054b50),
      8: (2, 1),
      10: (2, 1),
      12: (4, table.length),
      16: (4, local.length),
    }),
  ]);
}

Future<Uint8List?> _read(Uint8List file) => officePreview(
  (start, length) async => Uint8List.sublistView(file, start, start + length),
  file.length,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('aperçu rangé dans un document', () {
    final image = List.generate(5000, (i) => i % 251);

    test('compressé ou non', () async {
      for (final method in [0, 8]) {
        expect(
          await _read(_zip('docProps/thumbnail.jpeg', image, method: method)),
          image,
        );
      }
      expect(await _read(_zip('Thumbnails/thumbnail.png', image)), image);
    });

    test('absent', () async {
      expect(await _read(_zip('word/document.xml', image)), isNull);
      expect(await _read(Uint8List(0)), isNull);
      expect(await _read(Uint8List(70000)), isNull);
    });

    test('un aperçu qui ment sur sa taille est abandonné', () async {
      final bomb = Uint8List(9 * 1000 * 1000);
      expect(
        await _read(_zip('docProps/thumbnail.jpeg', bomb, announced: 1000)),
        isNull,
      );
      expect(await _read(_zip('docProps/thumbnail.jpeg', bomb)), isNull);
    });

    test('une archive coupée ne plante pas', () async {
      final whole = _zip('docProps/thumbnail.jpeg', image);
      for (var cut = 1; cut < whole.length; cut += 37) {
        final part = Uint8List.sublistView(whole, cut);
        try {
          await _read(part);
        } on Exception {
          // Géré par SystemPreviews, qui laisse l'icône.
        } on RangeError {
          // De même.
        }
      }
    });
  });

  test('image de Windows : le transparent devient blanc', () {
    final file = bmpOnWhite(
      Uint8List.fromList([10, 20, 30, 255, 0, 0, 0, 0]),
      2,
      1,
    );
    expect(file.sublist(54, 60), [10, 20, 30, 255, 255, 255]);
    expect(file.length, 54 + 8);
    // Sans aucune transparence déclarée, les couleurs restent.
    final plain = bmpOnWhite(Uint8List.fromList([10, 20, 30, 0]), 1, 1);
    expect(plain.sublist(54, 57), [10, 20, 30]);
  });

  test('un échec laisse l’icône, et la suite continue', () async {
    const channel = MethodChannel('katchi/previews');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final asked = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      final source = (call.arguments as Map)['source'] as String;
      asked.add(source);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      if (source == 'b') throw PlatformException(code: 'non');
      return Uint8List.fromList([1]);
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final previews = SystemPreviews(DevicePlatform.macos);
    FileItem pdf(String id) => FileItem.file(id: id, name: 'x.pdf', bytes: 9);
    final made = await Future.wait([
      for (final id in ['a', 'b', 'c', 'd', 'e']) previews.of(pdf(id)),
    ]);
    expect(made.map((bytes) => bytes?.length), [1, null, 1, 1, 1]);
    // Au plus deux à la fois, puis le dernier demandé d'abord.
    expect(asked, ['a', 'b', 'e', 'd', 'c']);
    expect(
      await previews.of(FileItem.file(id: 'z', name: 'a.zip', bytes: 1)),
      isNull,
    );
    expect(asked, hasLength(5));
  });
}
