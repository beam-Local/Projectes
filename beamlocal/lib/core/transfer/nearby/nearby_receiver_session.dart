import 'dart:async';
import 'dart:io';

import '../../diagnostics/error_reporter.dart';
import '../../native/native_bridge.dart';
import '../../native/nearby_native.dart';
import '../../storage/transfer_history_store.dart';
import '../transfer_models.dart';
import 'nearby_bundle_coordinator.dart';
import 'nearby_protocol_codec.dart';
import 'transfer_notification_controller.dart';

/// Manages the inbound Nearby file-receiving session, storage space guard,
/// SHA-256 verification, gallery publication, ACK/abort messaging, and cleanup.
final class NearbyReceiverSession {
  NearbyReceiverSession({
    required FastFlowNativeBridge bridge,
    required NearbyNative native,
    required TransferNotificationController notifications,
    TransferHistoryStore historyStore = const TransferHistoryStore(),
    required bool Function(String endpointId) isAuthorized,
    required void Function(TransferEvent event) emit,
    required void Function(TransferProgress progress) emitProgress,
    required Future<void> Function(Future<void> Function() action) runSafe,
    required Future<void> Function(
      String endpointId,
      Map<String, Object?> message,
    )
    sendJson,
    required Future<void> Function(String endpointId) disconnectSafe,
  }) : _bridge = bridge,
       _native = native,
       _notifications = notifications,
       _historyStore = historyStore,
       _isAuthorized = isAuthorized,
       _emit = emit,
       _emitProgress = emitProgress,
       _safe = runSafe,
       _sendJson = sendJson,
       _disconnectSafe = disconnectSafe;

  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

  final FastFlowNativeBridge _bridge;
  final NearbyNative _native;
  final TransferNotificationController _notifications;
  final TransferHistoryStore _historyStore;
  final bool Function(String endpointId) _isAuthorized;
  final void Function(TransferEvent event) _emit;
  final void Function(TransferProgress progress) _emitProgress;
  final Future<void> Function(Future<void> Function() action) _safe;
  final Future<void> Function(String endpointId, Map<String, Object?> message)
  _sendJson;
  final Future<void> Function(String endpointId) _disconnectSafe;

  NearbyReceiveSession? _receive;
  final Set<int> _announced = <int>{};
  final Map<int, NearbyFileMeta> _fileMetas = <int, NearbyFileMeta>{};
  final Map<int, NearbyReadyFile> _readyFiles = <int, NearbyReadyFile>{};
  final Set<int> _finalizing = <int>{};
  final NearbyBundleCoordinator _bundles = NearbyBundleCoordinator();
  int _publishing = 0;

  void onPlan(String endpointId, Map<String, dynamic> message) {
    if (!_isAuthorized(endpointId) || _receive != null) {
      return;
    }
    final count = NearbyProtocolCodec.intOf(message['n']);
    final total = NearbyProtocolCodec.intOf(message['total']);
    if (count == null ||
        total == null ||
        count < 1 ||
        count > 100000 ||
        total < 0) {
      return;
    }
    final session = NearbyReceiveSession(
      peerId: endpointId,
      fileCount: count,
      totalBytes: total,
    );
    _receive = session;
    unawaited(_beginReceive(session));
  }

  Future<void> _beginReceive(NearbyReceiveSession session) async {
    try {
      final storage = await _bridge.getStorageOverview();
      if (storage.availableBytes <
          session.totalBytes * 2 + nearbyStorageMargin) {
        _failReceive(session, TransferFailure.storageFull);
        return;
      }
    } on Object catch (error, stack) {
      reportError(error, stack, source: 'nearby.storage');
    }
    if (!identical(_receive, session)) return;
    _emit(
      TransferStarted(
        peerId: session.peerId,
        direction: TransferDirection.receive,
        fileCount: session.fileCount,
        totalBytes: session.totalBytes,
      ),
    );
    unawaited(_notifications.showTransferPreparing(sending: false));
    // Files that arrived before the plan can be finished now.
    for (final pid in _readyFiles.keys.toList()) {
      unawaited(_finalizeIncoming(pid));
    }
  }

  void onFileMeta(String endpointId, Map<String, dynamic> message) {
    if (!_isAuthorized(endpointId)) return;
    final pid = NearbyProtocolCodec.intOf(message['pid']);
    final name = NearbyProtocolCodec.strOf(message['name']);
    final size = NearbyProtocolCodec.intOf(message['size']);
    final sha = NearbyProtocolCodec.strOf(message['sha']);
    if (pid == null ||
        name == null ||
        name.isEmpty ||
        name.length > 255 ||
        size == null ||
        size < 0 ||
        sha == null ||
        !_sha256Pattern.hasMatch(sha)) {
      return;
    }
    final hasAnyBundleField =
        message.containsKey('bundleId') ||
        message.containsKey('bundleName') ||
        message.containsKey('packageName') ||
        message.containsKey('bundleIndex') ||
        message.containsKey('bundleTotal');
    String? bundleId;
    String? bundleName;
    String? packageName;
    int? bundleIndex;
    int? bundleTotal;
    if (hasAnyBundleField) {
      bundleId = NearbyProtocolCodec.strOf(message['bundleId']);
      bundleName = NearbyProtocolCodec.strOf(message['bundleName']);
      packageName = NearbyProtocolCodec.strOf(message['packageName']);
      bundleIndex = NearbyProtocolCodec.intOf(message['bundleIndex']);
      bundleTotal = NearbyProtocolCodec.intOf(message['bundleTotal']);
      if (bundleId == null ||
          bundleName == null ||
          bundleIndex == null ||
          bundleTotal == null ||
          !_bundles.claimMeta(
            bundleId: bundleId,
            bundleName: bundleName,
            bundleIndex: bundleIndex,
            bundleTotal: bundleTotal,
          )) {
        return;
      }
    }
    _fileMetas[pid] = NearbyFileMeta(
      name: name,
      size: size,
      sha: sha,
      bundleId: bundleId,
      bundleName: bundleName,
      packageName: packageName,
      bundleIndex: bundleIndex,
      bundleTotal: bundleTotal,
    );
    unawaited(_finalizeIncoming(pid));
  }

  void onFileAnnounced(String endpointId, int payloadId) {
    if (!_isAuthorized(endpointId)) {
      unawaited(_safe(() => _native.cancelPayload(payloadId)));
      return;
    }
    _announced.add(payloadId);
  }

  void onFileReady(
    String endpointId,
    int payloadId,
    String path,
    String sha256,
    int size,
  ) {
    if (!_isAuthorized(endpointId)) {
      unawaited(_deleteQuietly(File(path)));
      return;
    }
    _readyFiles[payloadId] = NearbyReadyFile(
      path: path,
      sha256: sha256,
      size: size,
    );
    unawaited(_finalizeIncoming(payloadId));
  }

  void onReceiveFailed(int payloadId, NearbyPayloadStatus status) {
    _announced.remove(payloadId);
    final session = _receive;
    if (session != null) {
      _failReceive(
        session,
        status == NearbyPayloadStatus.canceled
            ? TransferFailure.cancelled
            : TransferFailure.connectionLost,
      );
    }
  }

  void onFileCopyFailed(int payloadId, bool storageFull) {
    _announced.remove(payloadId);
    final session = _receive;
    if (session != null) {
      _failReceive(
        session,
        storageFull ? TransferFailure.storageFull : TransferFailure.unknown,
      );
    }
  }

  /// Runs when the file is fully received and copied (with its SHA-256) AND
  /// its description has arrived (in either order): compare the SHA-256 with
  /// the sender's, give the file its final name, publish it to the gallery,
  /// and tell the sender.
  Future<void> _finalizeIncoming(int pid) async {
    final session = _receive;
    final meta = _fileMetas[pid];
    final ready = _readyFiles[pid];
    if (session == null || meta == null || ready == null) return;
    if (!_finalizing.add(pid)) return;
    try {
      final partFile = File(ready.path);
      if (ready.size != meta.size || ready.sha256 != meta.sha) {
        await _deleteQuietly(partFile);
        await _sendJson(session.peerId, <String, Object?>{
          'k': 'ack',
          'pid': pid,
          'ok': false,
        });
        _failReceive(session, TransferFailure.verificationFailed);
        return;
      }
      if (meta.isBundlePart) {
        final stored = await _bundles.storeVerifiedPart(
          partFile: partFile,
          meta: meta,
          verifiedSha256: ready.sha256,
        );
        if (!stored.accepted) {
          await _deleteQuietly(partFile);
          _failReceive(session, TransferFailure.verificationFailed);
          return;
        }
        session
          ..completedFiles += 1
          ..completedBytes += meta.size;
        _fileMetas.remove(pid);
        _readyFiles.remove(pid);
        _announced.remove(pid);
        final completedBundle = stored.completed;
        if (completedBundle != null) {
          _emit(
            FileReceived(
              peerId: session.peerId,
              fileName: completedBundle.bundleName,
              localPath: completedBundle.bundlePath,
              sizeBytes: completedBundle.totalBytes,
              sha256: completedBundle.compositeSha256,
              verified: true,
            ),
          );
        }
        await _sendJson(session.peerId, <String, Object?>{
          'k': 'ack',
          'pid': pid,
          'ok': true,
        });
        if (session.completedFiles >= session.fileCount &&
            identical(_receive, session)) {
          _receive = null;
          _notifications.stop();
          _emit(
            TransferCompleted(
              peerId: session.peerId,
              direction: TransferDirection.receive,
              fileCount: session.fileCount,
              totalBytes: session.totalBytes,
              duration: DateTime.now().difference(session.startedAt),
            ),
          );
        }
        return;
      }
      final safeName = NearbyProtocolCodec.safeFileName(meta.name);
      final destination =
          '${partFile.parent.path}${Platform.pathSeparator}'
          '${pid.abs()}_$safeName';
      await partFile.rename(destination);
      session
        ..completedFiles += 1
        ..completedBytes += meta.size;
      _fileMetas.remove(pid);
      _readyFiles.remove(pid);
      _announced.remove(pid);
      _emit(
        FileReceived(
          peerId: session.peerId,
          fileName: safeName,
          localPath: destination,
          sizeBytes: meta.size,
          sha256: ready.sha256,
          verified: true,
        ),
      );
      await _sendJson(session.peerId, <String, Object?>{
        'k': 'ack',
        'pid': pid,
        'ok': true,
      });
      if (session.completedFiles >= session.fileCount &&
          identical(_receive, session)) {
        _receive = null;
        _notifications.stop();
        _emit(
          TransferCompleted(
            peerId: session.peerId,
            direction: TransferDirection.receive,
            fileCount: session.fileCount,
            totalBytes: session.totalBytes,
            duration: DateTime.now().difference(session.startedAt),
          ),
        );
      }
      // Publishing to the gallery copies the file once more, so it runs after
      // the sender got its answer and the screens already say "done".
      unawaited(_publishToGallery(destination, ready.sha256, safeName));
    } on Object catch (error, stack) {
      reportError(error, stack, source: 'nearby.finalize');
      _failReceive(session, TransferFailure.unknown);
    } finally {
      _finalizing.remove(pid);
    }
  }

  Future<void> _publishToGallery(
    String path,
    String sha256,
    String fileName,
  ) async {
    _publishing += 1;
    // With the app in the background, keep it alive (notification) until the
    // gallery copy is finished.
    await _notifications.showBackgroundSavingIfInactive(
      fileName: fileName,
      hasActiveReceive: _receive != null,
    );
    try {
      final publishedUri = await _bridge.indexReceivedMediaFile(
        path: path,
        sha256: sha256,
        fileName: fileName,
      );
      if (publishedUri != null && publishedUri.isNotEmpty) {
        await _historyStore.updateEntryPath(
          oldPath: path,
          newPath: publishedUri,
        );
      }
    } on Object catch (error, stack) {
      // The file is safe in the app folder; only the gallery entry failed.
      reportError(error, stack, source: 'nearby.index');
    } finally {
      _publishing -= 1;
      if (_publishing == 0 && _receive == null) _notifications.stop();
    }
  }

  void _failReceive(NearbyReceiveSession session, TransferFailure failure) {
    if (!identical(_receive, session)) return;
    _receive = null;
    _notifications.stop();
    unawaited(_bundles.cleanupIncomplete());
    _emit(TransferFailed(failure: failure, peerId: session.peerId));
    unawaited(_abortPeer(session.peerId, failure));
  }

  Future<void> _abortPeer(String endpointId, TransferFailure failure) async {
    await _sendJson(endpointId, <String, Object?>{
      'k': 'abort',
      'why': failure.name,
    });
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await _disconnectSafe(endpointId);
  }

  void reportProgress(int pid, int transferredBytes) {
    final session = _receive;
    if (session == null) return;
    final meta = _fileMetas[pid];
    final index =
        session.completedFiles < session.fileCount
            ? session.completedFiles
            : session.fileCount - 1;
    _emitProgress(
      TransferProgress(
        peerId: session.peerId,
        direction: TransferDirection.receive,
        transferredBytes: session.completedBytes + transferredBytes,
        totalBytes: session.totalBytes,
        currentFileName: meta?.name ?? '',
        currentFileIndex: index,
        fileCount: session.fileCount,
      ),
    );
  }

  bool handleDisconnected(String endpointId) {
    final session = _receive;
    final wasReceivingFromPeer =
        session != null && session.peerId == endpointId;
    if (wasReceivingFromPeer) {
      _receive = null;
      unawaited(_bundles.cleanupIncomplete());
    }
    return wasReceivingFromPeer;
  }

  void cancelActive() {
    if (_receive != null) {
      _receive = null;
      unawaited(_bundles.cleanupIncomplete());
    }
  }

  void reset() {
    _receive = null;
    _announced.clear();
    _fileMetas.clear();
    _readyFiles.clear();
    _finalizing.clear();
    unawaited(_bundles.cleanupIncomplete(clearCompleted: true));
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (error, stack) {
      reportError(error, stack, source: 'nearby.delete');
    }
  }
}
