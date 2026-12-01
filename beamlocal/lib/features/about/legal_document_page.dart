import 'package:flutter/material.dart';

import '../../shared/l10n/app_text.dart';

@immutable
final class LegalText {
  const LegalText(this.english, this.arabic, this.french);

  final String english;
  final String arabic;
  final String french;

  String resolve(BuildContext context) =>
      appText(context, english, arabic, french);
}

@immutable
final class LegalDocumentSection {
  const LegalDocumentSection({required this.heading, required this.body});

  final LegalText heading;
  final LegalText body;
}

final class LegalDocumentPage extends StatelessWidget {
  const LegalDocumentPage({
    required this.title,
    required this.sections,
    super.key,
  });

  final LegalText title;
  final List<LegalDocumentSection> sections;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: IconButton(
        tooltip: appText(context, 'Back', 'رجوع', 'Retour'),
        icon: const Icon(Icons.arrow_back),
        onPressed: () => Navigator.of(context, rootNavigator: true).maybePop(),
      ),
      title: Text(title.resolve(context)),
    ),
    body: SafeArea(
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
        itemCount: sections.length,
        separatorBuilder: (_, _) => const SizedBox(height: 24),
        itemBuilder: (context, index) {
          final section = sections[index];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                section.heading.resolve(context),
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                section.body.resolve(context),
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(height: 1.55),
              ),
            ],
          );
        },
      ),
    ),
  );
}
