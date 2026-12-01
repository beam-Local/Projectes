import 'package:flutter/material.dart';

/// Green check badge displayed on selected items inside picker tabs.
final class PickerSelectionBadge extends StatelessWidget {
  const PickerSelectionBadge({required this.onTap, super.key});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFF1EA765),
    shape: const CircleBorder(),
    child: InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: const SizedBox(
        width: 34,
        height: 34,
        child: Icon(Icons.check_rounded, color: Colors.white, size: 21),
      ),
    ),
  );
}
