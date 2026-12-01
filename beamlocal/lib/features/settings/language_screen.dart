import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/settings/app_preferences.dart';
import '../../shared/l10n/app_text.dart';
import '../../shared/widgets/swipe_back_wrapper.dart';
import 'settings_sub_page.dart';

final class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: appPreferences,
    builder:
        (context, _) => SwipeBackWrapper(
          child: SettingsSubPage(
            title: appText(context, 'Language', 'اللغة', 'Langue'),
            child: ListView(
              children: <Widget>[
                for (final option in const <(String, String)>[
                  ('en', 'English'),
                  ('ar', 'العربية'),
                  ('fr', 'Français'),
                ])
                  RadioListTile<String>(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                    title: Text(option.$2),
                    value: option.$1,
                    // RadioGroup is unavailable on the minimum Flutter 3.29 SDK.
                    // ignore: deprecated_member_use
                    groupValue: appPreferences.locale.languageCode,
                    // ignore: deprecated_member_use
                    onChanged: (value) {
                      if (value != null) {
                        unawaited(appPreferences.setLocale(Locale(value)));
                      }
                    },
                  ),
              ],
            ),
          ),
        ),
  );
}
