import 'dart:convert';
import 'dart:typed_data';

const String nearbyServiceId = 'com.fastflow.transfer';

/// The name the screens pass when the user has not chosen one.
const String nearbyGenericName = 'BeamLocal';

/// How long a QR sender has to prove it knows the secret token.
const Duration nearbyProofTimeout = Duration(seconds: 15);

/// How long the sender looks for the phone that showed the QR code.
const Duration nearbyDiscoveryTimeout = Duration(seconds: 20);

/// How long the sender waits for the receiver to verify one file.
const Duration nearbyAckTimeout = Duration(minutes: 10);

/// Free space kept as a safety margin (the file is stored twice: in the app
/// folder and in the public gallery folder).
const int nearbyStorageMargin = 50 * 1024 * 1024;

final RegExp nearbyAdvertisedNamePattern = RegExp(r'^(ff-[A-Z2-9]{5})\|(.+)$');

final class NearbyEndpoint {
  const NearbyEndpoint({required this.sessionId, required this.name});

  final String sessionId;
  final String name;
}

final class NearbyFileMeta {
  const NearbyFileMeta({
    required this.name,
    required this.size,
    required this.sha,
    this.bundleId,
    this.bundleName,
    this.packageName,
    this.bundleIndex,
    this.bundleTotal,
  });

  final String name;
  final int size;
  final String sha;
  final String? bundleId;
  final String? bundleName;
  final String? packageName;
  final int? bundleIndex;
  final int? bundleTotal;

  bool get isBundlePart => bundleId != null;
}

/// A received file already copied into the app folder as `<id>.part`.
final class NearbyReadyFile {
  const NearbyReadyFile({
    required this.path,
    required this.sha256,
    required this.size,
  });

  final String path;
  final String sha256;
  final int size;
}

final class NearbyReceiveSession {
  NearbyReceiveSession({
    required this.peerId,
    required this.fileCount,
    required this.totalBytes,
  });

  final String peerId;
  final int fileCount;
  final int totalBytes;
  final DateTime startedAt = DateTime.now();
  int completedFiles = 0;
  int completedBytes = 0;
}

final class NearbySendEntry {
  const NearbySendEntry({
    required this.source,
    required this.name,
    required this.size,
    this.bundleId,
    this.bundleName,
    this.packageName,
    this.bundleIndex,
    this.bundleTotal,
  });

  /// A plain path or a content:// address.
  final String source;
  final String name;
  final int size;
  final String? bundleId;
  final String? bundleName;
  final String? packageName;
  final int? bundleIndex;
  final int? bundleTotal;
}

final class NearbySendJob {
  NearbySendJob({
    required this.peerId,
    required this.endpointId,
    required this.entries,
  }) : totalBytes = entries.fold<int>(0, (sum, entry) => sum + entry.size);

  /// The id the screen uses for this phone.
  final String peerId;

  /// The Nearby endpoint id.
  final String endpointId;
  final List<NearbySendEntry> entries;
  final int totalBytes;
  final DateTime startedAt = DateTime.now();
  int completedBytes = 0;
  int currentIndex = 0;
  String currentName = '';
  int? currentPid;

  /// Set when the job was cancelled, failed or the phone disconnected. The
  /// send loop then stops quietly: whoever aborted it already told the UI.
  bool aborted = false;
}

abstract final class NearbyProtocolCodec {
  static ({String? qrSession, String name}) parseSenderName(String raw) {
    if (raw.startsWith('qr|')) {
      final parts = raw.split('|');
      if (parts.length >= 3) {
        return (
          qrSession: parts[1],
          name: cleanLabel(parts.sublist(2).join('|')),
        );
      }
    }
    return (qrSession: null, name: cleanLabel(raw));
  }

  static String cleanLabel(String value) {
    final cleaned =
        value
            .replaceAll(RegExp(r'[\u0000-\u001F\u007F]'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
    if (cleaned.isEmpty) return 'BeamLocal';
    return cleaned.length <= 40
        ? cleaned
        : cleaned.substring(0, 40).trimRight();
  }

  /// A file name from the other phone is untrusted: remove path characters
  /// and control characters, and keep it short.
  static String safeFileName(String raw) {
    var name =
        raw
            .replaceAll(RegExp(r'[\u0000-\u001F\u007F]'), '')
            .replaceAll(RegExp(r'[\\/]'), '_')
            .trim();
    if (name.isEmpty || name == '.' || name == '..') name = 'file';
    if (name.length > 120) {
      final dot = name.lastIndexOf('.');
      final extension =
          dot > 0 && name.length - dot <= 10 ? name.substring(dot) : '';
      name = name.substring(0, 120 - extension.length) + extension;
    }
    return name;
  }

  static Uint8List encode(Map<String, Object?> message) =>
      Uint8List.fromList(utf8.encode(jsonEncode(message)));

  static Map<String, dynamic>? decode(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > 64 * 1024) return null;
    try {
      final value = jsonDecode(utf8.decode(bytes));
      return value is Map<String, dynamic> ? value : null;
    } on FormatException {
      return null;
    }
  }

  static final RegExp _bundleIdPattern = RegExp(r'^[A-Za-z0-9._-]{1,64}$');

  static bool isValidBundleId(String? value) =>
      value != null &&
      value != '.' &&
      value != '..' &&
      !value.contains('..') &&
      _bundleIdPattern.hasMatch(value);

  static String safeApkPartName(int index, String rawName) {
    final prefix = index.toString().padLeft(3, '0');
    var base = safeFileName(rawName);
    if (!base.toLowerCase().endsWith('.apk')) base = '$base.apk';
    final maxBaseLength = 120 - prefix.length - 1;
    if (base.length > maxBaseLength) {
      base = '${base.substring(0, maxBaseLength - 4)}.apk';
    }
    return '${prefix}_$base';
  }

  static int? intOf(Object? value) => value is int ? value : null;

  static String? strOf(Object? value) => value is String ? value : null;
}
