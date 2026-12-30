import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_info.dart';
import '../core/preferences.dart';
import '../core/services.dart';
import '../design_system/design_system.dart';
import 'back_button.dart';
import 'network_lifecycle.dart';
import 'router.dart';
import 'window_scale.dart';

class KatchiApp extends ConsumerWidget {
  const KatchiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final desktop = !ref.watch(devicePlatformProvider).isMobile;
    return MaterialApp.router(
      title: AppInfo.name,
      debugShowCheckedModeBanner: false,
      theme: buildKatchiTheme(),
      darkTheme: buildKatchiTheme(KatchiPalette.night),
      themeMode: switch (ref.watch(preferencesProvider.select((p) => p.dark))) {
        DarkMode.system => ThemeMode.system,
        DarkMode.on => ThemeMode.dark,
        DarkMode.off => ThemeMode.light,
      },
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => NetworkLifecycle(
        child: desktop ? WindowScale(child: child!) : child!,
      ),
      onNavigationNotification: keepBackButton,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
