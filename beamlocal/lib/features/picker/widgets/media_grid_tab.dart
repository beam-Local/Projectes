import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/storage/transfer_file.dart';
import 'app_tile.dart';
import 'picker_selection_badge.dart';

/// Grid view tab for installed Apps, Videos, and Photos in the file picker.
final class MediaGridTab extends StatelessWidget {
  const MediaGridTab({
    required this.files,
    required this.category,
    required this.columns,
    required this.isSelected,
    required this.onRefresh,
    required this.onLoadMore,
    required this.onToggle,
    required this.onLongPressCategory,
    super.key,
  });

  final List<TransferFile> files;
  final TransferFileCategory category;
  final int columns;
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
      child: GridView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        gridDelegate:
            category == TransferFileCategory.app
                ? SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  // Icon area is fixed; text height follows the user's font size.
                  mainAxisExtent:
                      108 +
                      56 *
                          MediaQuery.textScalerOf(
                            context,
                          ).scale(1).clamp(1.0, 2.0).toDouble(),
                )
                : SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: columns == 2 ? 0.92 : 0.78,
                ),
        itemCount: files.length,
        itemBuilder: (context, index) {
          final file = files[index];
          final selected = isSelected(file);
          if (file.category == TransferFileCategory.app) {
            return AppTile(
              file: file,
              selected: selected,
              onTap: () => onToggle(file),
              onLongPress: onLongPressCategory,
            );
          }
          return InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => onToggle(file),
            onLongPress: onLongPressCategory,
            child: Card(
              clipBehavior: Clip.antiAlias,
              margin: EdgeInsets.zero,
              color:
                  selected
                      ? Theme.of(context).colorScheme.primaryContainer
                      : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        ColoredBox(
                          color:
                              Theme.of(
                                context,
                              ).colorScheme.surfaceContainerHighest,
                          child:
                              file.previewBytes == null
                                  ? const Icon(Icons.image_outlined, size: 34)
                                  : Image.memory(
                                    file.previewBytes!,
                                    fit: BoxFit.cover,
                                    cacheWidth: 160,
                                    filterQuality: FilterQuality.low,
                                  ),
                        ),
                        if (file.category == TransferFileCategory.video)
                          Center(
                            child: DecoratedBox(
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(7),
                                child: Text(
                                  formatDuration(file.durationSeconds),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (selected)
                          PositionedDirectional(
                            top: 7,
                            end: 7,
                            child: PickerSelectionBadge(
                              onTap: () => onToggle(file),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(9, 7, 9, 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          file.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatFileSize(file.sizeBytes),
                          textDirection: TextDirection.ltr,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
