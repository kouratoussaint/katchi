import 'package:material_ui/material_ui.dart';

import '../colors.dart';
import '../layout.dart';

/// Page type : titre centré avec retour sur mobile, titre à gauche et contenu
/// limité en largeur sur ordinateur.
class KatchiPage extends StatelessWidget {
  /// Page dont le contenu défile.
  const KatchiPage({
    super.key,
    required this.title,
    this.onBack,
    this.backOnWide = false,
    this.footer,
    required this.children,
  }) : body = null;

  /// Page dont [body] occupe la hauteur restante et gère son défilement et
  /// ses marges.
  const KatchiPage.fill({
    super.key,
    required this.title,
    this.onBack,
    this.backOnWide = false,
    required Widget this.body,
  }) : children = const [],
       footer = null;

  final String title;
  final VoidCallback? onBack;

  /// Vrai pour les sous-pages, absentes de la barre latérale.
  final bool backOnWide;
  final List<Widget> children;

  /// Reste visible sous le contenu, ou défile avec lui si l'écran est bas.
  final Widget? footer;
  final Widget? body;

  @override
  Widget build(BuildContext context) {
    final wide = context.isWide;
    final side = context.pageMargin;
    final pinFooter =
        footer != null &&
        MediaQuery.sizeOf(context).height >= 640 &&
        MediaQuery.textScalerOf(context).scale(1) < 1.4;
    Widget constrain(Widget child) => Align(
      alignment: wide ? Alignment.topLeft : Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth:
              (wide ? KatchiLayout.wideMaxWidth : KatchiLayout.mobileMaxWidth) +
              side * 2,
        ),
        child: child,
      ),
    );

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          constrain(
            _Header(
              title: title,
              onBack: onBack,
              wide: wide,
              showBack: onBack != null && (!wide || backOnWide),
            ),
          ),
          Expanded(
            child: body != null
                ? constrain(body!)
                : SingleChildScrollView(
                    child: constrain(
                      Padding(
                        padding: EdgeInsets.fromLTRB(side, 8, side, 28),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ...children,
                            if (footer != null && !pinFooter) ...[
                              const SizedBox(height: 20),
                              footer!,
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
          if (pinFooter)
            DecoratedBox(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: KatchiColors.border)),
              ),
              child: constrain(
                Padding(
                  padding: EdgeInsets.fromLTRB(side, 12, side, 14),
                  child: footer,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.onBack,
    required this.wide,
    required this.showBack,
  });

  final String title;
  final VoidCallback? onBack;
  final bool wide;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final back = IconButton(
      onPressed: onBack,
      tooltip: 'Retour',
      icon: const Icon(Icons.arrow_back_rounded),
    );
    if (wide) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(32, 28, 32, 12),
        child: Row(
          children: [
            if (showBack) ...[back, const SizedBox(width: 8)],
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: textTheme.headlineMedium),
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
      child: Row(
        children: [
          SizedBox(width: 48, height: 48, child: showBack ? back : null),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: textTheme.titleLarge,
              ),
            ),
          ),
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}
