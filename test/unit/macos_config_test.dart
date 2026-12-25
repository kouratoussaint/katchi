import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Impeller reste désactivé sur macOS (flutter/flutter#185394)', () {
    final plist = File('macos/Runner/Info.plist').readAsStringSync();
    expect(plist, matches(RegExp(r'<key>FLTEnableImpeller</key>\s*<false/>')));
  });
}
