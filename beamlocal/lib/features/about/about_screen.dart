import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/l10n/app_text.dart';
import '../../shared/widgets/swipe_back_wrapper.dart';
import 'privacy_policy_screen.dart';
import 'terms_of_service_screen.dart';

final class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) => SwipeBackWrapper(
    child: Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          tooltip: appText(context, 'Back', 'رجوع', 'Retour'),
          icon: const Icon(Icons.arrow_back),
          onPressed:
              () => Navigator.of(context, rootNavigator: true).maybePop(),
        ),
        title: Text(appText(context, 'About', 'حول التطبيق', 'À propos')),
      ),
      body: ListView(
        children: <Widget>[
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(
              appText(
                context,
                'App version',
                'إصدار التطبيق',
                'Version de l’application',
              ),
            ),
            subtitle: const Text('BeamLocal v1.0.0'),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: Text(
              appText(
                context,
                'Privacy Policy',
                'سياسة الخصوصية',
                'Politique de confidentialité',
              ),
            ),
            onTap:
                () => _openLegal(
                  context,
                  page: 'privacy',
                  fallback: const PrivacyPolicyScreen(),
                ),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(
              appText(
                context,
                'Terms of Service',
                'شروط الخدمة',
                'Conditions d’utilisation',
              ),
            ),
            onTap:
                () => _openLegal(
                  context,
                  page: 'terms',
                  fallback: const TermsOfServiceScreen(),
                ),
          ),
        ],
      ),
    ),
  );

  /// Opens the public web page (Arabic or English) in the browser. If it
  /// cannot be opened (for example no browser), the in-app text is shown.
  static Future<void> _openLegal(
    BuildContext context, {
    required String page,
    required Widget fallback,
  }) async {
    final isArabic = appText(context, 'en', 'ar', 'fr') == 'ar';
    final uri = Uri.parse(
      'https://beam-local.github.io/BeamLocal/$page${isArabic ? '-ar' : ''}.html',
    );
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Object {
      opened = false;
    }
    if (!opened && context.mounted) await _openPage(context, fallback);
  }

  static Future<void> _openPage(BuildContext context, Widget page) =>
      Navigator.of(
        context,
        rootNavigator: true,
      ).push<void>(CupertinoPageRoute<void>(builder: (_) => page));
}
