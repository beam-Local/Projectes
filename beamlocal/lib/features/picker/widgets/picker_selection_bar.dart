import 'package:flutter/material.dart';

import '../../../shared/l10n/app_text.dart';
import 'storage_files_tab.dart';

/// Bottom selection summary bar with "Next" action for the file picker.
final class PickerSelectionBar extends StatelessWidget {
  const PickerSelectionBar({
    required this.selectedCount,
    required this.selectedBytes,
    required this.bulkSelecting,
    required this.canContinue,
    required this.onContinue,
    super.key,
  });

  final int selectedCount;
  final int selectedBytes;
  final bool bulkSelecting;
  final bool canContinue;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Material(
      elevation: 10,
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                bulkSelecting
                    ? appText(
                      context,
                      'Selecting items…',
                      'جارٍ تحديد العناصر…',
                      'Sélection des éléments…',
                    )
                    : appText(
                      context,
                      '$selectedCount selected (${localizedPickerFileSize(context, selectedBytes)})',
                      'تم تحديد $selectedCount ملف (${localizedPickerFileSize(context, selectedBytes)})',
                      '$selectedCount sélectionné(s) (${localizedPickerFileSize(context, selectedBytes)})',
                    ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(104, 46)),
              onPressed: canContinue ? onContinue : null,
              child: Text(appText(context, 'Next', 'التالي', 'Suivant')),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Modal bottom sheet prompting to select or deselect all items in a category.
Future<bool> showPickerBulkSelectionSheet(
  BuildContext context, {
  required bool categorySelected,
}) async {
  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    builder:
        (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.select_all_rounded),
                  title: Text(
                    appText(
                      sheetContext,
                      categorySelected
                          ? 'Deselect All in This Category'
                          : 'Select All in This Category',
                      categorySelected
                          ? 'إلغاء تحديد عناصر هذه الفئة'
                          : 'تحديد كل عناصر هذه الفئة',
                      categorySelected
                          ? 'Tout désélectionner dans cette catégorie'
                          : 'Tout sélectionner dans cette catégorie',
                    ),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(true),
                ),
              ],
            ),
          ),
        ),
  );
  return confirmed == true;
}
