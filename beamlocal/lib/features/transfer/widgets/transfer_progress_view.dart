import 'package:flutter/material.dart';

import '../../../core/storage/transfer_file.dart';
import '../../../core/transfer/transfer_models.dart';
import '../../../shared/l10n/app_text.dart';

/// Progress bar, current file and sizes while files are moving.
final class TransferProgressView extends StatelessWidget {
  const TransferProgressView({required this.progress, super.key});

  final TransferProgress? progress;

  @override
  Widget build(BuildContext context) {
    final current = progress;
    final theme = Theme.of(context);
    final fraction = current?.fraction ?? 0.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          '${(fraction * 100).floor()}%',
          textAlign: TextAlign.center,
          style: theme.textTheme.displaySmall,
        ),
        const SizedBox(height: 16),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(value: fraction, minHeight: 10),
        ),
        const SizedBox(height: 16),
        if (current == null)
          Text(
            appText(context, 'Preparing…', 'جارٍ التحضير…', 'Préparation…'),
            textAlign: TextAlign.center,
          )
        else ...<Widget>[
          Text(
            current.currentFileName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            '${current.currentFileIndex + 1} / ${current.fileCount}  ·  '
            '${formatFileSize(current.transferredBytes)} / '
            '${formatFileSize(current.totalBytes)}',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (fraction >= 1) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              appText(
                context,
                'Verifying and saving…',
                'جارٍ التحقق والحفظ…',
                'Vérification et enregistrement…',
              ),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ],
      ],
    );
  }
}
