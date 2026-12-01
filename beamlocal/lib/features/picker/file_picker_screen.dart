import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';

import '../../core/native/native_bridge.dart';
import '../../core/storage/media_asset_session.dart';
import '../../core/storage/media_scanner_service.dart';
import '../../core/storage/transfer_file.dart';
import '../../shared/l10n/app_text.dart';
import '../send/send_screen.dart';
import 'widgets/picker_category_view.dart';
import 'widgets/picker_selection_bar.dart';
import 'widgets/storage_files_tab.dart';

final class FilePickerScreen extends StatefulWidget {
  const FilePickerScreen({super.key});

  @override
  State<FilePickerScreen> createState() => _FilePickerScreenState();
}

final class _FilePickerScreenState extends State<FilePickerScreen>
    with SingleTickerProviderStateMixin {
  final MediaScannerService _scanner = const MediaScannerService();
  late final TabController _tabs;
  final Map<TransferFileCategory, List<TransferFile>> _items =
      <TransferFileCategory, List<TransferFile>>{};
  final Set<TransferFileCategory> _loaded = <TransferFileCategory>{};
  final Set<TransferFileCategory> _loading = <TransferFileCategory>{};
  final Set<TransferFileCategory> _loadingMore = <TransferFileCategory>{};
  final Map<TransferFileCategory, Object> _errors =
      <TransferFileCategory, Object>{};
  final Map<String, TransferFile> _selected = <String, TransferFile>{};
  NativeStorageOverview? _storageOverview;
  bool _loadingStorageOverview = true;
  bool _documentPickFailed = false;
  bool _loadingAllFiles = false;
  String? _activeStorageCategory;
  List<TransferFile> _allPickedFiles = const <TransferFile>[];
  bool _openingSendScreen = false;
  bool _bulkSelecting = false;

  static const List<TransferFileCategory> _categories = <TransferFileCategory>[
    TransferFileCategory.app,
    TransferFileCategory.video,
    TransferFileCategory.photo,
    TransferFileCategory.audio,
    TransferFileCategory.document,
  ];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: _categories.length, vsync: this)
      ..addListener(_handleTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_loadCategory(TransferFileCategory.app));
      unawaited(_loadStorageOverview());
    });
  }

  void _handleTabChanged() {
    if (_tabs.indexIsChanging) return;
    unawaited(_loadCategory(_categories[_tabs.index]));
  }

  Future<void> _loadCategory(
    TransferFileCategory category, {
    bool force = false,
  }) async {
    if (_loading.contains(category) || (_loaded.contains(category) && !force)) {
      return;
    }
    if (category == TransferFileCategory.document) {
      setState(() {
        _items.putIfAbsent(category, () => <TransferFile>[]);
        _loaded.add(category);
      });
      return;
    }
    setState(() {
      _loading.add(category);
      _errors.remove(category);
    });
    try {
      final snapshot = await _scanner.loadCategory(category, refresh: force);
      if (!mounted) return;
      setState(() {
        _items[category] = snapshot.items;
        _loaded.add(category);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _errors[category] = error);
    } finally {
      if (mounted) setState(() => _loading.remove(category));
    }
  }

  Future<void> _loadMore(TransferFileCategory category) async {
    if (_loading.contains(category) ||
        _loadingMore.contains(category) ||
        !_scanner.hasMore(category)) {
      return;
    }
    setState(() => _loadingMore.add(category));
    try {
      final snapshot = await _scanner.loadNextPage(category);
      if (!mounted) return;
      setState(() {
        _items[category] = snapshot.items;
      });
    } catch (error) {
      if (mounted) setState(() => _errors[category] = error);
    } finally {
      if (mounted) setState(() => _loadingMore.remove(category));
    }
  }

  Future<void> _loadStorageOverview() async {
    try {
      final overview = await _scanner.getStorageOverview();
      if (!mounted) return;
      setState(() => _storageOverview = overview);
    } catch (_) {
      // Category browsing remains available if storage statistics are unavailable.
    } finally {
      if (mounted) setState(() => _loadingStorageOverview = false);
    }
  }

  Future<void> _openStorageCategory(String category) async {
    setState(() => _activeStorageCategory = category);
    switch (category) {
      case 'photos':
        await _loadCategory(TransferFileCategory.photo);
      case 'videos':
        await _loadCategory(TransferFileCategory.video);
      case 'audio':
        await _loadCategory(TransferFileCategory.audio);
      case 'all':
        break;
    }
  }

  List<TransferFile> _filesForStorageCategory(String category) =>
      switch (category) {
        'photos' => _items[TransferFileCategory.photo] ?? const <TransferFile>[],
        'videos' => _items[TransferFileCategory.video] ?? const <TransferFile>[],
        'audio' => _items[TransferFileCategory.audio] ?? const <TransferFile>[],
        'all' => _allPickedFiles,
        _ => const <TransferFile>[],
      };

  Future<void> _openAllFilesPicker() async {
    if (_loadingAllFiles) return;
    setState(() {
      _loadingAllFiles = true;
      _documentPickFailed = false;
    });
    try {
      final files = await _scanner.pickDocuments();
      if (!mounted) return;
      setState(() {
        final byId = <String, TransferFile>{
          for (final file in _allPickedFiles) file.id: file,
          for (final file in files) file.id: file,
        };
        _allPickedFiles = byId.values.toList(growable: false);
        for (final file in files) {
          _selected[file.id] = file;
        }
        if (files.isNotEmpty) _activeStorageCategory = 'all';
      });
    } catch (_) {
      if (mounted) setState(() => _documentPickFailed = true);
    } finally {
      if (mounted) setState(() => _loadingAllFiles = false);
    }
  }

  void _toggle(TransferFile file) {
    setState(() {
      if (_selected.remove(file.id) == null) _selected[file.id] = file;
    });
  }

  bool _isCategoryFullySelected(TransferFileCategory category) {
    final items = _items[category];
    return items != null &&
        items.isNotEmpty &&
        !_scanner.hasMore(category) &&
        items.every((file) => _selected.containsKey(file.id));
  }

  void _deselectCategories(List<TransferFileCategory> categories) {
    if (!mounted) return;
    final categorySet = categories.toSet();
    setState(() {
      _selected.removeWhere((_, file) => categorySet.contains(file.category));
    });
  }

  /// Long press on an item: a small sheet to select / deselect every item of
  /// this category only.
  Future<void> _showBulkSelectionOptions(TransferFileCategory category) async {
    if (_bulkSelecting || category == TransferFileCategory.document) return;
    final categorySelected = _isCategoryFullySelected(category);
    final confirmed = await showPickerBulkSelectionSheet(
      context,
      categorySelected: categorySelected,
    );
    if (!mounted || !confirmed) return;
    if (categorySelected) {
      _deselectCategories(<TransferFileCategory>[category]);
    } else {
      await _selectAllCategories(<TransferFileCategory>[category]);
    }
  }

  Future<void> _selectAllCategories(
    List<TransferFileCategory> categories,
  ) async {
    if (_bulkSelecting || !mounted) return;
    setState(() => _bulkSelecting = true);
    final failures = <TransferFileCategory>[];
    try {
      final snapshots = await Future.wait<MediaCategorySnapshot?>(
        categories.map((category) async {
          try {
            return await _scanner.loadAllCategory(category);
          } catch (_) {
            failures.add(category);
            return null;
          }
        }),
      );
      if (!mounted) return;
      setState(() {
        for (var index = 0; index < categories.length; index++) {
          final snapshot = snapshots[index];
          if (snapshot == null) continue;
          final category = categories[index];
          _items[category] = snapshot.items;
          _loaded.add(category);
          _selected.addEntries(
            snapshot.items.map((file) => MapEntry(file.id, file)),
          );
        }
      });
      if (failures.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              appText(
                context,
                'Some categories could not be fully loaded. Retry from that category.',
                'تعذر تحميل بعض الفئات بالكامل. أعد المحاولة من الفئة المطلوبة.',
                'Certaines catégories n’ont pas été chargées entièrement. Réessayez depuis la catégorie.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _bulkSelecting = false);
    }
  }

  Future<void> _continue() async {
    final selected = _selected.values.toList(growable: false);
    if (selected.isEmpty || _openingSendScreen) return;
    setState(() => _openingSendScreen = true);
    try {
      await Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(builder: (_) => SendScreen(files: selected)),
      );
    } finally {
      if (mounted) setState(() => _openingSendScreen = false);
    }
  }

  bool get _isInsideFilesCategory =>
      _tabs.index == _categories.length - 1 && _activeStorageCategory != null;

  void _handleBack() {
    if (_isInsideFilesCategory) {
      setState(() => _activeStorageCategory = null);
      return;
    }
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final selectedBytes = _selected.values.fold<int>(
      0,
      (sum, file) => sum + (file.sizeBytes < 0 ? 0 : file.sizeBytes),
    );
    return PopScope<Object?>(
      canPop: !_isInsideFilesCategory,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: IconButton(
            tooltip: appText(context, 'Back', 'رجوع', 'Retour'),
            icon: const Icon(Icons.arrow_back),
            onPressed: _handleBack,
          ),
          title: Text(
            appText(
              context,
              'Choose files',
              'اختر الملفات',
              'Choisir des fichiers',
            ),
          ),
          bottom: TabBar(
            controller: _tabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: <Widget>[
              Tab(text: appText(context, 'Apps', 'تطبيقات', 'Applications')),
              Tab(text: appText(context, 'Videos', 'فيديوهات', 'Vidéos')),
              Tab(text: appText(context, 'Photos', 'صور', 'Photos')),
              Tab(text: appText(context, 'Audio', 'موسيقى', 'Audio')),
              Tab(text: appText(context, 'Files', 'ملفات', 'Fichiers')),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabs,
          children: <Widget>[
            _buildCategory(TransferFileCategory.app),
            _buildCategory(TransferFileCategory.video),
            _buildCategory(TransferFileCategory.photo),
            _buildCategory(TransferFileCategory.audio),
            _buildCategory(TransferFileCategory.document),
          ],
        ),
        bottomNavigationBar: PickerSelectionBar(
          selectedCount: _selected.length,
          selectedBytes: selectedBytes,
          bulkSelecting: _bulkSelecting,
          canContinue:
              _selected.isNotEmpty && !_openingSendScreen && !_bulkSelecting,
          onContinue: _continue,
        ),
      ),
    );
  }

  Widget _buildCategory(TransferFileCategory category) {
    if (category == TransferFileCategory.document) {
      final activeCategory = _activeStorageCategory;
      final isCategoryLoading = switch (activeCategory) {
        'photos' => _loading.contains(TransferFileCategory.photo),
        'videos' => _loading.contains(TransferFileCategory.video),
        'audio' => _loading.contains(TransferFileCategory.audio),
        _ => false,
      };
      return StorageFilesTab(
        activeCategory: activeCategory,
        storageOverview: _storageOverview,
        loadingStorageOverview: _loadingStorageOverview,
        loadingAllFiles: _loadingAllFiles,
        documentPickFailed: _documentPickFailed,
        categoryFiles:
            activeCategory == null
                ? const <TransferFile>[]
                : _filesForStorageCategory(activeCategory),
        isCategoryLoading: isCategoryLoading,
        isSelected: (file) => _selected.containsKey(file.id),
        onOpenStorageCategory: _openStorageCategory,
        onClearActiveCategory:
            () => setState(() => _activeStorageCategory = null),
        onOpenAllFilesPicker: _openAllFilesPicker,
        onToggleFile: _toggle,
      );
    }
    return PickerCategoryView(
      category: category,
      files: _items[category] ?? const <TransferFile>[],
      error: _errors[category],
      isLoading: _loading.contains(category),
      isSelected: (file) => _selected.containsKey(file.id),
      onRefresh: () => _loadCategory(category, force: true),
      onLoadMore: () => _loadMore(category),
      onOpenMediaSettings: () async {
        await _scanner.openMediaSettings();
        if (mounted) await _loadCategory(category, force: true);
      },
      onToggle: _toggle,
      onLongPressCategory: () => _showBulkSelectionOptions(category),
    );
  }

  @override
  void dispose() {
    _tabs
      ..removeListener(_handleTabChanged)
      ..dispose();
    super.dispose();
  }
}
