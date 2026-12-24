import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('l’application ne contient ni catalogue ni donnée d’exemple', () {
    final forbidden = RegExp(
      r'catalogue/|iPhone de Jo|Android de Ama|Mon PC|vacances',
    );
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    expect(files, isNotEmpty);
    for (final file in files) {
      expect(
        forbidden.hasMatch(file.readAsStringSync()),
        isFalse,
        reason: file.path,
      );
    }
  });
}
