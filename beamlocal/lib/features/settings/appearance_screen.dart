import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/settings/app_preferences.dart';
import '../../shared/l10n/app_text.dart';
import '../../shared/widgets/swipe_back_wrapper.dart';
import 'settings_sub_page.dart';

final class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: appPreferences,
    builder:
        (context, _) => SwipeBackWrapper(
          child: SettingsSubPage(
            title: appText(context, 'Appearance', 'المظهر', 'Apparence'),
            child: ListView(
              children: <Widget>[
                _themeTile(
                  ThemeMode.system,
                  appText(
                    context,
                    'Follow system',
                    'حسب إعدادات الجهاز',
                    'Suivre le système',
                  ),
                ),
                _themeTile(
                  ThemeMode.light,
                  appText(context, 'Light mode', 'الوضع النهاري', 'Mode clair'),
                ),
                _themeTile(
                  ThemeMode.dark,
                  appText(context, 'Dark mode', 'الوضع الداكن', 'Mode sombre'),
                ),
              ],
            ),
          ),
        ),
  );

  Widget _themeTile(ThemeMode mode, String label) => RadioListTile<ThemeMode>(
    contentPadding: const EdgeInsets.symmetric(horizontal: 18),
    title: Text(label),
    value: mode,
    // RadioGroup is unavailable on the minimum Flutter 3.29 SDK.
    // ignore: deprecated_member_use
    groupValue: appPreferences.themeMode,
    // ignore: deprecated_member_use
    onChanged: (value) {
      if (value != null) unawaited(appPreferences.setThemeMode(value));
    },
  );
}
