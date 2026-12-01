import 'package:flutter/material.dart';

/// Centered error state panel with action button inside picker tabs.
final class PickerErrorPanel extends StatelessWidget {
  const PickerErrorPanel({
    required this.message,
    required this.buttonText,
    required this.onPressed,
    super.key,
  });

  final String message;
  final String buttonText;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.folder_off_outlined, size: 42),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          FilledButton.tonal(onPressed: onPressed, child: Text(buttonText)),
        ],
      ),
    ),
  );
}
