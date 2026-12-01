import 'package:flutter/material.dart';

import '../../../core/storage/transfer_file.dart';
import 'picker_selection_badge.dart';

/// App tile: a fixed-size icon on top so it can never be squeezed by the
/// text, then the name and file size.
final class AppTile extends StatelessWidget {
  const AppTile({
    required this.file,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    super.key,
  });

  final TransferFile file;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = file.previewBytes;
    final name = file.name.replaceFirst(
      RegExp(r'\.apk$', caseSensitive: false),
      '',
    );
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Card(
        margin: EdgeInsets.zero,
        color: selected ? theme.colorScheme.primaryContainer : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
          child: Column(
            children: <Widget>[
              SizedBox(
                width: 60,
                height: 60,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child:
                            preview == null
                                ? ColoredBox(
                                  color:
                                      theme.colorScheme.surfaceContainerHighest,
                                  child: const Center(
                                    child: Icon(
                                      Icons.android_rounded,
                                      size: 34,
                                    ),
                                  ),
                                )
                                : Image.memory(
                                  preview,
                                  fit: BoxFit.contain,
                                  cacheWidth: 160,
                                  filterQuality: FilterQuality.medium,
                                ),
                      ),
                    ),
                    if (selected)
                      PositionedDirectional(
                        top: -6,
                        end: -6,
                        child: PickerSelectionBadge(onTap: onTap),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium,
              ),
              const SizedBox(height: 2),
              Text(
                formatFileSize(file.sizeBytes),
                textDirection: TextDirection.ltr,
                style: theme.textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
