import 'dart:typed_data';

enum TransferFileCategory { app, video, photo, audio, document }

/// A real device file shown by the picker and handed to the transfer engine.
final class TransferFile {
  const TransferFile({
    required this.id,
    required this.name,
    required this.sizeBytes,
    required this.category,
    this.sourcePath,
    this.contentUri,
    this.durationSeconds = 0,
    this.previewBytes,
    this.subtitle,
    this.mimeType,
    this.applicationPackageName,
    this.splitApkCount = 0,
    this.splitApkPaths = const <String>[],
    this.isDirectory = false,
    this.documentId,
    this.parentDocumentId,
  }) : assert((sourcePath == null) != (contentUri == null));

  final String id;
  final String name;
  final int sizeBytes;
  final TransferFileCategory category;
  final String? sourcePath;
  final Uri? contentUri;
  final int durationSeconds;
  final Uint8List? previewBytes;
  final String? subtitle;
  final String? mimeType;
  final String? applicationPackageName;
  final int splitApkCount;
  final List<String> splitApkPaths;
  final bool isDirectory;
  final String? documentId;
  final String? parentDocumentId;

  bool get isSplitApkBundle => splitApkPaths.isNotEmpty;

  List<String> get allApkPaths {
    final base = sourcePath;
    if (base == null) return splitApkPaths;
    if (splitApkPaths.isEmpty) return <String>[base];
    return List<String>.unmodifiable(<String>[base, ...splitApkPaths]);
  }
}

String formatFileSize(int bytes) {
  if (bytes < 0) return '—';
  const units = <String>['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return unit == 0
      ? '${value.toInt()} ${units[unit]}'
      : '${value.toStringAsFixed(1)} ${units[unit]}';
}

String formatDuration(int seconds) {
  final minutes = seconds ~/ 60;
  final remainder = seconds % 60;
  return '$minutes:${remainder.toString().padLeft(2, '0')}';
}
