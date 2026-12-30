import 'dart:io';
import 'dart:typed_data';

/// Lit [length] octets à partir de [start].
typedef ReadRange = Future<Uint8List> Function(int start, int length);

/// Aperçu rangé par Word, Excel, PowerPoint ou LibreOffice dans le document
/// lui-même. Souvent présent dans une présentation, rarement ailleurs.
///
/// Un document est une archive ZIP : seuls sa table et l'aperçu sont lus. Tout
/// ce qui sort de l'ordinaire donne nul, jamais une lecture démesurée.
Future<Uint8List?> officePreview(ReadRange read, int length) async {
  const tableEnd = 22;
  if (length < tableEnd) return null;
  final tailSize = length < _maxTail ? length : _maxTail;
  final tail = ByteData.sublistView(await read(length - tailSize, tailSize));
  if (tail.lengthInBytes != tailSize) return null;
  var end = tailSize - tableEnd;
  while (end >= 0 && tail.getUint32(end, Endian.little) != 0x06054b50) {
    end--;
  }
  if (end < 0) return null;
  final size = tail.getUint32(end + 12, Endian.little);
  final offset = tail.getUint32(end + 16, Endian.little);
  if (size > _maxTable || offset + size > length) return null;

  final table = await read(offset, size);
  final view = ByteData.sublistView(table);
  for (var at = 0; at + 46 <= table.length;) {
    if (view.getUint32(at, Endian.little) != 0x02014b50) return null;
    final nameSize = view.getUint16(at + 28, Endian.little);
    final next =
        at +
        46 +
        nameSize +
        view.getUint16(at + 30, Endian.little) +
        view.getUint16(at + 32, Endian.little);
    if (next > table.length) return null;
    final name = String.fromCharCodes(table, at + 46, at + 46 + nameSize);
    if (_names.contains(name.toLowerCase())) {
      return _extract(
        read,
        length,
        method: view.getUint16(at + 10, Endian.little),
        packed: view.getUint32(at + 20, Endian.little),
        bytes: view.getUint32(at + 24, Endian.little),
        offset: view.getUint32(at + 42, Endian.little),
      );
    }
    at = next;
  }
  return null;
}

const _maxTail = 22 + 0xFFFF;
const _maxTable = 4 * 1000 * 1000;
const _maxImage = 4 * 1000 * 1000;
const _names = {
  'docprops/thumbnail.jpeg',
  'docprops/thumbnail.jpg',
  'docprops/thumbnail.png',
  'thumbnails/thumbnail.png',
};

Future<Uint8List?> _extract(
  ReadRange read,
  int length, {
  required int method,
  required int packed,
  required int bytes,
  required int offset,
}) async {
  if (packed > _maxImage || bytes > _maxImage || offset + 30 > length) {
    return null;
  }
  final header = ByteData.sublistView(await read(offset, 30));
  if (header.lengthInBytes != 30 ||
      header.getUint32(0, Endian.little) != 0x04034b50) {
    return null;
  }
  final start =
      offset +
      30 +
      header.getUint16(26, Endian.little) +
      header.getUint16(28, Endian.little);
  if (start + packed > length) return null;
  final data = await read(start, packed);
  if (method == 0) return data;
  if (method != 8) return null;

  // La taille annoncée peut mentir : l'ouverture s'arrête à la limite.
  final filter = RawZLibFilter.inflateFilter(raw: true)
    ..process(data, 0, data.length);
  final image = BytesBuilder(copy: false);
  for (;;) {
    final block = filter.processed();
    if (block == null) break;
    image.add(block);
    if (image.length > _maxImage) return null;
  }
  return image.takeBytes();
}
