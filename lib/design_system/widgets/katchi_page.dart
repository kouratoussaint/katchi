import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../layout.dart';
import '../palette.dart';
import '../theme.dart';
import 'brand_waves.dart';
import 'tchi.dart';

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
    this.waves,
    this.guide,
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
    this.waves,
    this.guide,
    required Widget this.body,
  }) : children = const [];

  final String title;

  /// Pour les sous-pages, absentes de la navigation.
  final VoidCallback? onBack;

  /// À droite du titre.
  final Widget? action;

  /// Fond teinté : bleu pour ce qui part, orange pour ce qui arrive.
  final KatchiPalette? flood;
  final PageWaves? waves;

  /// Tchi et sa bulle : à côté du titre sur ordinateur, dessous sur téléphone.
  final TchiGuide? guide;
  final List<Widget> children;
  final Widget? body;

  @override
  Widget build(BuildContext context) {
    final flood = this.flood;
    if (flood == null) return _page(context);
    return Theme(
      data: buildKatchiTheme(context.palette.dark ? flood.atNight : flood),
      child: Builder(builder: _page),
    );
  }

  Widget _page(BuildContext context) {
    final wide = context.isWide;
    final side = context.pageMargin;
    final palette = context.palette;
    // En paysage, la place va au contenu.
    final low = MediaQuery.sizeOf(context).height < 520;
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
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: palette.background),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (waves case final waves?)
                Positioned.fill(child: BrandWaves(waves)),
              SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    constrain(
                      _Header(
                        title: title,
                        onBack: onBack,
                        action: action,
                        guide: wide ? guide : null,
                      ),
                    ),
                    if (guide case final guide?
                        when !wide && body != null && !low)
                      constrain(
                        Padding(
                          padding: EdgeInsets.fromLTRB(side, 0, side, 6),
                          child: guide,
                        ),
                      ),
                    Expanded(
                      child: body != null
                          ? constrain(body!)
                          : SingleChildScrollView(
                              child: constrain(
                                Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    side,
                                    4,
                                    side,
                                    24,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (guide case final guide?
                                          when !wide) ...[
                                        guide,
                                        const SizedBox(height: 12),
                                      ],
                                      ...children,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ],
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
      backgroundColor: context.palette.card,
      foregroundColor: context.palette.ink,
      side: BorderSide(color: context.palette.line),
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
    required this.guide,
  });

  final String title;
  final VoidCallback? onBack;
  final Widget? action;
  final Widget? guide;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final wide = context.isWide;
    final side = context.pageMargin;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        side,
        wide ? (guide == null ? 22 : 12) : 12,
        side,
        8,
      ),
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
            if (guide != null) SizedBox(width: 400, child: guide),
            if (guide != null && action != null) const SizedBox(width: 12),
            ?action,
          ],
        ),
      ),
    );
  }
}
