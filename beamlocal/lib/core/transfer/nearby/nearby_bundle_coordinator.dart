import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../../diagnostics/error_reporter.dart';
import 'nearby_protocol_codec.dart';

/// Immutable summary emitted once every split-APK part of a bundle is verified.
final class CompletedApkBundle {
  const CompletedApkBundle({
    required this.bundleName,
    required this.bundlePath,
    required this.totalBytes,
    required this.compositeSha256,
  });

  final String bundleName;
  final String bundlePath;
  final int totalBytes;
  final String compositeSha256;
}

final class _VerifiedBundlePart {
  const _VerifiedBundlePart({
    required this.index,
    required this.sizeBytes,
    required this.sha256,
  });

  final int index;
  final int sizeBytes;
  final String sha256;
}

final class _BundleAccumulator {
  _BundleAccumulator({
    required this.bundleId,
    required this.bundleName,
    required this.totalParts,
  });

  final String bundleId;
  final String bundleName;
  final int totalParts;
  final Set<int> claimedIndices = <int>{};
  final Map<int, _VerifiedBundlePart> verifiedParts =
      <int, _VerifiedBundlePart>{};
  Directory? bundleDir;
  bool discarded = false;
}

/// Validates inbound split-APK bundle metadata, stores verified parts inside
/// `<receiveRoot>/bundles/<bundleId>/`, computes the composite SHA-256 once all
/// parts arrive, and cleans up incomplete bundle directories on failure/cancel.
final class NearbyBundleCoordinator {
  final Map<String, _BundleAccumulator> _active =
      <String, _BundleAccumulator>{};
  final Set<String> _completedIds = <String>{};

  bool claimMeta({
    required String bundleId,
    required String bundleName,
    required int bundleIndex,
    required int bundleTotal,
  }) {
    if (!NearbyProtocolCodec.isValidBundleId(bundleId) ||
        bundleName.isEmpty ||
        bundleName.length > 255 ||
        bundleTotal < 2 ||
        bundleTotal > 256 ||
        bundleIndex < 0 ||
        bundleIndex >= bundleTotal ||
        _completedIds.contains(bundleId)) {
      return false;
    }
    final existing = _active[bundleId];
    if (existing != null) {
      if (existing.totalParts != bundleTotal ||
          existing.claimedIndices.contains(bundleIndex) ||
          existing.verifiedParts.containsKey(bundleIndex)) {
        return false;
      }
      existing.claimedIndices.add(bundleIndex);
      return true;
    }
    final created = _BundleAccumulator(
      bundleId: bundleId,
      bundleName: NearbyProtocolCodec.safeFileName(bundleName),
      totalParts: bundleTotal,
    )..claimedIndices.add(bundleIndex);
    _active[bundleId] = created;
    return true;
  }

  /// Moves a verified `.part` file into its bundle folder. Returns
  /// [CompletedApkBundle] once all parts of the bundle are verified.
  Future<({bool accepted, CompletedApkBundle? completed})> storeVerifiedPart({
    required File partFile,
    required NearbyFileMeta meta,
    required String verifiedSha256,
  }) async {
    final bundleId = meta.bundleId;
    final bundleIndex = meta.bundleIndex;
    final bundleTotal = meta.bundleTotal;
    if (bundleId == null || bundleIndex == null || bundleTotal == null) {
      return (accepted: false, completed: null);
    }
    final acc = _active[bundleId];
    if (acc == null || acc.discarded || acc.totalParts != bundleTotal) {
      return (accepted: false, completed: null);
    }

    final bundlesRoot = Directory(
      '${partFile.parent.path}${Platform.pathSeparator}bundles',
    );
    await bundlesRoot.create(recursive: true);
    final canonicalRoot = await bundlesRoot.resolveSymbolicLinks();
    if (acc.discarded || !identical(_active[bundleId], acc)) {
      return (accepted: false, completed: null);
    }
    final safeFolder = NearbyProtocolCodec.safeFileName(bundleId);
    final bundleDir = Directory(
      '$canonicalRoot${Platform.pathSeparator}$safeFolder',
    );
    await bundleDir.create(recursive: true);
    final canonicalBundleDir = await bundleDir.resolveSymbolicLinks();
    if (!canonicalBundleDir.startsWith(
      '$canonicalRoot${Platform.pathSeparator}',
    )) {
      throw const FileSystemException('Bundle path escaped receive root.');
    }
    acc.bundleDir = Directory(canonicalBundleDir);

    final partName = NearbyProtocolCodec.safeApkPartName(bundleIndex, meta.name);
    final destFile = File(
      '$canonicalBundleDir${Platform.pathSeparator}$partName',
    );
    if (destFile.parent.path != canonicalBundleDir) {
      throw const FileSystemException('Bundle part path escaped bundle dir.');
    }
    await partFile.rename(destFile.path);

    if (acc.discarded || !identical(_active[bundleId], acc)) {
      try {
        if (await acc.bundleDir!.exists()) {
          await acc.bundleDir!.delete(recursive: true);
        }
      } on FileSystemException catch (error, stack) {
        reportError(error, stack, source: 'nearby.bundleOrphan');
      }
      return (accepted: false, completed: null);
    }

    acc.verifiedParts[bundleIndex] = _VerifiedBundlePart(
      index: bundleIndex,
      sizeBytes: meta.size,
      sha256: verifiedSha256,
    );

    if (acc.verifiedParts.length < acc.totalParts) {
      return (accepted: true, completed: null);
    }

    final buffer = StringBuffer();
    var totalBundleBytes = 0;
    for (var i = 0; i < acc.totalParts; i++) {
      final part = acc.verifiedParts[i];
      if (part == null) return (accepted: false, completed: null);
      buffer.write('${part.index}:${part.sizeBytes}:${part.sha256}\n');
      totalBundleBytes += part.sizeBytes;
    }
    final compositeSha256 =
        sha256.convert(utf8.encode(buffer.toString())).toString();

    // Release from partial tracking before returning so completed bundles
    // are never removed by cleanupIncomplete().
    _active.remove(bundleId);
    _completedIds.add(bundleId);

    return (
      accepted: true,
      completed: CompletedApkBundle(
        bundleName: acc.bundleName,
        bundlePath: canonicalBundleDir,
        totalBytes: totalBundleBytes,
        compositeSha256: compositeSha256,
      ),
    );
  }

  Future<void> cleanupIncomplete({bool clearCompleted = false}) async {
    final incomplete = List<_BundleAccumulator>.of(_active.values);
    _active.clear();
    if (clearCompleted) _completedIds.clear();
    for (final acc in incomplete) {
      acc.discarded = true;
      final dir = acc.bundleDir;
      if (dir == null) continue;
      try {
        if (await dir.exists()) await dir.delete(recursive: true);
      } on FileSystemException catch (error, stack) {
        reportError(error, stack, source: 'nearby.bundleCleanup');
      }
    }
  }
}
