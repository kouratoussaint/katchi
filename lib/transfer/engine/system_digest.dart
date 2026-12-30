import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';

/// SHA-256 calculé morceau par morceau.
///
/// Celui du système se sert des instructions du processeur prévues pour cela :
/// environ dix fois plus rapide que celui écrit en Dart, et moins de batterie.
abstract interface class RunningDigest {
  /// Android n'ouvre pas le sien de cette façon : voir AndroidHash.
  factory RunningDigest() {
    try {
      if (Platform.isMacOS || Platform.isIOS) return _AppleDigest();
      if (Platform.isWindows) return _WindowsDigest();
    } on Object {
      // Fonction absente de ce système.
    }
    return DartDigest();
  }

  void add(Uint8List bytes);

  /// À appeler une seule fois.
  Uint8List finish();

  /// Libère tout, même sans avoir fini.
  void dispose();
}

class DartDigest implements RunningDigest {
  final _output = _DigestSink();
  late final _input = sha256.startChunkedConversion(_output);

  @override
  void add(Uint8List bytes) => _input.add(bytes);

  @override
  Uint8List finish() {
    _input.close();
    return Uint8List.fromList(_output.value!.bytes);
  }

  @override
  void dispose() {}
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

/// Mémoire hors de Dart où passent les morceaux.
class _Bridge {
  static const _size = 256 * 1024;
  final _memory = malloc<Uint8>(_size);

  void pass(Uint8List bytes, void Function(Pointer<Uint8>, int) use) {
    for (var start = 0; start < bytes.length; start += _size) {
      final left = bytes.length - start;
      final count = left < _size ? left : _size;
      _memory.asTypedList(count).setRange(0, count, bytes, start);
      use(_memory, count);
    }
  }

  void free() => malloc.free(_memory);
}

class _AppleDigest implements RunningDigest {
  _AppleDigest() {
    _init(_state);
  }

  static final _system = DynamicLibrary.process();
  static final _init = _system
      .lookupFunction<Int32 Function(Pointer), int Function(Pointer)>(
        'CC_SHA256_Init',
      );
  static final _update = _system
      .lookupFunction<
        Int32 Function(Pointer, Pointer<Uint8>, Uint32),
        int Function(Pointer, Pointer<Uint8>, int)
      >('CC_SHA256_Update');
  static final _final = _system
      .lookupFunction<
        Int32 Function(Pointer<Uint8>, Pointer),
        int Function(Pointer<Uint8>, Pointer)
      >('CC_SHA256_Final');

  /// CC_SHA256_CTX occupe 104 octets.
  final _state = malloc<Uint64>(16);
  final _bridge = _Bridge();

  @override
  void add(Uint8List bytes) =>
      _bridge.pass(bytes, (part, count) => _update(_state, part, count));

  @override
  Uint8List finish() => using((arena) {
    final digest = arena<Uint8>(32);
    _final(digest, _state);
    return Uint8List.fromList(digest.asTypedList(32));
  });

  @override
  void dispose() {
    malloc.free(_state);
    _bridge.free();
  }
}

class _WindowsDigest implements RunningDigest {
  _WindowsDigest() {
    using((arena) {
      final made = arena<Pointer>();
      // BCRYPT_SHA256_ALG_HANDLE
      _check(_create(0x41, made, nullptr, 0, nullptr, 0, 0));
      _state = made.value;
    });
  }

  static final _system = DynamicLibrary.open('bcrypt.dll');
  static final _create = _system
      .lookupFunction<
        Int32 Function(
          IntPtr,
          Pointer<Pointer>,
          Pointer,
          Uint32,
          Pointer,
          Uint32,
          Uint32,
        ),
        int Function(int, Pointer<Pointer>, Pointer, int, Pointer, int, int)
      >('BCryptCreateHash');
  static final _update = _system
      .lookupFunction<
        Int32 Function(Pointer, Pointer<Uint8>, Uint32, Uint32),
        int Function(Pointer, Pointer<Uint8>, int, int)
      >('BCryptHashData');
  static final _final = _system
      .lookupFunction<
        Int32 Function(Pointer, Pointer<Uint8>, Uint32, Uint32),
        int Function(Pointer, Pointer<Uint8>, int, int)
      >('BCryptFinishHash');
  static final _destroy = _system
      .lookupFunction<Int32 Function(Pointer), int Function(Pointer)>(
        'BCryptDestroyHash',
      );

  late final Pointer _state;
  final _bridge = _Bridge();

  static void _check(int status) {
    if (status != 0) throw StateError('bcrypt $status');
  }

  @override
  void add(Uint8List bytes) =>
      _bridge.pass(bytes, (part, n) => _check(_update(_state, part, n, 0)));

  @override
  Uint8List finish() => using((arena) {
    final digest = arena<Uint8>(32);
    _check(_final(_state, digest, 32, 0));
    return Uint8List.fromList(digest.asTypedList(32));
  });

  @override
  void dispose() {
    _destroy(_state);
    _bridge.free();
  }
}
