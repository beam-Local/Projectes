import 'package:flutter/material.dart';

import '../../../shared/l10n/app_text.dart';

/// Asks before abandoning a transfer that is in progress.
Future<bool> confirmCancelTransfer(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder:
        (dialogContext) => AlertDialog(
          title: Text(
            appText(
              dialogContext,
              'Cancel transfer?',
              'إلغاء النقل؟',
              'Annuler le transfert ?',
            ),
          ),
          content: Text(
            appText(
              dialogContext,
              'Files that already arrived will stay on the other phone.',
              'الملفات التي وصلت بالفعل ستبقى على الهاتف الآخر.',
              'Les fichiers déjà arrivés resteront sur l’autre téléphone.',
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                appText(dialogContext, 'Keep going', 'متابعة', 'Continuer'),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                appText(
                  dialogContext,
                  'Cancel transfer',
                  'إلغاء النقل',
                  'Annuler',
                ),
              ),
            ),
          ],
        ),
  );
  return result ?? false;
}
