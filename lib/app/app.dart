import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_info.dart';
import '../design_system/design_system.dart';
import 'network_lifecycle.dart';
import 'router.dart';

class KatchiApp extends ConsumerWidget {
  const KatchiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: AppInfo.name,
      debugShowCheckedModeBanner: false,
      theme: buildKatchiTheme(),
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => NetworkLifecycle(child: child!),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
