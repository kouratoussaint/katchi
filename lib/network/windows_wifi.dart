import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

import 'local_wifi.dart';

/// Wi-Fi de Windows, par son interface d'origine (wlanapi). Les appels peuvent
/// durer plusieurs secondes : ils se font à part de l'affichage.
class WindowsWifi implements LocalWifi {
  const WindowsWifi();

  /// Depuis Windows 11 24H2, lire la liste des Wi-Fi demande l'accord
  /// « position ». Avant, aucune question.
  static final bool _asks =
      (int.tryParse(
            RegExp(r'Build (\d+)')
                    .firstMatch(Platform.operatingSystemVersion)
                    ?.group(1) ??
                '',
          ) ??
          0) >=
      26100;

  @override
  Future<bool> canHost() async => false;

  @override
  Future<bool> canJoin() async {
    try {
      return await Isolate.run(() => _Wlan.use((wlan) => true));
    } on Object {
      return false;
    }
  }

  @override
  Future<WifiAccess> host(WifiAccess wanted, {bool fast = true}) async =>
      throw const WifiException(WifiFailure.unsupported);

  @override
  Future<void> stopHosting() async {}

  @override
  Stream<void> get hostingStopped => const Stream.empty();

  @override
  Future<WifiSight> sight() async {
    if (!await canJoin()) return WifiSight.unsupported;
    return _asks ? WifiSight.ask : WifiSight.ready;
  }

  /// La question vient avec la première lecture. Windows répond « refusé »
  /// tant que la personne n'a pas choisi : on relit donc quelques fois.
  @override
  Future<WifiSight> askSight() async {
    for (var i = 0; i < 20; i++) {
      try {
        await scan();
        return WifiSight.ready;
      } on WifiException catch (error) {
        if (error.failure != WifiFailure.permission) {
          return WifiSight.unsupported;
        }
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
    return WifiSight.denied;
  }

  @override
  Future<List<String>> scan() => Isolate.run(
    () => _Wlan.use((wlan) {
      _check(wlan.scan());
      // Windows laisse quatre secondes à la carte pour chercher.
      sleep(const Duration(seconds: 4));
      return wlan.names();
    }),
  );

  @override
  Future<void> join(WifiAccess access) => Isolate.run(
    () => _Wlan.use((wlan) => wlan.connect(access.ssid, access.passphrase)),
  );

  static void _check(int code) {
    if (code == 0) return;
    // ERROR_ACCESS_DENIED
    throw WifiException(
      code == 5 ? WifiFailure.permission : WifiFailure.failed,
    );
  }
}

/// Description du réseau attendue par Windows.
String wifiProfile(String ssid, String passphrase) {
  const escape = HtmlEscape(HtmlEscapeMode.element);
  final name = escape.convert(ssid);
  return '<?xml version="1.0"?>'
      '<WLANProfile xmlns="http://www.microsoft.com/networking/WLAN/profile/v1">'
      '<name>$name</name>'
      '<SSIDConfig><SSID><name>$name</name></SSID></SSIDConfig>'
      '<connectionType>ESS</connectionType>'
      '<connectionMode>manual</connectionMode>'
      '<MSM><security><authEncryption>'
      '<authentication>WPA2PSK</authentication>'
      '<encryption>AES</encryption><useOneX>false</useOneX>'
      '</authEncryption><sharedKey><keyType>passPhrase</keyType>'
      '<protected>false</protected>'
      '<keyMaterial>${escape.convert(passphrase)}</keyMaterial>'
      '</sharedKey></security></MSM></WLANProfile>';
}

/// WLAN_CONNECTION_PARAMETERS
final class _Connection extends Struct {
  @Int32()
  external int mode;
  external Pointer<Utf16> profile;
  external Pointer<Void> ssid;
  external Pointer<Void> stations;
  @Int32()
  external int networkType;
  @Uint32()
  external int flags;
}

/// Une liaison ouverte avec le service Wi-Fi, sur la première carte.
class _Wlan {
  _Wlan._(this._library, this._handle, this._card);

  final DynamicLibrary _library;
  final int _handle;
  final Pointer<Uint8> _card;

  // Tailles et positions fixées par wlanapi.h.
  static const _listStart = 8;
  static const _networkSize = 628;
  static const _ssidLength = 512;
  static const _ssid = 516;

  static T use<T>(T Function(_Wlan wlan) action) {
    final library = DynamicLibrary.open('wlanapi.dll');
    final open = library
        .lookupFunction<
          Uint32 Function(
            Uint32,
            Pointer<Void>,
            Pointer<Uint32>,
            Pointer<IntPtr>,
          ),
          int Function(int, Pointer<Void>, Pointer<Uint32>, Pointer<IntPtr>)
        >('WlanOpenHandle');
    final close = library
        .lookupFunction<
          Uint32 Function(IntPtr, Pointer<Void>),
          int Function(int, Pointer<Void>)
        >('WlanCloseHandle');
    final cards = library
        .lookupFunction<
          Uint32 Function(IntPtr, Pointer<Void>, Pointer<Pointer<Uint8>>),
          int Function(int, Pointer<Void>, Pointer<Pointer<Uint8>>)
        >('WlanEnumInterfaces');
    return using((arena) {
      final version = arena<Uint32>();
      final handle = arena<IntPtr>();
      if (open(2, nullptr, version, handle) != 0) {
        throw const WifiException(WifiFailure.unsupported);
      }
      try {
        final list = arena<Pointer<Uint8>>();
        if (cards(handle.value, nullptr, list) != 0) {
          throw const WifiException(WifiFailure.unsupported);
        }
        final count = list.value.cast<Uint32>().value;
        final card = arena<Uint8>(16);
        for (var i = 0; i < 16 && count > 0; i++) {
          card[i] = list.value[_listStart + i];
        }
        _free(library, list.value);
        if (count == 0) throw const WifiException(WifiFailure.unsupported);
        return action(_Wlan._(library, handle.value, card));
      } finally {
        close(handle.value, nullptr);
      }
    });
  }

  static void _free(DynamicLibrary library, Pointer<Uint8> memory) =>
      library.lookupFunction<
        Void Function(Pointer<Uint8>),
        void Function(Pointer<Uint8>)
      >('WlanFreeMemory')(memory);

  int scan() =>
      _library.lookupFunction<
        Uint32 Function(
          IntPtr,
          Pointer<Uint8>,
          Pointer<Void>,
          Pointer<Void>,
          Pointer<Void>,
        ),
        int Function(
          int,
          Pointer<Uint8>,
          Pointer<Void>,
          Pointer<Void>,
          Pointer<Void>,
        )
      >('WlanScan')(_handle, _card, nullptr, nullptr, nullptr);

  List<String> names() {
    final read = _library
        .lookupFunction<
          Uint32 Function(
            IntPtr,
            Pointer<Uint8>,
            Uint32,
            Pointer<Void>,
            Pointer<Pointer<Uint8>>,
          ),
          int Function(
            int,
            Pointer<Uint8>,
            int,
            Pointer<Void>,
            Pointer<Pointer<Uint8>>,
          )
        >('WlanGetAvailableNetworkList');
    return using((arena) {
      final list = arena<Pointer<Uint8>>();
      WindowsWifi._check(read(_handle, _card, 0, nullptr, list));
      try {
        final found = <String>{};
        final count = list.value.cast<Uint32>().value;
        for (var i = 0; i < count; i++) {
          final network = list.value + (_listStart + i * _networkSize);
          final length = (network + _ssidLength).cast<Uint32>().value;
          if (length == 0 || length > 32) continue;
          found.add(
            utf8.decode(
              (network + _ssid).asTypedList(length),
              allowMalformed: true,
            ),
          );
        }
        return found.toList();
      } finally {
        _free(_library, list.value);
      }
    });
  }

  void connect(String ssid, String passphrase) {
    final save = _library
        .lookupFunction<
          Uint32 Function(
            IntPtr,
            Pointer<Uint8>,
            Uint32,
            Pointer<Utf16>,
            Pointer<Utf16>,
            Int32,
            Pointer<Void>,
            Pointer<Uint32>,
          ),
          int Function(
            int,
            Pointer<Uint8>,
            int,
            Pointer<Utf16>,
            Pointer<Utf16>,
            int,
            Pointer<Void>,
            Pointer<Uint32>,
          )
        >('WlanSetProfile');
    final connect = _library
        .lookupFunction<
          Uint32 Function(
            IntPtr,
            Pointer<Uint8>,
            Pointer<_Connection>,
            Pointer<Void>,
          ),
          int Function(int, Pointer<Uint8>, Pointer<_Connection>, Pointer<Void>)
        >('WlanConnect');
    using((arena) {
      final xml = wifiProfile(ssid, passphrase).toNativeUtf16(allocator: arena);
      final reason = arena<Uint32>();
      // Pour cette personne seulement (2), sinon pour tout l'ordinateur (0).
      if (save(_handle, _card, 2, xml, nullptr, 1, nullptr, reason) != 0) {
        WindowsWifi._check(
          save(_handle, _card, 0, xml, nullptr, 1, nullptr, reason),
        );
      }
      final request = arena<_Connection>();
      request.ref
        ..mode = 0
        ..profile = ssid.toNativeUtf16(allocator: arena)
        ..ssid = nullptr
        ..stations = nullptr
        ..networkType = 1
        ..flags = 0;
      WindowsWifi._check(connect(_handle, _card, request, nullptr));
    });
  }
}
