import 'package:flutter/widgets.dart';

String appText(
  BuildContext context,
  String english,
  String arabic,
  String french,
) => switch (Localizations.localeOf(context).languageCode) {
  'ar' => arabic,
  'fr' => french,
  _ => english,
};
