import 'package:flutter/material.dart';

import '../../../core/transfer/active_transfer.dart';
import '../../../core/transfer/transfer_models.dart' show TransferDirection;
import '../../../shared/l10n/app_text.dart';

/// Shown on Home while a transfer runs without its screen (or just finished).
final class ActiveTransferBanner extends StatelessWidget {
  const ActiveTransferBanner({required this.onTap, super.key});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[
      activeTransfer,
      activeTransfer.progressNotifier,
    ]),
    builder: (context, _) {
      if (activeTransfer.isIdle) return const SizedBox.shrink();
      final theme = Theme.of(context);
      final sending = activeTransfer.direction == TransferDirection.send;
      final running = activeTransfer.isRunning;
      final progress = activeTransfer.progress;
      final IconData icon;
      final String title;
      switch (activeTransfer.stage) {
        case ActiveTransferStage.done:
          icon = Icons.check_circle_rounded;
          title = appText(
            context,
            'Transfer complete',
            'اكتمل النقل',
            'Transfert terminé',
          );
        case ActiveTransferStage.failed:
          icon = Icons.error_outline_rounded;
          title = appText(
            context,
            'Transfer stopped',
            'توقف النقل',
            'Transfert interrompu',
          );
        case ActiveTransferStage.idle || ActiveTransferStage.running:
          icon = sending ? Icons.upload_rounded : Icons.download_rounded;
          title =
              sending
                  ? appText(
                    context,
                    'Sending files…',
                    'جارٍ إرسال الملفات…',
                    'Envoi des fichiers…',
                  )
                  : appText(
                    context,
                    'Receiving files…',
                    'جارٍ استقبال الملفات…',
                    'Réception des fichiers…',
                  );
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Card(
          margin: EdgeInsets.zero,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(icon),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(title, style: theme.textTheme.titleMedium),
                      ),
                      if (running && progress != null)
                        Text('${(progress.fraction * 100).floor()}%'),
                    ],
                  ),
                  if (running) ...<Widget>[
                    const SizedBox(height: 10),
                    LinearProgressIndicator(value: progress?.fraction),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    appText(
                      context,
                      'Tap to open',
                      'اضغط للفتح',
                      'Touchez pour ouvrir',
                    ),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
