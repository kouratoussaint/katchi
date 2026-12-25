import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../layout.dart';
import '../palette.dart';
import 'tchi.dart';

/// Feuille montant du bas de l'écran, ou posée au centre sur ordinateur.
class KatchiSheetRoute<T> extends PopupRoute<T> {
  KatchiSheetRoute({required this.builder, this.dismissible = true});

  final WidgetBuilder builder;
  final bool dismissible;

  @override
  Color get barrierColor => const Color(0xA603102F);

  @override
  bool get barrierDismissible => dismissible;

  @override
  String get barrierLabel => 'Fermer';

  @override
  Duration get transitionDuration => const Duration(milliseconds: 340);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => _SheetFrame(child: Builder(builder: builder));

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(
        CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        ),
      ),
      child: child,
    );
  }
}

Future<T?> showKatchiSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => Navigator.of(
  context,
  rootNavigator: true,
).push(KatchiSheetRoute<T>(builder: builder));

/// Ouvre et ferme une feuille selon un état, quel que soit l'écran affiché.
class SheetHandle {
  KatchiSheetRoute<void>? _route;
  NavigatorState? _navigator;

  bool get isOpen => _route != null;

  void open(BuildContext context, WidgetBuilder builder) {
    if (isOpen) return;
    final route = _route = KatchiSheetRoute<void>(
      builder: builder,
      dismissible: false,
    );
    final navigator = _navigator = Navigator.of(context, rootNavigator: true);
    unawaited(
      navigator.push(route).then((_) {
        if (identical(_route, route)) _route = null;
      }),
    );
  }

  void close() {
    final route = _route;
    if (route == null) return;
    _route = null;
    if (route.isCurrent) {
      _navigator!.pop();
    } else if (route.isActive) {
      _navigator!.removeRoute(route);
    }
  }
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final wide = context.isWide;
    final insets = MediaQuery.viewInsetsOf(context);
    return Padding(
      padding: insets,
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: wide ? Alignment.center : Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: wide ? 440 : KatchiLayout.mobileMaxWidth,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Contenu d'une feuille : Tchi posé sur le bord, puis le message.
class SheetContent extends StatelessWidget {
  const SheetContent({
    super.key,
    required this.pose,
    required this.title,
    this.message,
    this.children = const [],
  });

  final TchiPose pose;
  final String title;
  final String? message;
  final List<Widget> children;

  static const _bird = 118.0;

  /// Hauteur dont Tchi dépasse de la feuille.
  static const _above = 106.0;

  @override
  Widget build(BuildContext context) {
    final wide = context.isWide;
    final textTheme = Theme.of(context).textTheme;
    final palette = context.palette;
    final small = MediaQuery.sizeOf(context).height < 460;
    final above = small ? 0.0 : _above;
    final radius = wide
        ? const BorderRadius.all(Radius.circular(26))
        : const BorderRadius.vertical(top: Radius.circular(28));
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: title,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Padding(
            padding: EdgeInsets.only(top: above),
            child: Material(
              color: palette.page,
              borderRadius: radius,
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  24,
                  20,
                  20 + MediaQuery.viewPaddingOf(context).bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      liveRegion: true,
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: textTheme.titleLarge,
                      ),
                    ),
                    if (message case final message?) ...[
                      const SizedBox(height: 4),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium?.copyWith(
                          color: palette.soft,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
          if (!small) Tchi(pose: pose, size: _bird),
        ],
      ),
    );
  }
}
