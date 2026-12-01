import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/storage/transfer_file.dart';
import '../../../core/storage/transfer_history_store.dart';
import '../../../shared/l10n/app_text.dart';
import '../../transfer/widgets/apk_install_helper.dart';

/// Shows a dialog displaying the bit-for-bit SHA-256 verification details of a
/// verified transfer entry.
Future<void> showIntegrityCertificateDialog(
  BuildContext context,
  TransferHistoryEntry entry,
) async {
  final digest = entry.sha256;
  if (!entry.isVerified || digest == null) return;
  await showDialog<void>(
    context: context,
    builder:
        (dialogContext) => AlertDialog(
          title: Text(
            appText(
              dialogContext,
              'Integrity certificate',
              'شهادة سلامة البيانات',
              'Certificat d’intégrité',
            ),
          ),
          content: SelectableText(
            '${appText(dialogContext, 'BeamLocal verified this file bit-for-bit.', 'تحقق BeamLocal من الملف بتطابق كامل.', 'BeamLocal a vérifié ce fichier bit à bit.')}\n\n'
            '${appText(dialogContext, 'File', 'الملف', 'Fichier')}: ${entry.name}\n'
            '${appText(dialogContext, 'SHA-256', 'SHA-256', 'SHA-256')}:\n$digest\n\n'
            '${appText(dialogContext, 'Size', 'الحجم', 'Taille')}: ${formatFileSize(entry.sizeBytes)}\n'
            '${appText(dialogContext, 'Completed', 'اكتمل', 'Terminé')}: ${_formatDate(entry.completedAt)}',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(appText(dialogContext, 'Close', 'إغلاق', 'Fermer')),
            ),
          ],
        ),
  );
}

/// Recent transfer history card with verified integrity badge and file open
/// or APK install action for received items.
final class RecentTransferCard extends StatelessWidget {
  const RecentTransferCard({
    required this.entry,
    required this.onOpen,
    super.key,
  });

  final TransferHistoryEntry entry;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final isApk = isApkTransferTarget(entry.name, entry.path);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          child: Icon(
            isApk ? Icons.android_rounded : Icons.insert_drive_file_outlined,
          ),
        ),
        title: Text(entry.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '${appText(context, entry.isReceived ? 'Received' : 'Sent', entry.isReceived ? 'مستلم' : 'مرسل', entry.isReceived ? 'Reçu' : 'Envoyé')} · ${_ltr(formatFileSize(entry.sizeBytes))} · ${_ltr(_formatDate(entry.completedAt))}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (entry.isVerified) ...<Widget>[
              const SizedBox(height: 5),
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap:
                    () => unawaited(showIntegrityCertificateDialog(context, entry)),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1EA765),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  child: Text(
                    appText(
                      context,
                      'Verified 100% Bit-for-Bit',
                      'تم التحقق ١٠٠٪ بتطابق كامل',
                      'Vérifié à 100 % bit à bit',
                    ),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        trailing:
            entry.isReceived
                ? IconButton(
                  tooltip:
                      isApk
                          ? appText(
                            context,
                            'Install app',
                            'تثبيت التطبيق',
                            'Installer l’application',
                          )
                          : appText(
                            context,
                            'Open file',
                            'فتح الملف',
                            'Ouvrir le fichier',
                          ),
                  onPressed: onOpen,
                  icon: Icon(
                    isApk
                        ? Icons.install_mobile_rounded
                        : Icons.folder_open_outlined,
                  ),
                )
                : null,
        onTap: entry.isReceived ? onOpen : null,
      ),
    );
  }
}

String _formatDate(DateTime date) {
  final local = date.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$day/$month · $hour:$minute';
}

/// Keeps a number/date/unit chunk (e.g. "16.9 MB") together and left-to-right
/// when it sits inside Arabic (right-to-left) text.
String _ltr(String value) => '\u2066$value\u2069';
