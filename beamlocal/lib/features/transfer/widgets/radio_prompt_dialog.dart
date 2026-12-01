import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/native/app_channel.dart';
import '../../../shared/l10n/app_text.dart';

/// A popup with an icon that explains what is off and has a "Turn on" button.
/// Returns true when the radio was switched on.
Future<bool> showRadioDialog(BuildContext context, RadioIssue issue) async {
  final (IconData icon, String title, String message) = switch (issue) {
    RadioIssue.wifi => (
      Icons.wifi_off_rounded,
      appText(context, 'Wi-Fi is off', 'الواي فاي مغلق', 'Wi-Fi désactivé'),
      appText(
        context,
        'Turn on Wi-Fi for fast transfers. Without it, files go over Bluetooth, which is much slower.',
        'شغّل الواي فاي لنقل سريع. بدونه تنتقل الملفات عبر البلوتوث وهو أبطأ بكثير.',
        'Activez le Wi-Fi pour des transferts rapides. Sinon, les fichiers passent par le Bluetooth, bien plus lent.',
      ),
    ),
    RadioIssue.location => (
      Icons.location_off_rounded,
      appText(
        context,
        'Location is off',
        'الموقع مغلق',
        'Localisation désactivée',
      ),
      appText(
        context,
        'Android needs Location turned on to find nearby devices. Turn it on, then come back.',
        'يحتاج أندرويد إلى تشغيل الموقع للعثور على الأجهزة القريبة. شغّله ثم ارجع.',
        'Android a besoin de la localisation pour trouver les appareils proches. Activez-la, puis revenez.',
      ),
    ),
    RadioIssue.bluetooth => (
      Icons.bluetooth_disabled_rounded,
      appText(
        context,
        'Bluetooth is off',
        'البلوتوث مغلق',
        'Bluetooth désactivé',
      ),
      appText(
        context,
        'Turn on Bluetooth to find and connect to nearby devices.',
        'شغّل البلوتوث للعثور على الأجهزة القريبة والاتصال بها.',
        'Activez le Bluetooth pour trouver les appareils proches et vous y connecter.',
      ),
    ),
  };
  final turnOn = await showDialog<bool>(
    context: context,
    builder:
        (dialogContext) => AlertDialog(
          icon: Icon(icon, size: 40),
          title: Text(title),
          content: Text(message),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                appText(dialogContext, 'Not now', 'ليس الآن', 'Plus tard'),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                appText(dialogContext, 'Turn on', 'تشغيل', 'Activer'),
              ),
            ),
          ],
        ),
  );
  if (turnOn != true) return false;
  return enableRadio(issue);
}

/// Takes no space. A moment after the screen opens, shows the Wi-Fi popup if
/// Wi-Fi is off (Nearby would then fall back to the much slower Bluetooth).
final class WifiOffPrompt extends StatefulWidget {
  const WifiOffPrompt({super.key});

  @override
  State<WifiOffPrompt> createState() => _WifiOffPromptState();
}

final class _WifiOffPromptState extends State<WifiOffPrompt> {
  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    // Let the first-launch permission prompts finish before talking.
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;
    final on = await isWifiOn();
    if (!mounted || on) return;
    await showRadioDialog(context, RadioIssue.wifi);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
