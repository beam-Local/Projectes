import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/native/native_bridge.dart';
import '../../../core/storage/transfer_file.dart';
import '../../../shared/l10n/app_text.dart';
import 'picker_selection_badge.dart';

/// Formats a byte count using localized size unit labels.
String localizedPickerFileSize(BuildContext context, int bytes) {
  if (bytes < 0) {
    return '—';
  }
  final unit = bytes == 0 ? 0 : (bytes.bitLength - 1) ~/ 10;
  final index = unit.clamp(0, 4);
  final value = bytes / (1 << (index * 10));
  final units = <String>[
    appText(context, 'B', 'بايت', 'o'),
    appText(context, 'KB', 'ك.ب', 'Ko'),
    appText(context, 'MB', 'م.ب', 'Mo'),
    appText(context, 'GB', 'غ.ب', 'Go'),
    appText(context, 'TB', 'ت.ب', 'To'),
  ];
  return '${index == 0 ? value.toInt() : value.toStringAsFixed(1)} ${units[index]}';
}

/// Documents/Storage overview tab with category shortcuts, main storage card,
/// and per-category document list sub-view.
final class StorageFilesTab extends StatelessWidget {
  const StorageFilesTab({
    required this.activeCategory,
    required this.storageOverview,
    required this.loadingStorageOverview,
    required this.loadingAllFiles,
    required this.documentPickFailed,
    required this.categoryFiles,
    required this.isCategoryLoading,
    required this.isSelected,
    required this.onOpenStorageCategory,
    required this.onClearActiveCategory,
    required this.onOpenAllFilesPicker,
    required this.onToggleFile,
    super.key,
  });

  final String? activeCategory;
  final NativeStorageOverview? storageOverview;
  final bool loadingStorageOverview;
  final bool loadingAllFiles;
  final bool documentPickFailed;
  final List<TransferFile> categoryFiles;
  final bool isCategoryLoading;
  final bool Function(TransferFile file) isSelected;
  final Future<void> Function(String category) onOpenStorageCategory;
  final VoidCallback onClearActiveCategory;
  final Future<void> Function() onOpenAllFilesPicker;
  final ValueChanged<TransferFile> onToggleFile;

  static String _fileExtension(String name) =>
      name.contains('.') ? name.split('.').last.toLowerCase() : '';

  static IconData _documentIcon(TransferFile file) => switch (_fileExtension(
    file.name,
  )) {
    'jpg' ||
    'jpeg' ||
    'png' ||
    'webp' ||
    'heic' ||
    'gif' => Icons.photo_outlined,
    'mp4' || 'mov' || 'mkv' || '3gp' => Icons.video_file_outlined,
    'mp3' ||
    'm4a' ||
    'wav' ||
    'aac' ||
    'ogg' ||
    'flac' => Icons.music_note_rounded,
    'apk' => Icons.android_rounded,
    'pdf' => Icons.picture_as_pdf_outlined,
    'doc' || 'docx' || 'rtf' || 'txt' || 'epub' => Icons.description_outlined,
    'xls' || 'xlsx' => Icons.table_chart_outlined,
    'zip' ||
    'rar' ||
    '7z' ||
    'tar' ||
    'gz' ||
    'bz2' => Icons.folder_zip_outlined,
    _ => Icons.insert_drive_file_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final category = activeCategory;
    if (category != null) return _buildStorageCategory(context, category);

    final totalBytes = storageOverview?.totalBytes ?? 0;
    final availableBytes = storageOverview?.availableBytes ?? 0;
    final usedBytes = (totalBytes - availableBytes).clamp(0, totalBytes);
    final storageProgress = totalBytes <= 0 ? 0.0 : usedBytes / totalBytes;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
          child: Text(
            appText(context, 'Categories', 'الفئات', 'Catégories'),
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 4,
          childAspectRatio: 0.83,
          children: <Widget>[
            _StorageCategoryTile(
              icon: Icons.music_note_rounded,
              color: const Color(0xFF8857B8),
              label: appText(context, 'Audio', 'الصوت', 'Audio'),
              onTap: () => unawaited(onOpenStorageCategory('audio')),
            ),
            _StorageCategoryTile(
              icon: Icons.video_library_outlined,
              color: const Color(0xFFD16D4A),
              label: appText(context, 'Videos', 'مقاطع فيديو', 'Vidéos'),
              onTap: () => unawaited(onOpenStorageCategory('videos')),
            ),
            _StorageCategoryTile(
              icon: Icons.photo_outlined,
              color: const Color(0xFFCE5A83),
              label: appText(context, 'Photos', 'الصور', 'Photos'),
              onTap: () => unawaited(onOpenStorageCategory('photos')),
            ),
            _StorageCategoryTile(
              icon: Icons.folder_copy_outlined,
              color: const Color(0xFF65788C),
              label: appText(
                context,
                'All files',
                'كل الملفات',
                'Tous les fichiers',
              ),
              onTap: () => unawaited(onOpenAllFilesPicker()),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => unawaited(onOpenAllFilesPicker()),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.storage_rounded,
                        size: 28,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          appText(
                            context,
                            'Main phone storage',
                            'ذاكرة الهاتف الرئيسية',
                            'Stockage principal du téléphone',
                          ),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    storageOverview == null
                        ? appText(
                          context,
                          loadingStorageOverview
                              ? 'Checking storage…'
                              : 'Storage details unavailable',
                          loadingStorageOverview
                              ? 'جارٍ فحص التخزين…'
                              : 'تفاصيل التخزين غير متاحة',
                          loadingStorageOverview
                              ? 'Vérification du stockage…'
                              : 'Détails du stockage indisponibles',
                        )
                        : appText(
                          context,
                          '${localizedPickerFileSize(context, usedBytes)} used of ${localizedPickerFileSize(context, totalBytes)}',
                          'المستخدم ${localizedPickerFileSize(context, usedBytes)} من ${localizedPickerFileSize(context, totalBytes)}',
                          '${localizedPickerFileSize(context, usedBytes)} utilisés sur ${localizedPickerFileSize(context, totalBytes)}',
                        ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: storageProgress),
                  const SizedBox(height: 6),
                  Text(
                    appText(
                      context,
                      'Tap to view available files',
                      'اضغط لعرض الملفات المتاحة',
                      'Touchez pour afficher les fichiers disponibles',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStorageCategory(BuildContext context, String category) {
    final loading = category == 'all' ? loadingAllFiles : isCategoryLoading;
    final title = switch (category) {
      'audio' => appText(context, 'Audio', 'الصوت', 'Audio'),
      'videos' => appText(context, 'Videos', 'مقاطع فيديو', 'Vidéos'),
      'photos' => appText(context, 'Photos', 'الصور', 'Photos'),
      _ => appText(context, 'All files', 'كل الملفات', 'Tous les fichiers'),
    };
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 8, 8),
          child: Row(
            children: <Widget>[
              TextButton(
                onPressed: onClearActiveCategory,
                child: Text(
                  appText(context, 'Categories', 'الفئات', 'Catégories'),
                ),
              ),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (documentPickFailed)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              appText(
                context,
                'The file picker could not be opened. Try again.',
                'تعذر فتح منتقي الملفات. حاول مرة أخرى.',
                'Impossible d’ouvrir le sélecteur de fichiers. Réessayez.',
              ),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (loading) const LinearProgressIndicator(minHeight: 2),
        if (categoryFiles.isEmpty && !loading)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  documentPickFailed
                      ? appText(
                        context,
                        'The file picker could not be opened.',
                        'تعذر فتح منتقي الملفات.',
                        'Impossible d’ouvrir le sélecteur de fichiers.',
                      )
                      : appText(
                        context,
                        category == 'all'
                            ? 'Choose files from the All files category.'
                            : 'No files found in this category.',
                        category == 'all'
                            ? 'اختر الملفات من فئة كل الملفات.'
                            : 'لا توجد ملفات في هذه الفئة.',
                        category == 'all'
                            ? 'Choisissez des fichiers dans Tous les fichiers.'
                            : 'Aucun fichier dans cette catégorie.',
                      ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
              itemCount: categoryFiles.length,
              itemBuilder: (context, index) {
                final file = categoryFiles[index];
                final selected = isSelected(file);
                final icon = switch (file.category) {
                  TransferFileCategory.app => Icons.android_rounded,
                  TransferFileCategory.photo => Icons.photo_outlined,
                  TransferFileCategory.video => Icons.video_file_outlined,
                  TransferFileCategory.audio => Icons.music_note_rounded,
                  TransferFileCategory.document => _documentIcon(file),
                };
                return Stack(
                  children: <Widget>[
                    Card(
                      margin: const EdgeInsets.only(bottom: 6),
                      color:
                          selected
                              ? Theme.of(context).colorScheme.primaryContainer
                              : null,
                      child: ListTile(
                        onTap: () => onToggleFile(file),
                        leading: CircleAvatar(child: Icon(icon)),
                        title: Text(
                          file.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          localizedPickerFileSize(context, file.sizeBytes),
                        ),
                        trailing: const SizedBox(width: 34, height: 34),
                      ),
                    ),
                    if (selected)
                      PositionedDirectional(
                        top: 4,
                        end: 4,
                        child: PickerSelectionBadge(
                          onTap: () => onToggleFile(file),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}

final class _StorageCategoryTile extends StatelessWidget {
  const _StorageCategoryTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withAlpha(34),
                borderRadius: BorderRadius.circular(17),
              ),
              child: Icon(icon, size: 25, color: color),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    ),
  );
}
