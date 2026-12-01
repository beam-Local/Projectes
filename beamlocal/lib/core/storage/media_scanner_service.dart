import 'package:photo_manager/photo_manager.dart';

import '../native/native_bridge.dart';
import 'media_asset_session.dart';
import 'media_cache_manager.dart';
import 'transfer_file.dart';

const int mediaPageSize = 20;
const String fastFlowPackageName = 'com.fastflow.transfer';
/// Reads device media, installed apps, and user-selected (system picker) documents.
final class MediaScannerService {
  const MediaScannerService({
    FastFlowNativeBridge nativeBridge = const FastFlowNativeBridge(),
  }) : _nativeBridge = nativeBridge;

  final FastFlowNativeBridge _nativeBridge;

  Future<void> prewarmMediaCache() async {
    await Future.wait<void>(<Future<void>>[
      _prewarmApps(),
      _prewarmMedia(TransferFileCategory.photo),
      _prewarmMedia(TransferFileCategory.video),
      _prewarmMedia(TransferFileCategory.audio),
    ]);
  }

  Future<void> _prewarmApps() async {
    try {
      await MediaCacheManager.instance.loadCategory(
        TransferFileCategory.app,
        () => loadInstalledApps().then(
          (items) => MediaCategorySnapshot(items: items),
        ),
      );
    } catch (_) {
      // Startup prewarming is best-effort; the picker can retry on demand.
    }
  }

  Future<void> _prewarmMedia(TransferFileCategory category) async {
    try {
      final permission = await PhotoManager.getPermissionState(
        requestOption: _permissionOption(category),
      );
      if (!permission.hasAccess) return;
      await loadCategory(category, requestPermission: false);
    } catch (_) {
      // Do not interrupt startup if the media provider is temporarily unavailable.
    }
  }

  Future<MediaCategorySnapshot> loadCategory(
    TransferFileCategory category, {
    bool refresh = false,
    bool requestPermission = true,
  }) => MediaCacheManager.instance.loadCategory(category, () async {
    if (category == TransferFileCategory.app) {
      final items = await loadInstalledApps();
      return MediaCategorySnapshot(items: items);
    }
    final session = await openMediaSession(
      category,
      requestPermission: requestPermission,
    );
    final firstPage = await session.loadNextPage();
    return MediaCategorySnapshot(items: firstPage, session: session);
  }, refresh: refresh);

  Future<MediaCategorySnapshot> loadNextPage(TransferFileCategory category) =>
      MediaCacheManager.instance.loadNextPage(category);

  Future<MediaCategorySnapshot> loadAllCategory(
    TransferFileCategory category,
  ) async {
    var snapshot = await loadCategory(category);
    while (hasMore(category)) {
      snapshot = await loadNextPage(category);
    }
    return snapshot;
  }

  bool hasMore(TransferFileCategory category) =>
      MediaCacheManager.instance.hasMore(category);

  Future<List<TransferFile>> loadInstalledApps() async {
    final apps = await _nativeBridge.getInstalledApps();
    return apps
        .where((app) => app.packageName != fastFlowPackageName)
        .map(
          (app) => TransferFile(
            id: 'app:${app.packageName}',
            name: '${app.appName}.apk',
            sizeBytes: app.apkSize,
            category: TransferFileCategory.app,
            sourcePath: app.apkPath,
            previewBytes: app.iconBytes.isEmpty ? null : app.iconBytes,
            subtitle: app.packageName,
            mimeType: 'application/vnd.android.package-archive',
            applicationPackageName: app.packageName,
            splitApkCount: app.splitApkCount,
            splitApkPaths: app.splitApkPaths,
          ),
        )
        .toList(growable: false);
  }

  Future<List<TransferFile>> pickDocuments() async {
    final documents = await _nativeBridge.pickDocuments();
    return documents
        .map(_toTransferFile)
        .toList(growable: false);
  }

  static TransferFile _toTransferFile(NativeDocument document) => TransferFile(
    id: 'document:${document.uri}',
    name: document.name,
    sizeBytes: document.size,
    category: switch (document.location) {
      'photos' => TransferFileCategory.photo,
      'videos' => TransferFileCategory.video,
      'audio' => TransferFileCategory.audio,
      _ => TransferFileCategory.document,
    },
    contentUri: document.uri,
    subtitle: document.location,
    mimeType: document.mimeType,
    isDirectory: document.isDirectory,
    documentId: document.documentId,
    parentDocumentId: document.parentDocumentId,
  );

  Future<NativeStorageOverview> getStorageOverview() =>
      _nativeBridge.getStorageOverview();

  Future<void> openMediaSettings() => PhotoManager.openSetting();

  Future<MediaAssetSession> openMediaSession(
    TransferFileCategory category, {
    bool requestPermission = true,
  }) async {
    final type = _requestType(category);
    final option = _permissionOption(category);
    final permission =
        requestPermission
            ? await PhotoManager.requestPermissionExtend(requestOption: option)
            : await PhotoManager.getPermissionState(requestOption: option);
    if (!permission.hasAccess) throw const MediaAccessDeniedException();
    final albums = await PhotoManager.getAssetPathList(
      type: type,
      onlyAll: true,
      hasAll: true,
    );
    return MediaAssetSession(
      album: albums.isEmpty ? null : albums.first,
      category: category,
      pageSize: mediaPageSize,
    );
  }

  static RequestType _requestType(TransferFileCategory category) =>
      switch (category) {
        TransferFileCategory.photo => RequestType.image,
        TransferFileCategory.video => RequestType.video,
        TransferFileCategory.audio => RequestType.audio,
        _ =>
          throw ArgumentError.value(
            category,
            'category',
            'This category is not gallery media.',
          ),
      };

  static PermissionRequestOption _permissionOption(
    TransferFileCategory category,
  ) => PermissionRequestOption(
    androidPermission: AndroidPermission(
      type: _requestType(category),
      mediaLocation: false,
    ),
  );

}

final class MediaAccessDeniedException implements Exception {
  const MediaAccessDeniedException();

  @override
  String toString() => 'Media library access was denied.';
}
