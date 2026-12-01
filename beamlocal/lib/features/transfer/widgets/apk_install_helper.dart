import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../../../core/native/native_bridge.dart';
import '../../../shared/l10n/app_text.dart';

/// True when a transferred item refers to a single `.apk` file or a received
/// split-APK bundle directory.
bool isApkTransferTarget(String name, String path) {
  final lowerName = name.toLowerCase();
  final lowerPath = path.toLowerCase();
  return lowerName.endsWith('.apk') ||
      lowerPath.endsWith('.apk') ||
      lowerPath.contains('/received/bundles/') ||
      lowerPath.contains(r'\received\bundles\');
}

/// Launches the Android package installer for a received `.apk` or split-APK
/// bundle and shows localized EN/AR/FR feedback for every outcome.
Future<void> installReceivedApk(
  BuildContext context, {
  required FastFlowNativeBridge bridge,
  required String path,
}) async {
  try {
    final result = await bridge.installApkPackage(path);
    if (!context.mounted) return;
    switch (result.outcome) {
      case ApkInstallOutcome.installed:
        _showSnackBar(
          context,
          appText(
            context,
            'App installed.',
            'تم تثبيت التطبيق بنجاح.',
            'Application installée.',
          ),
        );
      case ApkInstallOutcome.permissionRequired:
        await _showNoticeDialog(
          context,
          title: appText(
            context,
            'Permission required',
            'إذن التثبيت مطلوب',
            'Autorisation requise',
          ),
          message: appText(
            context,
            'Allow BeamLocal to install apps from unknown sources in Settings, then tap Install again.',
            'اسمح لتطبيق BeamLocal بتثبيت التطبيقات في الإعدادات، ثم اضغط على تثبيت مرة أخرى.',
            'Autorisez BeamLocal à installer des applications dans les Paramètres, puis appuyez de nouveau sur Installer.',
          ),
        );
      case ApkInstallOutcome.incompatibleAbi:
        await _showNoticeDialog(
          context,
          title: appText(
            context,
            'Incompatible CPU architecture',
            'عدم توافق معمارية المعالج',
            'Architecture CPU incompatible',
          ),
          message: appText(
            context,
            'This app was built for another processor architecture (for example arm64 vs armeabi-v7a) and cannot run on this device.',
            'هذا التطبيق مبني لمعمارية معالج مختلفة (مثل arm64 مقابل armeabi-v7a) ولا يتوافق مع معالج هذا الهاتف.',
            'Cette application a été compilée pour une autre architecture de processeur (par exemple arm64 vs armeabi-v7a) et est incompatible avec ce téléphone.',
          ),
        );
      case ApkInstallOutcome.cancelled:
        _showSnackBar(
          context,
          appText(
            context,
            'Installation cancelled.',
            'تم إلغاء التثبيت.',
            'Installation annulée.',
          ),
        );
      case ApkInstallOutcome.failed:
        _showSnackBar(
          context,
          appText(
            context,
            'Could not install this app. Check that its APK files are still available.',
            'تعذر تثبيت هذا التطبيق. تحقق من توفر ملفاته.',
            'Impossible d’installer cette application. Vérifiez que ses fichiers APK sont toujours disponibles.',
          ),
        );
    }
  } on PlatformException catch (error) {
    if (!context.mounted) return;
    final message =
        error.code == 'invalid_apk_source'
            ? appText(
              context,
              'This APK package is no longer available for installation.',
              'لم تعد حزمة APK هذه متوفرة للتثبيت.',
              'Ce paquet APK n’est plus disponible pour l’installation.',
            )
            : appText(
              context,
              'Could not start the app installer.',
              'تعذر بدء مثبت التطبيقات.',
              'Impossible de lancer l’installateur d’applications.',
            );
    _showSnackBar(context, message);
  } catch (_) {
    if (!context.mounted) return;
    _showSnackBar(
      context,
      appText(
        context,
        'Could not install this app.',
        'تعذر تثبيت هذا التطبيق.',
        'Impossible d’installer cette application.',
      ),
    );
  }
}

void _showSnackBar(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<void> _showNoticeDialog(
  BuildContext context, {
  required String title,
  required String message,
}) => showDialog<void>(
  context: context,
  builder:
      (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(appText(dialogContext, 'OK', 'حسناً', 'OK')),
          ),
        ],
      ),
);
