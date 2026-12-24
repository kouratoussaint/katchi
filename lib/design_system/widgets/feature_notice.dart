import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/feature_availability.dart';
import '../colors.dart';
import '../layout.dart';

/// Prévient qu'une fonction n'est pas encore livrée. Disparaît d'elle-même
/// lorsque la fonction rejoint [availableFeaturesProvider].
class FeatureNotice extends ConsumerWidget {
  const FeatureNotice({
    super.key,
    required this.feature,
    required this.message,
  });

  final KatchiFeature feature;
  final String message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(availableFeaturesProvider).contains(feature)) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: const BoxDecoration(
        color: KatchiColors.orangeTint,
        borderRadius: KatchiRadius.small,
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 20,
            color: KatchiColors.night,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}
