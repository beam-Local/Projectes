import 'package:flutter/material.dart';

import '../../../core/storage/transfer_file.dart';
import '../../../core/transfer/transfer_models.dart';
import '../../../shared/l10n/app_text.dart';

/// Name this device shows to others until the user can choose one.
const String defaultDeviceName = 'BeamLocal';

/// Turns an engine failure into a message in the user's language.
String transferFailureText(BuildContext context, TransferFailure failure) =>
    switch (failure) {
      TransferFailure.permissionDenied => appText(
        context,
        'Permission was denied. Allow access to nearby devices in Settings.',
        'تم رفض الإذن. اسمح بالوصول إلى الأجهزة القريبة من الإعدادات.',
        'Permission refusée. Autorisez l’accès aux appareils à proximité dans les réglages.',
      ),
      TransferFailure.bluetoothOff => appText(
        context,
        'Bluetooth is turned off. Turn it on and try again.',
        'البلوتوث متوقف. شغّله وحاول مرة أخرى.',
        'Le Bluetooth est désactivé. Activez-le et réessayez.',
      ),
      TransferFailure.wifiOff => appText(
        context,
        'Wi-Fi is turned off. Turn it on and try again.',
        'الواي فاي متوقف. شغّله وحاول مرة أخرى.',
        'Le Wi-Fi est désactivé. Activez-le et réessayez.',
      ),
      TransferFailure.locationOff => appText(
        context,
        'Location is turned off. Turn it on and try again.',
        'خدمة الموقع متوقفة. شغّلها وحاول مرة أخرى.',
        'La localisation est désactivée. Activez-la et réessayez.',
      ),
      TransferFailure.connectionRejected => appText(
        context,
        'The other device declined the connection.',
        'رفض الجهاز الآخر الاتصال.',
        'L’autre appareil a refusé la connexion.',
      ),
      TransferFailure.connectionLost => appText(
        context,
        'The connection was lost. Move the phones closer and try again.',
        'انقطع الاتصال. قرّب الهاتفين من بعضهما وحاول مرة أخرى.',
        'La connexion a été perdue. Rapprochez les téléphones et réessayez.',
      ),
      TransferFailure.storageFull => appText(
        context,
        'There is not enough storage space.',
        'لا توجد مساحة تخزين كافية.',
        'Espace de stockage insuffisant.',
      ),
      TransferFailure.verificationFailed => appText(
        context,
        'A file was damaged during transfer. Please send it again.',
        'تضرر ملف أثناء النقل. أعد إرساله من فضلك.',
        'Un fichier a été endommagé pendant le transfert. Renvoyez-le.',
      ),
      TransferFailure.cancelled => appText(
        context,
        'The transfer was cancelled.',
        'تم إلغاء النقل.',
        'Le transfert a été annulé.',
      ),
      TransferFailure.unknown => appText(
        context,
        'Something went wrong. Please try again.',
        'حدث خطأ ما. حاول مرة أخرى.',
        'Une erreur s’est produite. Réessayez.',
      ),
    };

/// One line describing a finished transfer: count, size, time and speed.
String transferSummaryLine(BuildContext context, TransferCompleted done) {
  final seconds = done.duration.inMilliseconds / 1000;
  final perSecond = seconds <= 0 ? 0 : (done.totalBytes / seconds).round();
  final size = formatFileSize(done.totalBytes);
  final time = seconds.toStringAsFixed(1);
  final speed = formatFileSize(perSecond);
  return appText(
    context,
    '${done.fileCount} files · $size · $time s · $speed/s',
    '${done.fileCount} ملف · $size · $time ث · $speed/ث',
    '${done.fileCount} fichiers · $size · $time s · $speed/s',
  );
}
