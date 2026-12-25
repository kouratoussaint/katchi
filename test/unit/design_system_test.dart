import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/feature_availability.dart';
import 'package:katchi/design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05;
  final y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

void main() {
  test('la palette est celle du dossier technique', () {
    expect(KatchiColors.blue, const Color(0xFF0755D9));
    expect(KatchiColors.orange, const Color(0xFFFF8500));
    expect(KatchiColors.night, const Color(0xFF071B49));
    expect(KatchiColors.background, const Color(0xFFF4F7FC));
    expect(KatchiColors.white, const Color(0xFFFFFFFF));
    expect(KatchiColors.success, const Color(0xFF16A36A));
  });

  test('Poppins pour les titres, Inter pour les textes', () {
    final text = buildKatchiTheme().textTheme;
    expect(text.headlineMedium!.fontFamily, 'Poppins');
    expect(text.titleLarge!.fontFamily, 'Poppins');
    expect(text.bodyMedium!.fontFamily, 'Inter');
  });

  test('les textes atteignent le contraste WCAG AA (4,5:1)', () {
    final muted = Color.alphaBlend(
      KatchiColors.nightMuted,
      KatchiColors.background,
    );
    expect(_contrast(KatchiColors.white, KatchiColors.blue), greaterThan(4.5));
    expect(
      _contrast(KatchiColors.night, KatchiColors.orange),
      greaterThan(4.5),
    );
    expect(_contrast(muted, KatchiColors.background), greaterThan(4.5));
  });

  test('historique et appareils de confiance restent annoncés à venir', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(
      KatchiFeature.values.toSet().difference(
        container.read(availableFeaturesProvider),
      ),
      {KatchiFeature.history, KatchiFeature.trustedDevices},
    );
  });
}
