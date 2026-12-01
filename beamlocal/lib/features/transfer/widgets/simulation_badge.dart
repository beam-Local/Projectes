import 'package:flutter/material.dart';

import '../../../core/transfer/transfer_service_provider.dart';
import '../../../shared/l10n/app_text.dart';

/// Small chip telling the tester that no real transfer is happening.
final class SimulationBadge extends StatelessWidget {
  const SimulationBadge({super.key});

  @override
  Widget build(BuildContext context) {
    if (!isTransferSimulated) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 12),
      child: Chip(
        avatar: const Icon(Icons.science_outlined, size: 18),
        label: Text(
          appText(context, 'Simulation', 'محاكاة', 'Simulation'),
        ),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}
