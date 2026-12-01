import 'package:flutter/material.dart';

/// Centered empty-category message panel shown inside picker tabs.
final class PickerEmptyPanel extends StatelessWidget {
  const PickerEmptyPanel({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    ),
  );
}
