import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/app_info.dart';

void main() {
  test('la version affichée est celle de pubspec.yaml', () {
    final version = RegExp(
      r'^version: ([\d.]+)',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(AppInfo.version, version);
  });

  test('la signature officielle est exacte', () {
    expect(AppInfo.tagline, 'Le transfert de fichiers sans frontières');
  });
}
