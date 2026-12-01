import 'package:flutter/services.dart';

const String fastFlowNativeChannelName = 'com.fastflow.transfer/engine';

final class InstalledApp {
  const InstalledApp({
    required this.appName,
    required this.packageName,
    required this.apkPath,
    required this.apkSize,
    required this.iconBytes,
    this.splitApkCount = 0,
    this.splitApkPaths = const <String>[],
  });

  final String appName;
  final String packageName;
  final String apkPath;
  final int apkSize;
  final Uint8List iconBytes;
  final int splitApkCount;
  final List<String> splitApkPaths;
}

final class NativeDocument {
  const NativeDocument({
    required this.uri,
    required this.name,
    required this.size,
    required this.mimeType,
    this.location = 'documents',
    this.isDirectory = false,
    this.documentId,
    this.parentDocumentId,
  });

  final Uri uri;
  final String name;
  final int size;
  final String mimeType;
  final String location;
  final bool isDirectory;
  final String? documentId;
  final String? parentDocumentId;
}

final class NativeStorageOverview {
  const NativeStorageOverview({
    required this.totalBytes,
    required this.availableBytes,
  });

  final int totalBytes;
  final int availableBytes;
}

enum ApkInstallOutcome {
  installed,
  permissionRequired,
  incompatibleAbi,
  cancelled,
  failed,
}

final class ApkInstallResult {
  const ApkInstallResult({required this.outcome, this.message});

  final ApkInstallOutcome outcome;
  final String? message;
}

/// Typed Flutter wrapper for the Android Fast Flow MethodChannel.
final class FastFlowNativeBridge {
  const FastFlowNativeBridge({
    MethodChannel channel = const MethodChannel(fastFlowNativeChannelName),
  }) : _channel = channel;

  final MethodChannel _channel;

  /// Opens a SAF/content URI and returns its detached native file descriptor.
  /// The caller owns the descriptor and must close it after use.
  Future<int> openContentUriFd(Uri uri) async {
    if (uri.scheme != 'content') {
      throw ArgumentError.value(
        uri,
        'uri',
        'Expected an Android content:// URI.',
      );
    }
    final response = await _channel.invokeMethod<Object?>(
      'openContentUriFd',
      <String, Object?>{'uri': uri.toString()},
    );
    if (response is! int || response < 0) {
      throw const FormatException(
        'Android returned an invalid file descriptor.',
      );
    }
    return response;
  }

  Future<List<InstalledApp>> getInstalledApps() async {
    final rows = await _channel.invokeListMethod<Object?>('getInstalledApps');
    if (rows == null) {
      throw const FormatException('Android returned no installed-app list.');
    }
    return rows
        .map((row) {
          if (row is! Map<Object?, Object?>) {
            throw const FormatException(
              'Android returned an invalid installed-app row.',
            );
          }
          final name = _requiredString(row, 'appName');
          final packageName = _requiredString(row, 'packageName');
          final path = _requiredString(row, 'apkPath');
          final size = row['apkSize'];
          final icon = row['iconBytes'];
          final splitApkCount = row['splitApkCount'] ?? 0;
          final rawSplitPaths = row['splitApkPaths'];
          final splitApkPaths = switch (rawSplitPaths) {
            null => const <String>[],
            List<Object?> list =>
              list.map((item) {
                if (item is! String || item.isEmpty) {
                  throw const FormatException(
                    'Android returned an invalid split-APK path.',
                  );
                }
                return item;
              }).toList(growable: false),
            _ =>
              throw const FormatException(
                'Android returned invalid split-APK metadata.',
              ),
          };
          if (size is! int ||
              size < 0 ||
              icon is! Uint8List ||
              splitApkCount is! int ||
              splitApkCount < 0) {
            throw const FormatException(
              'Android returned invalid installed-app metadata.',
            );
          }
          return InstalledApp(
            appName: name,
            packageName: packageName,
            apkPath: path,
            apkSize: size,
            iconBytes: icon,
            splitApkCount: splitApkCount,
            splitApkPaths: splitApkPaths,
          );
        })
        .toList(growable: false);
  }

  /// Opens the Android system document picker for real user-selected files.
  Future<List<NativeDocument>> pickDocuments() async {
    final rows = await _channel.invokeListMethod<Object?>('pickDocuments');
    if (rows == null) return const <NativeDocument>[];
    return rows
        .map((row) {
          if (row is! Map<Object?, Object?>) {
            throw const FormatException(
              'Android returned an invalid document row.',
            );
          }
          final rawUri = _requiredString(row, 'uri');
          final name = _requiredString(row, 'name');
          final mimeType = _requiredString(row, 'mimeType');
          final size = row['size'];
          final uri = Uri.tryParse(rawUri);
          if (size is! int ||
              size < 0 ||
              uri == null ||
              uri.scheme != 'content') {
            throw const FormatException(
              'Android returned invalid document metadata.',
            );
          }
          return NativeDocument(
            uri: uri,
            name: name,
            size: size,
            mimeType: mimeType,
          );
        })
        .toList(growable: false);
  }

  Future<int?> getBatteryPercentage() async {
    final value = await _channel.invokeMethod<Object?>('getBatteryPercentage');
    return value is int && value >= 0 && value <= 100 ? value : null;
  }

  Future<String?> indexReceivedMediaFile({
    required String path,
    required String sha256,
    required String fileName,
  }) async {
    if (path.isEmpty ||
        fileName.isEmpty ||
        fileName.contains('/') ||
        fileName.contains('\\') ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(sha256)) {
      throw ArgumentError('A verified file path and SHA-256 are required.');
    }
    final publishedUri = await _channel.invokeMethod<String>(
      'indexReceivedMediaFile',
      <String, Object?>{'path': path, 'sha256': sha256, 'fileName': fileName},
    );
    return publishedUri != null && publishedUri.isNotEmpty
        ? publishedUri
        : null;
  }

  Future<NativeStorageOverview> getStorageOverview() async {
    final response = await _channel.invokeMapMethod<Object?, Object?>(
      'getStorageOverview',
    );
    if (response == null) {
      throw const FormatException('Android returned no storage overview.');
    }
    final total = response['totalBytes'];
    final available = response['availableBytes'];
    if (total is! int ||
        available is! int ||
        total < 0 ||
        available < 0 ||
        available > total) {
      throw const FormatException(
        'Android returned invalid storage statistics.',
      );
    }
    return NativeStorageOverview(totalBytes: total, availableBytes: available);
  }

  Future<String> getReceiveDirectory() async {
    final response = await _channel.invokeMethod<Object?>(
      'getReceiveDirectory',
    );
    if (response is! String || response.isEmpty) {
      throw const FormatException(
        'Android returned an invalid receive directory.',
      );
    }
    return response;
  }

  Future<void> openLocalFile(String path, {String? chooserTitle}) async {
    if (path.isEmpty) {
      throw ArgumentError.value(path, 'path', 'Must not be empty.');
    }
    await _channel.invokeMethod<Object?>('openLocalFile', <String, Object?>{
      'path': path,
      if (chooserTitle != null && chooserTitle.isNotEmpty)
        'chooserTitle': chooserTitle,
    });
  }

  Future<ApkInstallResult> installApkPackage(String path) async {
    if (path.isEmpty) {
      throw ArgumentError.value(path, 'path', 'Must not be empty.');
    }
    final response = await _channel.invokeMapMethod<Object?, Object?>(
      'installApkPackage',
      <String, Object?>{'path': path},
    );
    if (response == null) {
      return const ApkInstallResult(outcome: ApkInstallOutcome.failed);
    }
    final status = response['status'];
    final rawMessage = response['message'];
    final message =
        rawMessage is String && rawMessage.isNotEmpty ? rawMessage : null;
    final outcome = switch (status) {
      'installed' => ApkInstallOutcome.installed,
      'permission_required' => ApkInstallOutcome.permissionRequired,
      'incompatible_abi' => ApkInstallOutcome.incompatibleAbi,
      'cancelled' => ApkInstallOutcome.cancelled,
      _ => ApkInstallOutcome.failed,
    };
    return ApkInstallResult(outcome: outcome, message: message);
  }

  static String _requiredString(Map<Object?, Object?> response, String key) {
    final value = response[key];
    if (value is! String || value.isEmpty) {
      throw FormatException('Android returned an invalid $key value.');
    }
    return value;
  }
}
