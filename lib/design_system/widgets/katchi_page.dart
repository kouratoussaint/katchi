import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../layout.dart';
import '../palette.dart';
import '../theme.dart';

/// Page type : titre à gauche, retour pour les sous-pages, contenu limité en
/// largeur.
class KatchiPage extends StatelessWidget {
  /// Page dont le contenu défile.
  const KatchiPage({
    super.key,
    required this.title,
    this.onBack,
    this.action,
    this.flood,
    required this.children,
  }) : body = null;

  /// Page dont [body] occupe la hauteur restante et gère son défilement et
  /// ses marges.
  const KatchiPage.fill({
    super.key,
    required this.title,
    this.onBack,
    this.action,
    this.flood,
    required Widget this.body,
  }) : children = const [];

  final String title;

  /// Pour les sous-pages, absentes de la navigation.
  final VoidCallback? onBack;

  /// À droite du titre.
  final Widget? action;

  /// Couleur pleine : bleu pour ce qui part, orange pour ce qui arrive.
  final KatchiPalette? flood;
  final List<Widget> children;
  final Widget? body;

  @override
  Widget build(BuildContext context) {
    final flood = this.flood;
    if (flood == null) return _page(context);
    return Theme(
      data: buildKatchiTheme(flood),
      child: Builder(builder: _page),
    );
  }

  Widget _page(BuildContext context) {
    final wide = context.isWide;
    final side = context.pageMargin;
    final palette = context.palette;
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

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: palette.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Material(
        color: palette.page,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              constrain(_Header(title: title, onBack: onBack, action: action)),
              Expanded(
                child: body != null
                    ? constrain(body!)
                    : SingleChildScrollView(
                        child: constrain(
                          Padding(
                            padding: EdgeInsets.fromLTRB(side, 4, side, 24),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: children,
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bouton rond d'en-tête : retour, effacer.
class HeaderButton extends StatelessWidget {
  const HeaderButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onPressed,
    tooltip: tooltip,
    style: IconButton.styleFrom(
      backgroundColor: context.palette.tint,
      foregroundColor: context.palette.ink,
      fixedSize: const Size.square(48),
      shape: const RoundedRectangleBorder(borderRadius: KatchiRadius.small),
    ),
    icon: Icon(icon, size: 22),
  );
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.onBack,
    required this.action,
  });

  final String title;
  final VoidCallback? onBack;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final wide = context.isWide;
    final side = context.pageMargin;
    return Padding(
      padding: EdgeInsets.fromLTRB(side, wide ? 22 : 12, side, 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            if (onBack != null) ...[
              HeaderButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Retour',
                onPressed: onBack,
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: wide ? textTheme.headlineSmall : textTheme.titleLarge,
                ),
              ),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}
