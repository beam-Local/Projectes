import 'package:flutter/material.dart';

/// Large centered icon, title and optional message used by the status pages.
final class TransferStatusPage extends StatelessWidget {
  const TransferStatusPage({
    required this.icon,
    required this.title,
    this.message,
    this.child,
    this.actions = const <Widget>[],
    super.key,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = message;
    final extra = child;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Icon(icon, size: 56, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            if (text != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                text,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (extra != null) ...<Widget>[
              const SizedBox(height: 24),
              extra,
            ],
            for (final action in actions) ...<Widget>[
              const SizedBox(height: 12),
              action,
            ],
          ],
        ),
      ),
    );
  }
}
