import 'dart:convert';
import 'dart:typed_data';

import '../../core/models/device.dart';
import '../../core/models/share_group.dart';
import '../../security/device_identity.dart';
import '../../security/handshake.dart';
import '../pairing/pairing_models.dart';

/// Liste des membres d'un groupe, signée par son créateur.
///
/// La signature permet à n'importe quel membre de la transmettre aux autres
/// sans pouvoir la modifier. Elle dit seulement qui est dans le groupe :
/// chaque envoi demande toujours l'accord de celui qui reçoit.
class GroupRoster {
  GroupRoster._({
    required this.group,
    required this.revision,
    required this._data,
    required this._signature,
    required this._certificate,
  });

  /// Nouvelle liste, signée par cet appareil. [others] exclut le créateur.
  factory GroupRoster.sign(
    LocalDevice owner, {
    required String id,
    required String name,
    required int revision,
    List<GroupMember> others = const [],
  }) {
    final members = [
      GroupMember(
        device: Device(
          id: fingerprintId(owner.identity.fingerprint),
          name: owner.name,
          platform: owner.platform,
        ),
        fingerprint: owner.identity.fingerprint,
      ),
      ...others,
    ];
    final data = jsonEncode({
      'id': id,
      'nom': name,
      'v': revision,
      'membres': [
        for (final member in members)
          [
            base64.encode(member.fingerprint),
            member.device.name,
            member.device.platform.name,
          ],
      ],
    });
    return GroupRoster._(
      group: ShareGroup(id: id, name: name, members: members),
      revision: revision,
      data: data,
      signature: owner.identity.sign(_signed(data)),
      certificate: owner.identity.certificate,
    );
  }

  final ShareGroup group;

  /// Augmente à chaque changement : une vieille liste ne remplace jamais une
  /// plus récente.
  final int revision;
  final String _data;
  final Uint8List _signature;
  final Uint8List _certificate;

  Uint8List get ownerFingerprint => group.members.first.fingerprint;

  static String newId() =>
      base64Url.encode(secureRandomBytes(16)).replaceAll('=', '');

  static bool isValidId(Object? id) =>
      id is String && RegExp(r'^[A-Za-z0-9_-]{22}$').hasMatch(id);

  static String? cleanName(String raw) {
    final name = cleanDeviceName(raw);
    if (name == null || name.runes.length <= ShareGroup.maxNameLength) {
      return name;
    }
    return String.fromCharCodes(name.runes.take(ShareGroup.maxNameLength))
        .trim();
  }

  /// Empêche de faire passer pour une liste une signature faite ailleurs.
  static Uint8List _signed(String data) =>
      utf8.encode('KATCHI groupe\x00$data');

  Map<String, Object?> toJson() => {
    'liste': _data,
    'sig': base64.encode(_signature),
    'cert': base64.encode(_certificate),
  };

  /// Nul si la liste est mal formée ou n'est pas signée par son créateur.
  static GroupRoster? read(Map<String, Object?> json) {
    try {
      final data = json['liste']! as String;
      final signature = base64.decode(json['sig']! as String);
      final certificate = base64.decode(json['cert']! as String);
      final content = jsonDecode(data) as Map<String, Object?>;
      final id = content['id'];
      final revision = content['v']! as int;
      final name = cleanName(content['nom']! as String);
      final rows = content['membres']! as List;
      if (!isValidId(id) ||
          name == null ||
          revision < 1 ||
          rows.isEmpty ||
          rows.length > ShareGroup.maxMembers) {
        return null;
      }
      final members = [
        for (final row in rows)
          if (row case [
            final String key,
            final String name,
            final String platform,
          ])
            _member(base64.decode(key), name, platform),
      ];
      final distinct = {for (final member in members) member.device.id};
      if (members.length != rows.length ||
          distinct.length != members.length ||
          !constantTimeEquals(
            certificateFingerprint(certificate),
            members.first.fingerprint,
          ) ||
          !verifySignature(
            certificate: certificate,
            message: _signed(data),
            signature: signature,
          )) {
        return null;
      }
      return GroupRoster._(
        group: ShareGroup(id: id! as String, name: name, members: members),
        revision: revision,
        data: data,
        signature: signature,
        certificate: certificate,
      );
    } on Object {
      return null;
    }
  }

  static GroupMember _member(Uint8List key, String name, String platform) {
    if (key.length != 32) throw const FormatException();
    return GroupMember(
      device: parsePeer({'name': name, 'platform': platform}, key),
      fingerprint: key,
    );
  }
}

/// Droit d'entrer dans un groupe, contenu dans le code affiché par son
/// créateur. Il sert à plusieurs personnes, tant que le code est à l'écran.
class GroupInvitation {
  GroupInvitation({required this.groupId, required DateTime now})
    : secret = secureRandomBytes(16),
      expiresAt = now.add(lifetime);

  static const lifetime = Duration(minutes: 10);
  static const _maxFailures = 20;

  final String groupId;
  final List<int> secret;
  final DateTime expiresAt;
  int _failures = 0;

  /// [knows] dit si l'autre appareil a prouvé qu'il connaît ce secret.
  bool admits(
    Object? groupId,
    bool Function(List<int> secret) knows,
    DateTime now,
  ) {
    if (_failures >= _maxFailures || !now.isBefore(expiresAt)) return false;
    if (groupId == this.groupId && knows(secret)) return true;
    _failures++;
    return false;
  }
}
