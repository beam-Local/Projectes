import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';

import '../../core/settings/app_preferences.dart';
import '../../shared/l10n/app_text.dart';
import '../about/about_screen.dart';
import 'appearance_screen.dart';
import 'language_screen.dart';
import 'notifications_screen.dart';

final class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

final class _SettingsScreenState extends State<SettingsScreen> {
  bool _openingSubPage = false;

  Future<void> _openSubPage(Widget page) async {
    if (_openingSubPage || !mounted) return;
    setState(() => _openingSubPage = true);
    try {
      await Navigator.of(
        context,
        rootNavigator: true,
      ).push<void>(CupertinoPageRoute<void>(builder: (_) => page));
    } catch (_) {
      // Keep Settings usable if a sub-page route cannot be opened.
    } finally {
      if (mounted) setState(() => _openingSubPage = false);
    }
  }

  IconData _chevron(BuildContext context) =>
      Directionality.of(context) == TextDirection.rtl
          ? Icons.chevron_left
          : Icons.chevron_right;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(appText(context, 'Settings', 'الإعدادات', 'Paramètres')),
    ),
    body: AnimatedBuilder(
      animation: appPreferences,
      builder:
          (context, _) => ListView(
            children: <Widget>[
              _SettingsRow(
                icon: Icons.language,
                title: appText(context, 'Language', 'اللغة', 'Langue'),
                subtitle: _languageName(appPreferences.locale.languageCode),
                trailing: _chevron(context),
                onTap:
                    _openingSubPage
                        ? null
                        : () => _openSubPage(const LanguageScreen()),
              ),
              const Divider(height: 1),
              _SettingsRow(
                icon: Icons.palette_outlined,
                title: appText(context, 'Appearance', 'المظهر', 'Apparence'),
                subtitle: switch (appPreferences.themeMode) {
                  ThemeMode.system => appText(
                    context,
                    'Follow system',
                    'حسب إعدادات الجهاز',
                    'Suivre le système',
                  ),
                  ThemeMode.dark => appText(
                    context,
                    'Dark mode',
                    'الوضع الداكن',
                    'Mode sombre',
                  ),
                  ThemeMode.light => appText(
                    context,
                    'Light mode',
                    'الوضع النهاري',
                    'Mode clair',
                  ),
                },
                trailing: _chevron(context),
                onTap:
                    _openingSubPage
                        ? null
                        : () => _openSubPage(const AppearanceScreen()),
              ),
              const Divider(height: 1),
              _SettingsRow(
                icon: Icons.notifications_active_outlined,
                title: appText(
                  context,
                  'Notifications',
                  'الإشعارات',
                  'Notifications',
                ),
                subtitle: appText(
                  context,
                  'Send and receive alerts',
                  'إشعارات الإرسال والاستقبال',
                  'Alertes d’envoi et de réception',
                ),
                trailing: _chevron(context),
                onTap:
                    _openingSubPage
                        ? null
                        : () => _openSubPage(const NotificationsScreen()),
              ),
              const Divider(height: 1),
              _SettingsRow(
                icon: Icons.info_outline,
                title: appText(
                  context,
                  'About BeamLocal',
                  'حول التطبيق',
                  'À propos de BeamLocal',
                ),
                trailing: _chevron(context),
                onTap:
                    _openingSubPage
                        ? null
                        : () => _openSubPage(const AboutScreen()),
              ),
            ],
          ),
    ),
  );

  static String _languageName(String languageCode) => switch (languageCode) {
    'ar' => 'العربية',
    'fr' => 'Français',
    _ => 'English',
  };
}

final class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.trailing,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final IconData trailing;
  final VoidCallback? onTap;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: 68,
    leading: Icon(icon, size: 28),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: Icon(trailing),
    onTap: onTap,
  );
}
