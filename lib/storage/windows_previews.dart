import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

/// Aperçu préparé par l'Explorateur de Windows, comme dans un dossier. Il peut
/// prendre du temps : il se fait à part de l'affichage.
Future<Uint8List?> windowsPreview(String path, int size) =>
    Isolate.run(() => _preview(path.replaceAll('/', r'\'), size));

typedef _CreateItem = int Function(
  Pointer<Utf16>,
  Pointer,
  Pointer<Uint8>,
  Pointer<Pointer>,
);
typedef _CreateItemNative = Int32 Function(
  Pointer<Utf16>,
  Pointer,
  Pointer<Uint8>,
  Pointer<Pointer>,
);

/// SIZE, deux entiers de 32 bits, tient dans un registre de 64 bits.
typedef _GetImage = int Function(Pointer, int, int, Pointer<IntPtr>);
typedef _GetImageNative = Int32 Function(
  Pointer,
  Int64,
  Int32,
  Pointer<IntPtr>,
);

/// IShellItemImageFactory, {BCC18B79-BA16-442F-80C4-8A59C30C463B}.
const _factory = [
  0x79, 0x8B, 0xC1, 0xBC, 0x16, 0xBA, 0x2F, 0x44, //
  0x80, 0xC4, 0x8A, 0x59, 0xC3, 0x0C, 0x46, 0x3B,
];

Uint8List? _preview(String path, int size) => using((arena) {
  final ole = DynamicLibrary.open('ole32.dll');
  final start = ole
      .lookupFunction<
        Int32 Function(Pointer, Uint32),
        int Function(Pointer, int)
      >('CoInitializeEx');
  final stop = ole.lookupFunction<Void Function(), void Function()>(
    'CoUninitialize',
  );
  // COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE
  if (start(nullptr, 0x2 | 0x4) < 0) return null;
  try {
    final create = DynamicLibrary.open('shell32.dll')
        .lookupFunction<_CreateItemNative, _CreateItem>(
          'SHCreateItemFromParsingName',
        );
    final id = arena<Uint8>(16)..asTypedList(16).setAll(0, _factory);
    final made = arena<Pointer>();
    final name = path.toNativeUtf16(allocator: arena);
    if (create(name, nullptr, id, made) < 0) return null;
    final item = made.value;
    // Table de l'objet : QueryInterface, AddRef, Release, GetImage.
    final table = item.cast<Pointer<Pointer<NativeType>>>().value;
    final release = table[2]
        .cast<NativeFunction<Uint32 Function(Pointer)>>()
        .asFunction<int Function(Pointer)>();
    final getImage = table[3]
        .cast<NativeFunction<_GetImageNative>>()
        .asFunction<_GetImage>();
    try {
      final bitmap = arena<IntPtr>();
      // SIIGBF_THUMBNAILONLY : une vraie vignette, jamais l'icône du type.
      if (getImage(item, size << 32 | size, 0x8, bitmap) < 0) return null;
      return _toBmp(bitmap.value, arena);
    } finally {
      release(item);
    }
  } finally {
    stop();
  }
});

/// Transforme l'image de Windows en fichier BMP, que Flutter sait lire.
Uint8List? _toBmp(int bitmap, Arena arena) {
  final gdi = DynamicLibrary.open('gdi32.dll');
  final user = DynamicLibrary.open('user32.dll');
  final describe = gdi
      .lookupFunction<
        Int32 Function(IntPtr, Int32, Pointer),
        int Function(int, int, Pointer)
      >('GetObjectW');
  final readBits = gdi
      .lookupFunction<
        Int32 Function(
          IntPtr,
          IntPtr,
          Uint32,
          Uint32,
          Pointer,
          Pointer,
          Uint32,
        ),
        int Function(int, int, int, int, Pointer, Pointer, int)
      >('GetDIBits');
  final delete = gdi.lookupFunction<Int32 Function(IntPtr), int Function(int)>(
    'DeleteObject',
  );
  final open = user.lookupFunction<IntPtr Function(IntPtr), int Function(int)>(
    'GetDC',
  );
  final close = user
      .lookupFunction<Int32 Function(IntPtr, IntPtr), int Function(int, int)>(
        'ReleaseDC',
      );
  try {
    // BITMAP : type, largeur, hauteur…
    final info = arena<Int32>(8);
    if (describe(bitmap, 32, info) == 0) return null;
    final width = info[1];
    final height = info[2].abs();
    if (width <= 0 || height <= 0 || width * height > 4000000) return null;
    // BITMAPINFOHEADER : 32 bits par point, lignes de bas en haut.
    final header = arena<Int32>(16);
    header[0] = 40;
    header[1] = width;
    header[2] = height;
    header[3] = 1 | 32 << 16;
    final pixels = arena<Uint8>(width * height * 4);
    final screen = open(0);
    final lines = readBits(screen, bitmap, 0, height, pixels, header, 0);
    close(0, screen);
    if (lines != height) return null;
    return bmpOnWhite(pixels.asTypedList(width * height * 4), width, height);
  } finally {
    delete(bitmap);
  }
}

/// BMP de 24 bits. Les points transparents deviennent blancs, sauf si l'image
/// ne dit rien de sa transparence.
@visibleForTesting
Uint8List bmpOnWhite(Uint8List bgra, int width, int height) {
  var plain = true;
  for (var i = 3; i < bgra.length && plain; i += 4) {
    plain = bgra[i] == 0;
  }
  final row = (width * 3 + 3) & ~3;
  final file = Uint8List(54 + row * height);
  final view = ByteData.sublistView(file)
    ..setUint16(0, 0x4D42, Endian.little)
    ..setUint32(2, file.length, Endian.little)
    ..setUint32(10, 54, Endian.little)
    ..setUint32(14, 40, Endian.little)
    ..setInt32(18, width, Endian.little)
    ..setInt32(22, height, Endian.little)
    ..setUint16(26, 1, Endian.little)
    ..setUint16(28, 24, Endian.little);
  assert(view.lengthInBytes == file.length);
  for (var y = 0; y < height; y++) {
    var from = y * width * 4;
    var to = 54 + y * row;
    for (var x = 0; x < width; x++, from += 4, to += 3) {
      final white = plain ? 0 : 255 - bgra[from + 3];
      for (var c = 0; c < 3; c++) {
        final value = bgra[from + c] + white;
        file[to + c] = value > 255 ? 255 : value;
      }
    }
  }
  return file;
}
