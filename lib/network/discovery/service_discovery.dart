import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bonsoir/bonsoir.dart';

import '../../core/models/device.dart';
import '../../security/handshake.dart';
import '../local_network.dart';

/// Service annoncé sur le réseau local. Une annonce n'est qu'un indice :
/// l'appareil n'est affiché qu'après une connexion réussie.
class ServiceRecord {
  const ServiceRecord({
    required this.name,
    required this.port,
    required this.platform,
    this.addresses = const [],
  });

  final String name;
  final int port;
  final DevicePlatform platform;
  final List<String> addresses;
}

sealed class DiscoveryEvent {
  const DiscoveryEvent();
}

/// La recherche a réellement démarré.
class DiscoveryStarted extends DiscoveryEvent {
  const DiscoveryStarted();
}

/// Le système attend la réponse de l'utilisateur, ou a déjà refusé : iOS et
/// macOS ne font pas la différence. La recherche reprend seule après accord.
class LocalNetworkPending extends DiscoveryEvent {
  const LocalNetworkPending();
}

class ServiceFound extends DiscoveryEvent {
  const ServiceFound(this.record);

  final ServiceRecord record;
}

class ServiceLost extends DiscoveryEvent {
  const ServiceLost(this.name);

  final String name;
}

/// Le système bloque l'accès au réseau local.
class LocalNetworkDenied implements Exception {
  const LocalNetworkDenied();
}

typedef ServiceHandle = Future<void> Function();

abstract interface class ServiceDiscovery {
  /// Annonce [record] jusqu'à l'appel de la fonction renvoyée.
  Future<ServiceHandle> advertise(ServiceRecord record);

  /// Cherche tant que le flux est écouté.
  Stream<DiscoveryEvent> browse();
}

/// mDNS/DNS-SD avec les interfaces natives de chaque système.
class BonsoirServiceDiscovery implements ServiceDiscovery {
  const BonsoirServiceDiscovery();

  static const type = '_katchi._tcp';
  static const _startTimeout = Duration(seconds: 15);

  /// Temps laissé pour lire et accepter la question du système.
  static const _applePermissionTimeout = Duration(minutes: 2);
  static const _appleSilence = Duration(seconds: 3);

  static bool get _isApple => Platform.isIOS || Platform.isMacOS;

  @override
  Future<ServiceHandle> advertise(ServiceRecord record) async {
    final broadcast = BonsoirBroadcast(
      printLogs: false,
      service: BonsoirService(
        name: mdnsName(record.name),
        type: type,
        port: record.port,
        attributes: recordAttributes(record),
      ),
    );
    await broadcast.initialize();
    final started = Completer<void>();
    final subscription = broadcast.eventStream!.listen(
      (event) {
        // ignore: avoid_print
        print('ANNONCE ${event.runtimeType} ${event.service?.toJson()}');
        if (event is BonsoirBroadcastStartedEvent && !started.isCompleted) {
          started.complete();
        }
      },
      onError: (Object error) {
        if (!started.isCompleted) started.completeError(error);
      },
    );
    Future<void> stop() async {
      await subscription.cancel();
      if (!broadcast.isStopped) await broadcast.stop();
    }

    try {
      await broadcast.start();
      await started.future.timeout(
        _isApple ? _applePermissionTimeout : _startTimeout,
      );
      return stop;
    } on Object {
      await stop().catchError((_) {});
      // Sur iOS et macOS, un refus se traduit par une erreur ou un silence.
      if (_isApple) throw const LocalNetworkDenied();
      rethrow;
    }
  }

  @override
  Stream<DiscoveryEvent> browse() {
    final discovery = BonsoirDiscovery(printLogs: false, type: type);
    late final StreamController<DiscoveryEvent> controller;
    StreamSubscription<BonsoirDiscoveryEvent>? subscription;
    Timer? silence;

    void add(BonsoirService service) {
      final record = parseRecord(
        name: service.name,
        port: service.port,
        hostAddresses: service.hostAddresses,
        attributes: service.attributes,
      );
      if (record != null) controller.add(ServiceFound(record));
    }

    void handle(BonsoirDiscoveryEvent event) {
      // ignore: avoid_print
      print('BRUT ${event.runtimeType} ${event.service?.toJson()}');
      if (controller.isClosed) return;
      switch (event) {
        case BonsoirDiscoveryStartedEvent():
          silence?.cancel();
          controller.add(const DiscoveryStarted());
        case BonsoirDiscoveryServiceFoundEvent(:final service):
          // Sur Apple, l'annonce est lisible sans attendre la résolution.
          add(service);
          discovery.serviceResolver.resolveService(service);
        case BonsoirDiscoveryServiceResolvedEvent(:final service) ||
            BonsoirDiscoveryServiceUpdatedEvent(:final service):
          add(service);
        case BonsoirDiscoveryServiceLostEvent(:final service):
          controller.add(ServiceLost(service.name));
        default:
          break;
      }
    }

    controller = StreamController<DiscoveryEvent>(
      onListen: () async {
        try {
          await discovery.initialize();
          subscription = discovery.eventStream!.listen(
            handle,
            onError: (Object error) {
              if (!controller.isClosed) controller.addError(error);
            },
          );
          if (_isApple) {
            silence = Timer(_appleSilence, () {
              if (!controller.isClosed) {
                controller.add(const LocalNetworkPending());
              }
            });
          }
          await discovery.start();
        } on Object catch (error) {
          if (!controller.isClosed) controller.addError(error);
        }
      },
      onCancel: () async {
        silence?.cancel();
        await subscription?.cancel();
        if (discovery.isReady && !discovery.isStopped) await discovery.stop();
      },
    );
    return controller.stream;
  }
}

/// Contenu de l'annonce. L'adresse et le port y figurent aussi : selon le
/// système, la résolution mDNS ne renvoie parfois qu'une adresse IPv6.
Map<String, String> recordAttributes(ServiceRecord record) => {
  'v': '$protocolVersion',
  'p': record.platform.name,
  'n': '${record.port}',
  'a': record.addresses.take(8).join(','),
};

/// Lit une annonce. Nul si elle est incomplète ou ne vient pas de KATCHI. Son
/// contenu n'est qu'un indice, vérifié ensuite par une connexion.
ServiceRecord? parseRecord({
  required String name,
  required int port,
  required List<String> hostAddresses,
  required Map<String, String> attributes,
}) {
  final platform = DevicePlatform.values.asNameMap()[attributes['p']];
  final realPort = port > 0 ? port : int.tryParse(attributes['n'] ?? '') ?? 0;
  final addresses = {
    ...hostAddresses,
    ...?attributes['a']?.split(',').take(8),
  }.where(isLocalAddress).toList();
  if (platform == null ||
      realPort <= 0 ||
      realPort > 65535 ||
      addresses.isEmpty) {
    return null;
  }
  return ServiceRecord(
    name: name,
    port: realPort,
    platform: platform,
    addresses: addresses,
  );
}

/// Un nom de service mDNS tient sur 63 octets.
String mdnsName(String name) {
  final result = StringBuffer();
  var length = 0;
  for (final rune in name.runes) {
    final character = String.fromCharCode(rune);
    length += utf8.encode(character).length;
    if (length > 60) break;
    result.write(character);
  }
  final text = result.toString().replaceAll(RegExp(r'\.+$'), '').trim();
  return text.isEmpty ? 'KATCHI' : text;
}
