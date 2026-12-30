import 'dart:async';
import 'dart:io';

import 'package:katchi/core/background.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/notifications.dart';
import 'package:katchi/core/stand_by.dart';
import 'package:katchi/network/discovery/bluetooth_discovery.dart';
import 'package:katchi/network/discovery/service_discovery.dart';
import 'package:katchi/network/local_network.dart';
import 'package:katchi/network/local_wifi.dart';
import 'package:katchi/network/pairing/pairing_models.dart';
import 'package:katchi/security/device_identity.dart';
import 'package:katchi/security/secret_store.dart';

Future<LocalDevice> localDevice(
  String name, [
  DevicePlatform platform = DevicePlatform.android,
]) async => LocalDevice(
  identity: await DeviceIdentity.generate(),
  name: name,
  platform: platform,
);

/// Ce que ferait un attaquant placé entre les deux appareils : il termine
/// chaque connexion TLS avec sa propre identité et recopie les messages.
Future<SecureServerSocket> startRelay(
  DeviceIdentity attacker,
  int target,
) async {
  final server = await SecureServerSocket.bind(
    InternetAddress.loopbackIPv4,
    0,
    attacker.serverContext(),
  );
  server.listen((victim) async {
    try {
      final real = await SecureSocket.connect(
        InternetAddress.loopbackIPv4,
        target,
        onBadCertificate: (_) => true,
      );
      victim.listen(real.add, onDone: real.destroy, onError: (_) {});
      real.listen(victim.add, onDone: victim.destroy, onError: (_) {});
    } on Object {
      victim.destroy();
    }
  }, onError: (_) {});
  return server;
}

class MemoryStore implements SecretStore {
  MemoryStore({this.broken = false});

  final bool broken;
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async =>
      broken ? throw StateError('trousseau indisponible') : values[key];

  @override
  Future<void> write(String key, String value) async =>
      broken ? throw StateError('trousseau indisponible') : values[key] = value;
}

class FakeNetwork implements LocalNetwork {
  FakeNetwork([this.current = const ['127.0.0.1']]);

  List<String> current;

  @override
  Future<List<String>> addresses() async => current;
}

/// Réseau local en mémoire partagé par plusieurs appareils de test.
class FakeLan {
  final services = <String, ServiceRecord>{};
  final _changes = StreamController<DiscoveryEvent>.broadcast();

  void add(ServiceRecord record) {
    services[record.name] = record;
    _changes.add(ServiceFound(record));
  }

  void emit(DiscoveryEvent event) => _changes.add(event);

  void remove(String name) {
    if (services.remove(name) != null) _changes.add(ServiceLost(name));
  }
}

class FakeDiscovery implements ServiceDiscovery {
  FakeDiscovery(this.lan, {this.permissionDenied = false});

  final FakeLan lan;
  final bool permissionDenied;

  @override
  Future<ServiceHandle> advertise(ServiceRecord record) async {
    if (permissionDenied) throw const LocalNetworkDenied();
    lan.add(record);
    return () async => lan.remove(record.name);
  }

  @override
  Stream<DiscoveryEvent> browse() async* {
    if (permissionDenied) throw const LocalNetworkDenied();
    for (final record in [...lan.services.values]) {
      yield ServiceFound(record);
    }
    yield* lan._changes.stream;
  }
}

class FakeNotifications implements SystemNotifications {
  final shown = <(KatchiNotification, String)>[];

  @override
  Future<void> prepare() async {}
  @override
  Future<void> show(
    KatchiNotification kind,
    String title,
    String body, {
    String? request,
  }) async {
    shown.add((kind, title));
    if (request != null) requests.add(request);
  }

  final requests = <String>[];
  final answers = StreamController<String>.broadcast();
  @override
  Stream<String> get accepted => answers.stream;
  @override
  Future<void> dismiss(KatchiNotification kind) async {}
}

class FakeBackground implements TransferBackground {
  final calls = <String>[];

  @override
  Future<void> begin(String title) async => calls.add(title);
  @override
  Future<void> progress(int percent, String text) async => calls.add(text);
  @override
  Future<void> end() async => calls.add('fin');
}

/// Écoute hors de l'écran, telle qu'Android la permet.
class FakeStandBy implements StandBy {
  FakeStandBy({this.allowed = true});

  final bool allowed;
  final calls = <String>[];
  final stops = StreamController<void>.broadcast();

  @override
  Stream<void> get stopped => stops.stream;
  @override
  Future<bool> begin(String title, String text) async {
    calls.add(title);
    return allowed;
  }

  @override
  Future<void> end() async => calls.add('fin');
  @override
  Future<bool> leave() async {
    calls.add('derrière');
    return allowed;
  }
}

/// Point d'accès simulé. [onHost] et [onJoin] changent l'état du réseau.
class FakeWifi implements LocalWifi {
  FakeWifi({
    this.hostable = false,
    this.joinable = false,
    this.failure,
    this.onHost,
    this.onJoin,
    this.view = WifiSight.unsupported,
    this.around = const [],
    this.keepsName = false,
  });

  static const access = WifiAccess(
    ssid: 'AndroidShare_4821',
    passphrase: 'motdepasse 9',
  );

  final bool hostable;
  final bool joinable;
  WifiFailure? failure;
  final void Function()? onHost;
  final void Function()? onJoin;
  WifiSight view;
  List<String> around;

  /// Vrai si le système accepte le nom demandé par KATCHI.
  final bool keepsName;
  final stopped = StreamController<void>.broadcast();
  final joined = <WifiAccess>[];
  bool hosting = false;

  /// Créations demandées, vrai pour le 5 GHz.
  final asked = <bool>[];

  @override
  Future<bool> canHost() async => hostable;
  @override
  Future<bool> canJoin() async => joinable;
  @override
  Stream<void> get hostingStopped => stopped.stream;
  @override
  Future<WifiSight> sight() async => view;
  @override
  Future<WifiSight> askSight() async => view = WifiSight.ready;
  @override
  Future<List<String>> scan() async => around;
  @override
  Future<WifiAccess> host(WifiAccess wanted, {bool fast = true}) async {
    if (failure case final failure?) throw WifiException(failure);
    hosting = true;
    asked.add(fast);
    onHost?.call();
    final made = keepsName ? wanted : access;
    return WifiAccess(ssid: made.ssid, passphrase: made.passphrase, fast: fast);
  }

  @override
  Future<void> stopHosting() async => hosting = false;

  @override
  Future<void> join(WifiAccess access) async {
    if (failure case final failure?) throw WifiException(failure);
    joined.add(access);
    onJoin?.call();
  }
}

/// Fiches Bluetooth à portée, relues comme le ferait le vrai système.
class FakeBluetooth implements BluetoothDiscovery {
  FakeBluetooth({FakeLan? air, this.status = BluetoothStatus.ready})
    : air = air ?? FakeLan();

  final FakeLan air;
  BluetoothStatus status;

  @override
  Future<BluetoothStatus> authorize() async => status;

  @override
  Future<ServiceHandle> advertise(ServiceRecord record) async {
    final id = record.name.toLowerCase();
    final read = decodeBluetoothRecord(id, encodeBluetoothRecord(record))!;
    air.add(read);
    return () async => air.remove(read.name);
  }

  @override
  Stream<DiscoveryEvent> browse() async* {
    for (final record in [...air.services.values]) {
      yield ServiceFound(record);
    }
    yield* air._changes.stream;
  }
}
