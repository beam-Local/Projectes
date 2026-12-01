import 'package:flutter/material.dart';

import '../../core/settings/app_preferences.dart';
import '../../shared/l10n/app_text.dart';
import '../../shared/widgets/swipe_back_wrapper.dart';
import 'settings_sub_page.dart';

final class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: appPreferences,
    builder:
        (context, _) => SwipeBackWrapper(
          child: SettingsSubPage(
            title: appText(
              context,
              'Notifications',
              'الإشعارات',
              'Notifications',
            ),
            child: ListView(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Text(
                    appText(
                      context,
                      'While files are moving, Android shows a notification so the transfer keeps running. Choose whether it shows the live progress.',
                      'أثناء نقل الملفات، يعرض أندرويد إشعاراً ليستمر النقل. اختر هل يعرض التقدم المباشر.',
                      'Pendant le transfert, Android affiche une notification pour qu’il continue. Choisissez si elle affiche la progression en direct.',
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                  title: Text(
                    appText(
                      context,
                      'Send progress notification',
                      'إشعار تقدم الإرسال',
                      'Notification de progression d’envoi',
                    ),
                  ),
                  value: appPreferences.sendNotifications,
                  onChanged: appPreferences.setSendNotifications,
                ),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                  title: Text(
                    appText(
                      context,
                      'Receive progress notification',
                      'إشعار تقدم الاستقبال',
                      'Notification de progression de réception',
                    ),
                  ),
                  value: appPreferences.receiveNotifications,
                  onChanged: appPreferences.setReceiveNotifications,
                ),
              ],
            ),
          ),
        ),
  );
}
