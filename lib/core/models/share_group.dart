import 'dart:typed_data';

import 'device.dart';

/// Appareil d'un groupe, désigné par son empreinte.
class GroupMember {
  const GroupMember({required this.device, required this.fingerprint});

  final Device device;
  final Uint8List fingerprint;
}

/// Personnes à qui partager d'un coup.
class ShareGroup {
  const ShareGroup({
    required this.id,
    required this.name,
    required this.members,
  });

  /// Appareils d'un groupe, créateur compris.
  static const maxMembers = 20;
  static const maxNameLength = 24;

  final String id;
  final String name;

  /// Le créateur est toujours le premier.
  final List<GroupMember> members;

  Device get owner => members.first.device;

  bool contains(String deviceId) =>
      members.any((member) => member.device.id == deviceId);
}
