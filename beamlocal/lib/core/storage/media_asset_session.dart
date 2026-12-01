import 'dart:io';

import 'package:photo_manager/photo_manager.dart';

import 'transfer_file.dart';

final class MediaCategorySnapshot {
  const MediaCategorySnapshot({required this.items, this.session});

  final List<TransferFile> items;
  final MediaAssetSession? session;

  bool get hasMore => session?.hasMore ?? false;

  MediaCategorySnapshot withAppended(List<TransferFile> page) =>
      MediaCategorySnapshot(
        items: List<TransferFile>.unmodifiable(<TransferFile>[
          ...items,
          ...page,
        ]),
        session: session,
      );
}

final class MediaAssetSession {
  MediaAssetSession({
    required this.album,
    required this.category,
    required this.pageSize,
  });

  final AssetPathEntity? album;
  final TransferFileCategory category;
  final int pageSize;
  int _page = 0;
  bool hasMore = true;
  bool _loading = false;

  Future<List<TransferFile>> loadNextPage() async {
    final assetPath = album;
    if (assetPath == null) {
      // No album means this category is empty. Mark it exhausted, otherwise
      // callers such as loadAllCategory() would keep asking for pages forever.
      hasMore = false;
      return const <TransferFile>[];
    }
    if (!hasMore || _loading) return const <TransferFile>[];
    _loading = true;
    try {
      final assets = await assetPath.getAssetListPaged(
        page: _page,
        size: pageSize,
      );
      _page++;
      if (assets.length < pageSize) hasMore = false;
      final files = await Future.wait(assets.map(_loadAsset), eagerError: true);
      return List<TransferFile>.unmodifiable(files.whereType<TransferFile>());
    } finally {
      _loading = false;
    }
  }

  Future<TransferFile?> _loadAsset(AssetEntity asset) async {
    try {
      final file = await asset.file;
      if (file == null || !await file.exists()) return null;
      final length = await file.length();
      final preview =
          category == TransferFileCategory.audio
              ? null
              : await asset.thumbnailDataWithSize(
                const ThumbnailSize(200, 200),
                quality: 80,
              );
      final assetTitle = asset.title?.trim();
      final name =
          assetTitle == null || assetTitle.isEmpty
              ? _baseName(file.path)
              : assetTitle;
      return TransferFile(
        id: '${category.name}:${asset.id}',
        name: name,
        sizeBytes: length,
        category: category,
        sourcePath: file.path,
        durationSeconds: asset.duration,
        previewBytes: preview,
        mimeType: asset.mimeType ?? _mimeTypeFor(file),
      );
    } catch (_) {
      // Ignore an asset that was deleted or became inaccessible during scanning.
      return null;
    }
  }

  static String _baseName(String path) =>
      path.split(Platform.pathSeparator).last;

  static String _mimeTypeFor(File file) {
    final extension =
        file.uri.pathSegments.isEmpty
            ? ''
            : file.uri.pathSegments.last.split('.').last.toLowerCase();
    return switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      'mp4' => 'video/mp4',
      'mov' => 'video/quicktime',
      'mp3' => 'audio/mpeg',
      'm4a' => 'audio/mp4',
      'wav' => 'audio/wav',
      'aac' => 'audio/aac',
      'ogg' => 'audio/ogg',
      _ => 'application/octet-stream',
    };
  }
}
