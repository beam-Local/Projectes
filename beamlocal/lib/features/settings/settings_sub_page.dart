import 'package:flutter/material.dart';

import '../../shared/l10n/app_text.dart';

final class SettingsSubPage extends StatelessWidget {
  const SettingsSubPage({required this.title, required this.child, super.key});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: IconButton(
        tooltip: appText(context, 'Back', 'رجوع', 'Retour'),
        icon: const Icon(Icons.arrow_back),
        onPressed: () => Navigator.of(context, rootNavigator: true).maybePop(),
      ),
      title: Text(title),
    ),
    body: child,
  );
}
