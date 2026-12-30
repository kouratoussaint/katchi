import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/app/app.dart';
import 'package:katchi/core/incoming_share.dart';
import 'package:katchi/core/menu_bar.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/services.dart';
import 'package:katchi/core/sounds.dart';
import 'package:katchi/core/stand_by.dart';
import 'package:katchi/storage/app_library.dart';
import 'package:katchi/storage/local_store.dart';
import 'package:katchi/storage/media_library.dart';
import 'package:katchi/storage/previews.dart';

import 'network/fakes.dart';

const phone = Size(390, 844);
const desktop = Size(1280, 800);

/// Formats contrôlés : (nom, taille, agrandissement du texte).
const formats = [
  ('téléphone', phone, 1.0),
  ('petit téléphone, texte agrandi', Size(320, 568), 1.6),
  ('téléphone en paysage', Size(780, 360), 1.0),
  ('tablette', Size(768, 1024), 1.0),
  ('tablette en paysage', Size(1024, 768), 1.3),
  ('ordinateur', desktop, 1.0),
];

Future<void> pumpKatchi(
  WidgetTester tester, {
  required Size size,
  double textScale = 1,
  DevicePlatform platform = DevicePlatform.android,
  List<Override> overrides = const [],
  MediaLibrary? media,
  Previews? previews,
  AppLibrary? apps,
  FakeSounds? sounds,
  MenuBar? menuBar,
  FakeNetwork? network,
  IncomingShare? share,
  LocalStore? store,
  StandBy? standBy,
  String deviceName = 'Téléphone de test',
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      // Aucun test d'écran ne touche au vrai réseau ni au vrai trousseau.
      overrides: [
        secretStoreProvider.overrideWithValue(MemoryStore()),
        localNetworkProvider.overrideWithValue(
          network ?? FakeNetwork(const []),
        ),
        serviceDiscoveryProvider.overrideWithValue(FakeDiscovery(FakeLan())),
        devicePlatformProvider.overrideWithValue(platform),
        localStoreProvider.overrideWith(
          (_) =>
              store ??
              // La question du premier lancement a son propre test.
              (LocalStore.temporary()..saveSetting('prénom demandé', 'oui')),
        ),
        localWifiProvider.overrideWithValue(FakeWifi()),
        bluetoothDiscoveryProvider.overrideWithValue(FakeBluetooth()),
        transferBackgroundProvider.overrideWithValue(FakeBackground()),
        notificationsProvider.overrideWithValue(FakeNotifications()),
        soundPlayerProvider.overrideWithValue(sounds ?? FakeSounds()),
        mediaLibraryProvider.overrideWithValue(media),
        previewsProvider.overrideWithValue(previews),
        appLibraryProvider.overrideWithValue(apps),
        menuBarProvider.overrideWithValue(menuBar),
        incomingShareProvider.overrideWithValue(share),
        standByProvider.overrideWithValue(standBy),
        systemDeviceNameProvider.overrideWith((_) => deviceName),
        ...overrides,
      ],
      child: const KatchiApp(),
    ),
  );
  await settle(tester);
}

/// Comme pumpAndSettle, mais accepte un indicateur d'attente animé.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

/// Charge Poppins et Inter : les largeurs mesurées sont alors les vraies.
Future<void> loadFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final MapEntry(key: family, value: styles) in {
    'Poppins': ['Medium', 'SemiBold', 'Bold'],
    'Inter': ['Regular', 'Medium', 'SemiBold'],
  }.entries) {
    final loader = FontLoader(family);
    for (final style in styles) {
      loader.addFont(rootBundle.load('assets/fonts/$family-$style.ttf'));
    }
    await loader.load();
  }
  await (FontLoader(
    'KatchiIcones',
  )..addFont(rootBundle.load('assets/fonts/KatchiIcones.ttf'))).load();
}

/// Retient les sons demandés au lieu de les jouer.
class FakeSounds implements SoundPlayer {
  final played = <KatchiSound>[];

  @override
  void play(KatchiSound sound) => played.add(sound);
}
