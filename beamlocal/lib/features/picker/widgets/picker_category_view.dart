import 'package:flutter/material.dart';

import '../../../core/storage/media_scanner_service.dart';
import '../../../core/storage/transfer_file.dart';
import '../../../shared/l10n/app_text.dart';
import 'audio_list_tab.dart';
import 'media_grid_tab.dart';
import 'picker_empty_panel.dart';
import 'picker_error_panel.dart';

/// Displays error, pagination banner, empty state, audio list, or media grid
/// for a non-document file picker category.
final class PickerCategoryView extends StatelessWidget {
  const PickerCategoryView({
    required this.category,
    required this.files,
    required this.error,
    required this.isLoading,
    required this.isSelected,
    required this.onRefresh,
    required this.onLoadMore,
    required this.onOpenMediaSettings,
    required this.onToggle,
    required this.onLongPressCategory,
    super.key,
  });

  final TransferFileCategory category;
  final List<TransferFile> files;
  final Object? error;
  final bool isLoading;
  final bool Function(TransferFile file) isSelected;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onLoadMore;
  final Future<void> Function() onOpenMediaSettings;
  final ValueChanged<TransferFile> onToggle;
  final VoidCallback onLongPressCategory;

  @override
  Widget build(BuildContext context) {
    final currentError = error;
    if (currentError != null && files.isEmpty) {
      final permissionError = currentError is MediaAccessDeniedException;
      return PickerErrorPanel(
        message:
            permissionError
                ? appText(
                  context,
                  'Allow media access to view your files.',
                  'اسمح بالوصول إلى الوسائط لعرض ملفات جهازك.',
                  'Autorisez l’accès aux médias pour afficher vos fichiers.',
                )
                : appText(
                  context,
                  'Could not read these files. Please try again.',
                  'تعذرت قراءة هذه الملفات. حاول مرة أخرى.',
                  'Impossible de lire ces fichiers. Veuillez réessayer.',
                ),
        buttonText:
            permissionError
                ? appText(
                  context,
                  'Open permission settings',
                  'فتح إعدادات الأذونات',
                  'Ouvrir les paramètres',
                )
                : appText(context, 'Retry', 'إعادة المحاولة', 'Réessayer'),
        onPressed: permissionError ? onOpenMediaSettings : onRefresh,
      );
    }

    if (currentError != null) {
      return Column(
        children: <Widget>[
          MaterialBanner(
            content: Text(
              appText(
                context,
                'Could not load more files. Please try again.',
                'تعذر تحميل المزيد من الملفات. حاول مرة أخرى.',
                'Impossible de charger plus de fichiers. Veuillez réessayer.',
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: onLoadMore,
                child: Text(
                  appText(context, 'Retry', 'إعادة المحاولة', 'Réessayer'),
                ),
              ),
            ],
          ),
          Expanded(child: _buildContent()),
        ],
      );
    }

    if (files.isEmpty && !isLoading) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: <Widget>[
            SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.55,
              child: PickerEmptyPanel(
                message: appText(
                  context,
                  'No files in this category.',
                  'لا توجد ملفات متاحة في هذه الفئة.',
                  'Aucun fichier dans cette catégorie.',
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (files.isEmpty) return const SizedBox.expand();
    return _buildContent();
  }

  Widget _buildContent() {
    if (category == TransferFileCategory.audio) {
      return AudioListTab(
        files: files,
        category: category,
        isSelected: isSelected,
        onRefresh: onRefresh,
        onLoadMore: onLoadMore,
        onToggle: onToggle,
        onLongPressCategory: onLongPressCategory,
      );
    }
    return MediaGridTab(
      files: files,
      category: category,
      columns: 3,
      isSelected: isSelected,
      onRefresh: onRefresh,
      onLoadMore: onLoadMore,
      onToggle: onToggle,
      onLongPressCategory: onLongPressCategory,
    );
  }
}
