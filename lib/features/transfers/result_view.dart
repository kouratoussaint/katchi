import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/navigation.dart';
import '../../app/router.dart';
import '../../core/format.dart';
import '../../core/models/transfer.dart';
import '../../core/services.dart';
import '../../design_system/design_system.dart';
import 'open_received.dart';
import 'received_thumbs.dart';
import 'transfers_state.dart';

/// Fin d'un partage : la fête s'il est complet, sinon ce qui s'est passé.
class ResultView extends ConsumerWidget {
  const ResultView({super.key, required this.result, required this.actions});

  final TransferRecord result;
  final TransferActions? actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sent = result.direction == TransferDirection.send;
    final completed = result.outcome == TransferOutcome.completed;
    final peer = result.peerName;
    final summary =
        '${formatFileCount(result.fileCount)}, ${formatBytes(result.bytes)}'
        '${switch (result.duration) {
          final duration? when duration.inSeconds > 0 => ', en ${formatDuration(duration)}',
          _ => '',
        }}';
    final (pose, title, message) = switch (result.outcome) {
      TransferOutcome.completed => (
        TchiPose.cheer,
        sent ? '$peer a tout reçu\u00A0!' : 'Tout est arrivé\u00A0!',
        result.savedIn == null
            ? '$summary.'
            : '$summary. C’est rangé dans ${result.savedIn}.',
      ),
      TransferOutcome.cancelled => (
        TchiPose.idle,
        'Partage arrêté',
        'Le partage avec $peer s’est arrêté avant la fin.',
      ),
      TransferOutcome.refused => (
        TchiPose.sad,
        '$peer n’a pas accepté',
        'Rien n’a été envoyé.',
      ),
      TransferOutcome.failed => (
        TchiPose.sad,
        'Ça n’a pas marché',
        (result.failure ?? TransferFailure.unknown).message,
      ),
    };
    // Ce qui est arrivé est gardé : le dire, et dire quoi faire du reste.
    final kept = !result.isPartial
        ? null
        : sent
        ? '${keptCount(result)} sont déjà chez $peer. Réessayez pour envoyer '
              'le reste.'
        : '${keptCount(result)} sont arrivés, et je les ai gardés.';
    final single = result.items.length == 1 ? result.items.single.place : null;
    void open() => openReceived(context, ref, result.items.single);
    final installable =
        !sent && result.apps > 0 && ref.watch(appLibraryProvider) != null;
    final openFolder = actions?.openReceivedFiles;
    void home() => openSection(context, ref, AppDestination.home);
    final (label, action) = switch (result.outcome) {
      TransferOutcome.completed when sent => (
        'Envoyer autre chose',
        () => openSection(context, ref, AppDestination.send),
      ),
      TransferOutcome.completed when installable => (
        result.apps == 1
            ? 'Installer l’application'
            : 'Installer les applications',
        () => context.go(AppRoutes.receivedApps),
      ),
      TransferOutcome.completed when single != null => ('Ouvrir', open),
      TransferOutcome.completed when result.items.isNotEmpty => (
        'Voir les fichiers',
        () => context.go(AppRoutes.lastShare),
      ),
      TransferOutcome.completed => (
        'Ouvrir le dossier',
        actions?.openReceivedFiles,
      ),
      _ when !sent && result.isPartial => (
        'Voir les fichiers',
        () => context.go(AppRoutes.lastShare),
      ),
      _ => ('Réessayer', actions?.retry),
    };
    // Pas deux boutons pour la même chose.
    final extras = [
      if (result.items.isNotEmpty && label != 'Voir les fichiers')
        SoftButton(
          label: result.items.length == 1 ? 'Voir le détail' : 'Voir la liste',
          onPressed: () => context.go(AppRoutes.lastShare),
        ),
      if (!sent && result.keptFiles > 0 && openFolder != null)
        if (label != 'Ouvrir le dossier')
          SoftButton(label: 'Ouvrir le dossier', onPressed: openFolder),
    ];
    final shown = sent || !completed
        ? const <SharedItem>[]
        : [
            for (final item in result.items)
              if (item.place != null) item,
          ];
    final homeButton = SoftButton(label: 'Retour à l’accueil', onPressed: home);
    final flood = !completed
        ? null
        : sent
        ? KatchiPalette.send
        : KatchiPalette.receive;
    final page = KatchiPage.fill(
      title: '',
      flood: flood,
      body: FillOrScroll(
        padding: EdgeInsets.fromLTRB(
          context.pageMargin,
          0,
          context.pageMargin,
          16,
        ),
        children: [
          Expanded(
            child: Moment(
              pose: pose,
              size: !completed
                  ? 150
                  : shown.isEmpty
                  ? 196
                  : context.isShort
                  ? 116
                  : 146,
              title: title,
              message: kept == null ? message : '$message $kept',
            ),
          ),
          if (shown.isNotEmpty) ...[
            ReceivedThumbs(shown),
            const SizedBox(height: 16),
          ],
          Center(
            child: MaxWidth(
              420,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (action != null) ...[
                    FilledButton(
                      onPressed: action,
                      child: Text(label, textAlign: TextAlign.center),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (extras.length == 1)
                    ButtonPair(first: extras.first, second: homeButton)
                  else ...[
                    if (extras.isNotEmpty) ...[
                      ButtonPair(first: extras[0], second: extras[1]),
                      const SizedBox(height: 10),
                    ],
                    homeButton,
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
    if (!completed || MediaQuery.disableAnimationsOf(context)) return page;
    return Stack(
      fit: StackFit.expand,
      children: [
        page,
        const IgnorePointer(child: ExcludeSemantics(child: _Confetti())),
      ],
    );
  }
}

/// Une seule volée, au moment de l'arrivée.
class _Confetti extends StatefulWidget {
  const _Confetti();

  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti>
    with SingleTickerProviderStateMixin {
  late final _flight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  )..forward();

  @override
  void dispose() {
    _flight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _flight,
    builder: (_, _) => CustomPaint(painter: _ConfettiPainter(_flight.value)),
  );
}

class _ConfettiPainter extends CustomPainter {
  const _ConfettiPainter(this.t);

  final double t;

  static const _colors = [
    KatchiColors.orange,
    KatchiColors.white,
    Color(0xFFFFC24D),
    Color(0xFF35B4FF),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (t == 0 || t == 1) return;
    final random = Random(7);
    final center = Offset(size.width / 2, size.height * 0.4);
    final push = 1 - pow(1 - t, 3).toDouble();
    for (var i = 0; i < 56; i++) {
      final angle = random.nextDouble() * 2 * pi;
      final reach = (0.25 + random.nextDouble() * 0.55) * size.shortestSide;
      final width = 8 + random.nextDouble() * 9;
      final turns = (random.nextDouble() - 0.5) * 14;
      canvas
        ..save()
        ..translate(
          center.dx + cos(angle) * reach * push,
          center.dy + sin(angle) * reach * push + size.height * 0.45 * t * t,
        )
        ..rotate(turns * t)
        ..drawPath(
          // Penchés, comme le point du logo.
          Path()
            ..moveTo(width * 0.3, 0)
            ..lineTo(width * 1.3, 0)
            ..lineTo(width, width * 0.7)
            ..lineTo(0, width * 0.7)
            ..close(),
          Paint()
            ..color = _colors[i % 4].withValues(
              alpha: t < 0.7 ? 1 : (1 - t) / 0.3,
            ),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
