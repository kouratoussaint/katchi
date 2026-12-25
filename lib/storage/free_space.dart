import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Espace libre du disque qui contient [path], ou nul si on ne peut pas le
/// savoir avec certitude.
///
/// Sur les systèmes Apple, la valeur brute ignore l'espace que le système
/// libère à la demande : elle ferait refuser des transferts possibles.
int? freeSpace(String path) {
  try {
    if (Platform.isWindows) return _windows(path);
    if (Platform.isAndroid || Platform.isLinux) return _unix(path);
  } on Object {
    // Bibliothèque système différente de celle attendue.
  }
  return null;
}

int? _windows(String path) {
  final query = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<
        Int32 Function(
          Pointer<Utf16>,
          Pointer<Uint64>,
          Pointer<Void>,
          Pointer<Void>,
        ),
        int Function(
          Pointer<Utf16>,
          Pointer<Uint64>,
          Pointer<Void>,
          Pointer<Void>,
        )
      >('GetDiskFreeSpaceExW');
  return using((arena) {
    final free = arena<Uint64>();
    final ok = query(
      path.toNativeUtf16(allocator: arena),
      free,
      nullptr,
      nullptr,
    );
    return ok == 0 ? null : free.value;
  });
}

int? _unix(String path) {
  // Disposition de « struct statvfs » vérifiée en 64 bits seulement.
  if (sizeOf<IntPtr>() != 8) return null;
  final query = DynamicLibrary.process()
      .lookupFunction<
        Int32 Function(Pointer<Utf8>, Pointer<Uint64>),
        int Function(Pointer<Utf8>, Pointer<Uint64>)
      >('statvfs');
  return using((arena) {
    final info = arena<Uint64>(64);
    if (query(path.toNativeUtf8(allocator: arena), info) != 0) return null;
    // f_frsize * f_bavail.
    return info[1] * info[4];
  });
}
