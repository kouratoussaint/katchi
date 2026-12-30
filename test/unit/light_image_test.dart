import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/features/transfers/received_thumbs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('une image démesurée garde son icône', () async {
    final folder = await Directory.systemTemp.createTemp('katchi');
    addTearDown(() => folder.delete(recursive: true));
    final small = File('assets/icones/photo_clair.webp');
    expect(await isLightImage(small, await small.length()), isTrue);
    expect(await isLightImage(small, 41000000), isFalse);

    // PNG de quelques octets qui annonce 50 000 × 50 000 points.
    final header = ByteData(13)
      ..setUint32(0, 50000)
      ..setUint32(4, 50000)
      ..setUint8(8, 8)
      ..setUint8(9, 2);
    List<int> chunk(String type, List<int> data) {
      final body = [...type.codeUnits, ...data];
      final size = ByteData(4)..setUint32(0, data.length);
      final sum = ByteData(4)..setUint32(0, _crc(body));
      return [
        ...size.buffer.asUint8List(),
        ...body,
        ...sum.buffer.asUint8List(),
      ];
    }

    final huge = File('${folder.path}/geante.png');
    await huge.writeAsBytes([
      ...[137, 80, 78, 71, 13, 10, 26, 10],
      ...chunk('IHDR', header.buffer.asUint8List()),
      ...chunk('IDAT', zlib.encode([0, 0, 0, 0])),
      ...chunk('IEND', const []),
    ]);
    expect(await isLightImage(huge, await huge.length()), isFalse);
  });
}

int _crc(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      crc = crc & 1 == 1 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}
