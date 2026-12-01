import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/storage/transfer_file.dart';
import 'picker_selection_badge.dart';

/// Audio list tab with infinite pagination and selection badges.
final class AudioListTab extends StatelessWidget {
  const AudioListTab({
    required this.files,
    required this.category,
    required this.isSelected,
    required this.onRefresh,
    required this.onLoadMore,
    required this.onToggle,
    required this.onLongPressCategory,
    super.key,
  });

  final List<TransferFile> files;
  final TransferFileCategory category;
  final bool Function(TransferFile file) isSelected;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onLoadMore;
  final ValueChanged<TransferFile> onToggle;
  final VoidCallback onLongPressCategory;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: onRefresh,
    child: NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.extentAfter < 600) {
          unawaited(onLoadMore());
        }
        return false;
      },
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        itemCount: files.length,
        separatorBuilder: (_, _) => const SizedBox(height: 6),
        itemBuilder: (context, index) {
          final file = files[index];
          final selected = isSelected(file);
          final icon =
              category == TransferFileCategory.audio
                  ? Icons.music_note_rounded
                  : Icons.insert_drive_file_outlined;
          return Stack(
            children: <Widget>[
              Card(
                margin: EdgeInsets.zero,
                color:
                    selected
                        ? Theme.of(context).colorScheme.primaryContainer
                        : null,
                child: ListTile(
                  onTap: () => onToggle(file),
                  onLongPress: onLongPressCategory,
                  leading: CircleAvatar(child: Icon(icon)),
                  title: Text(
                    file.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${formatDuration(file.durationSeconds)} · ${formatFileSize(file.sizeBytes)}',
                  ),
                  trailing: const SizedBox(width: 34, height: 34),
                ),
              ),
              if (selected)
                PositionedDirectional(
                  top: 4,
                  end: 4,
                  child: PickerSelectionBadge(onTap: () => onToggle(file)),
                ),
            ],
          );
        },
      ),
    ),
  );
}
