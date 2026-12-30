import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/device.dart';
import '../core/services.dart';
import '../features/send/media_state.dart';
import '../features/send/send_state.dart';
import 'destinations.dart';
import 'navigation.dart';

/// Raccourcis clavier des ordinateurs, avec Commande sur Mac et Ctrl sur
/// Windows : 1 à 6 pour les sections, O pour ajouter des fichiers, F pour en
/// chercher un, virgule pour les réglages.
class ShortcutHost extends ConsumerStatefulWidget {
  const ShortcutHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ShortcutHost> createState() => _ShortcutHostState();
}

class _ShortcutHostState extends ConsumerState<ShortcutHost> {
  static final _sections = {
    LogicalKeyboardKey.digit1: AppDestination.home,
    LogicalKeyboardKey.digit2: AppDestination.send,
    LogicalKeyboardKey.digit3: AppDestination.receive,
    LogicalKeyboardKey.digit4: AppDestination.transfers,
    LogicalKeyboardKey.digit5: AppDestination.devices,
    LogicalKeyboardKey.digit6: AppDestination.settings,
    LogicalKeyboardKey.comma: AppDestination.settings,
  };

  /// Sur un clavier français, les chiffres demandent Maj : la place de la
  /// touche compte, pas le caractère.
  static final _places = {
    PhysicalKeyboardKey.digit1: LogicalKeyboardKey.digit1,
    PhysicalKeyboardKey.digit2: LogicalKeyboardKey.digit2,
    PhysicalKeyboardKey.digit3: LogicalKeyboardKey.digit3,
    PhysicalKeyboardKey.digit4: LogicalKeyboardKey.digit4,
    PhysicalKeyboardKey.digit5: LogicalKeyboardKey.digit5,
    PhysicalKeyboardKey.digit6: LogicalKeyboardKey.digit6,
  };

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handle);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handle);
    super.dispose();
  }

  bool _handle(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;
    final platform = ref.read(devicePlatformProvider);
    if (platform.isMobile) return false;
    final keyboard = HardwareKeyboard.instance;
    final wanted = platform == DevicePlatform.macos
        ? keyboard.isMetaPressed && !keyboard.isControlPressed
        : keyboard.isControlPressed && !keyboard.isMetaPressed;
    if (!wanted || keyboard.isAltPressed) return false;
    // Une question à l'écran passe d'abord.
    if (Navigator.of(context, rootNavigator: true).canPop()) return false;
    final key = _places[event.physicalKey] ?? event.logicalKey;
    if (_sections[key] case final section?) {
      openSection(context, ref, section);
      return true;
    }
    if (key == LogicalKeyboardKey.keyO) {
      ref.read(sendTabProvider.notifier).show(SendTab.all);
      openSection(context, ref, AppDestination.send);
      ref.read(sendActionsProvider)?.add(SendTab.all);
      return true;
    }
    if (key == LogicalKeyboardKey.keyF) {
      openSection(context, ref, AppDestination.send);
      ref.read(searchRequestProvider.notifier).ask();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
