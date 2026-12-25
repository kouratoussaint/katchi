import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';

import 'models/device.dart';

/// Nom que la personne connaît de son appareil : celui de ses réglages, sinon
/// le modèle. Rien d'autre n'est lu ni transmis.
Future<String> systemDeviceName(DevicePlatform platform) async {
  final plugin = DeviceInfoPlugin();
  try {
    switch (platform) {
      case DevicePlatform.android:
        final info = await plugin.androidInfo;
        return androidDeviceName(
          name: info.name,
          manufacturer: info.manufacturer,
          model: info.model,
        );
      case DevicePlatform.ios:
        final info = await plugin.iosInfo;
        return iosDeviceName(name: info.name, modelName: info.modelName);
      case DevicePlatform.macos:
        return (await plugin.macOsInfo).computerName;
      case DevicePlatform.windows:
        return (await plugin.windowsInfo).computerName;
    }
  } on Object {
    return Platform.localHostname
        .replaceFirst(RegExp(r'\.(local|lan|home)\.?$'), '')
        .replaceAll('-', ' ');
  }
}

/// « Galaxy A54 » tel quel ; sans nom, ou si le nom n'est que la référence du
/// modèle, « Samsung SM-A546E ».
String androidDeviceName({
  required String name,
  required String manufacturer,
  required String model,
}) {
  final given = name.trim();
  if (given.isNotEmpty && given.toLowerCase() != model.toLowerCase()) {
    return given;
  }
  if (manufacturer.isEmpty ||
      model.toLowerCase().startsWith(manufacturer.toLowerCase())) {
    return model;
  }
  return '${manufacturer[0].toUpperCase()}${manufacturer.substring(1)} $model';
}

/// Depuis iOS 16, Apple ne donne plus que « iPhone » : le modèle est alors
/// plus parlant.
String iosDeviceName({required String name, required String modelName}) {
  const generic = {'iphone', 'ipad', 'ipod touch', ''};
  return generic.contains(name.trim().toLowerCase()) ? modelName : name;
}
