import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart' show PlatformException;

import '../../diagnostics/error_reporter.dart';
import '../../native/nearby_native.dart';
import '../../storage/transfer_file.dart';
import '../transfer_models.dart';
import 'nearby_permissions.dart';
import 'nearby_protocol_codec.dart';
import 'transfer_notification_controller.dart';

/// Manages the outbound Nearby file-sending loop, payload/ACK waiters,
/// progress emission, abort handling, and cancellation.
final class NearbySenderSession {
  NearbySenderSession({
    required NearbyNative native,
    required TransferNotificationController notifications,
    required void Function(TransferEvent event) emit,
    required void Function(TransferProgress progress) emitProgress,
    required Future<void> Function(Future<void> Function() action) runSafe,
    required Future<void> Function(
      String endpointId,
      Map<String, Object?> message,
    )
    sendJson,
    required Future<void> Function(String endpointId) disconnectSafe,
  }) : _native = native,
       _notifications = notifications,
       _emit = emit,
       _emitProgress = emitProgress,
       _safe = runSafe,
       _sendJson = sendJson,
       _disconnectSafe = disconnectSafe;

  final NearbyNative _native;
  final TransferNotificationController _notifications;
  final void Function(TransferEvent event) _emit;
  final void Function(TransferProgress progress) _emitProgress;
  final Future<void> Function(Future<void> Function() action) _safe;
  final Future<void> Function(String endpointId, Map<String, Object?> message)
  _sendJson;
  final Future<void> Function(String endpointId) _disconnectSafe;

  NearbySendJob? _job;
  final Set<int> _sentPids = <int>{};
  final Map<int, NearbyPayloadStatus> _terminal = <int, NearbyPayloadStatus>{};
  final Map<int, Completer<NearbyPayloadStatus>> _statusWaiters =
      <int, Completer<NearbyPayloadStatus>>{};
  final Map<int, bool> _acks = <int, bool>{};
  final Map<int, Completer<bool>> _ackWaiters = <int, Completer<bool>>{};

  bool _preparing = false;
  int _bundleSequence = 0;

  Future<void> sendFiles(
    String peerId,
    String endpointId,
    List<TransferFile> files,
  ) async {
    if (_job != null || _preparing) return;
    _preparing = true;
    final entries = <NearbySendEntry>[];
    try {
      for (final file in files) {
        if (file.isDirectory) {
          _emit(
            TransferFailed(failure: TransferFailure.unknown, peerId: peerId),
          );
          return;
        }
        if (file.isSplitApkBundle && file.allApkPaths.length >= 2) {
          final parts = file.allApkPaths;
          final bundleId = _nextBundleId(
            file.applicationPackageName ?? file.name,
          );
          final bundleName = NearbyProtocolCodec.safeFileName(file.name);
          for (var index = 0; index < parts.length; index++) {
            final partPath = parts[index];
            final partFile = File(partPath);
            if (!await partFile.exists()) {
              throw FileSystemException('APK part is unavailable.', partPath);
            }
            final partSize = await partFile.length();
            final segments = partFile.uri.pathSegments;
            final rawPartName =
                index == 0
                    ? 'base.apk'
                    : (segments.isNotEmpty && segments.last.isNotEmpty
                        ? segments.last
                        : 'split_$index.apk');
            entries.add(
              NearbySendEntry(
                source: partPath,
                name: NearbyProtocolCodec.safeApkPartName(index, rawPartName),
                size: partSize,
                bundleId: bundleId,
                bundleName: bundleName,
                packageName: file.applicationPackageName,
                bundleIndex: index,
                bundleTotal: parts.length,
              ),
            );
          }
          continue;
        }
        final source = file.sourcePath ?? file.contentUri?.toString();
        if (source == null) {
          _emit(
            TransferFailed(failure: TransferFailure.unknown, peerId: peerId),
          );
          return;
        }
        entries.add(
          NearbySendEntry(source: source, name: file.name, size: file.sizeBytes),
        );
      }
    } on Object catch (error, stack) {
      reportError(error, stack, source: 'nearby.sendFiles');
      _emit(TransferFailed(failure: TransferFailure.unknown, peerId: peerId));
      return;
    } finally {
      _preparing = false;
    }
    if (entries.isEmpty) return;
    final job = NearbySendJob(
      peerId: peerId,
      endpointId: endpointId,
      entries: entries,
    );
    _job = job;
    unawaited(_runSend(job));
  }

  String _nextBundleId(String seed) {
    final cleaned = seed
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
        .replaceAll(RegExp(r'\.{2,}'), '_');
    final prefixSeed =
        cleaned.isEmpty || cleaned == '.' || cleaned == '..' ? 'app' : cleaned;
    final suffix =
        '_${DateTime.now().millisecondsSinceEpoch}_${_bundleSequence++}';
    final maxPrefixLength = 64 - suffix.length;
    final prefix =
        prefixSeed.length > maxPrefixLength
            ? prefixSeed.substring(0, maxPrefixLength)
            : prefixSeed;
    return '$prefix$suffix';
  }

  Future<void> _runSend(NearbySendJob job) async {
    try {
      unawaited(_notifications.showTransferPreparing(sending: true));
      _emit(
        TransferStarted(
          peerId: job.peerId,
          direction: TransferDirection.send,
          fileCount: job.entries.length,
          totalBytes: job.totalBytes,
        ),
      );
      await _sendJson(job.endpointId, <String, Object?>{
        'k': 'plan',
        'n': job.entries.length,
        'total': job.totalBytes,
      });
      for (var i = 0; i < job.entries.length; i++) {
        if (job.aborted) return;
        final entry = job.entries[i];
        job
          ..currentIndex = i
          ..currentName = entry.name
          ..currentPid = null;
        // Reads the file once to get the real size and the SHA-256.
        final info = await _native.prepareFile(entry.source);
        if (job.aborted) return;
        final pid = await _native.sendFile(job.endpointId, entry.source);
        _sentPids.add(pid);
        job.currentPid = pid;
        await _sendJson(job.endpointId, <String, Object?>{
          'k': 'file',
          'pid': pid,
          'name': entry.name,
          'size': info.size,
          'sha': info.sha256,
          if (entry.bundleId != null) ...<String, Object?>{
            'bundleId': entry.bundleId,
            'bundleName': entry.bundleName ?? entry.name,
            if (entry.packageName != null && entry.packageName!.isNotEmpty)
              'packageName': entry.packageName,
            'bundleIndex': entry.bundleIndex,
            'bundleTotal': entry.bundleTotal,
          },
        });
        final status = await _waitForPayload(pid);
        if (job.aborted) return;
        if (status != NearbyPayloadStatus.success) {
          _failSend(
            job,
            status == NearbyPayloadStatus.canceled
                ? TransferFailure.cancelled
                : TransferFailure.connectionLost,
          );
          return;
        }
        final verified = await _waitForAck(pid).timeout(nearbyAckTimeout);
        if (job.aborted) return;
        if (!verified) {
          _failSend(job, TransferFailure.verificationFailed);
          return;
        }
        job.completedBytes += info.size;
        _terminal.remove(pid);
        _acks.remove(pid);
      }
      if (job.aborted) return;
      _job = null;
      _notifications.stop();
      _emit(
        TransferCompleted(
          peerId: job.peerId,
          direction: TransferDirection.send,
          fileCount: job.entries.length,
          totalBytes: job.totalBytes,
          duration: DateTime.now().difference(job.startedAt),
        ),
      );
    } on TimeoutException {
      _failSend(job, TransferFailure.connectionLost);
    } on PlatformException catch (error, stack) {
      reportError(error, stack, source: 'nearby.send');
      _failSend(job, NearbyPermissions.mapError(error));
    } catch (error, stack) {
      reportError(error, stack, source: 'nearby.send');
      _failSend(job, TransferFailure.unknown);
    }
  }

  void _failSend(NearbySendJob job, TransferFailure failure) {
    if (job.aborted) return;
    job.aborted = true;
    if (identical(_job, job)) _job = null;
    _notifications.stop();
    final pid = job.currentPid;
    if (pid != null) unawaited(_safe(() => _native.cancelPayload(pid)));
    _emit(TransferFailed(failure: failure, peerId: job.peerId));
    unawaited(_disconnectSafe(job.endpointId));
  }

  void onSendDone(int payloadId, NearbyPayloadStatus status) {
    if (_sentPids.contains(payloadId)) _completePayload(payloadId, status);
  }

  void onAck(Map<String, dynamic> message) {
    final pid = NearbyProtocolCodec.intOf(message['pid']);
    final ok = message['ok'];
    if (pid == null || ok is! bool || _job == null) return;
    _acks[pid] = ok;
    _ackWaiters.remove(pid)?.complete(ok);
  }

  void onAbort(String endpointId, Map<String, dynamic> message) {
    final job = _job;
    if (job == null || job.endpointId != endpointId) return;
    final failure =
        TransferFailure.values.asNameMap()[NearbyProtocolCodec.strOf(
              message['why'],
            ) ??
            ''] ??
        TransferFailure.unknown;
    _failSend(job, failure);
    _abortWaiters();
  }

  void reportProgress(int pid, int transferredBytes) {
    final job = _job;
    if (job == null || job.currentPid != pid) return;
    _emitProgress(
      TransferProgress(
        peerId: job.peerId,
        direction: TransferDirection.send,
        transferredBytes: job.completedBytes + transferredBytes,
        totalBytes: job.totalBytes,
        currentFileName: job.currentName,
        currentFileIndex: job.currentIndex,
        fileCount: job.entries.length,
      ),
    );
  }

  String? handleDisconnected(String endpointId) {
    final job = _job;
    if (job == null || job.endpointId != endpointId) return null;
    final uiPeerId = job.peerId;
    job.aborted = true;
    _job = null;
    _abortWaiters();
    return uiPeerId;
  }

  Future<void> cancelActive() async {
    final job = _job;
    if (job == null) return;
    job.aborted = true;
    _job = null;
    final pid = job.currentPid;
    if (pid != null) await _safe(() => _native.cancelPayload(pid));
    _abortWaiters();
  }

  void reset() {
    _job?.aborted = true;
    _job = null;
    _abortWaiters();
    _sentPids.clear();
    _terminal.clear();
    _acks.clear();
  }

  Future<NearbyPayloadStatus> _waitForPayload(int pid) {
    final known = _terminal[pid];
    if (known != null) return Future<NearbyPayloadStatus>.value(known);
    final waiter = Completer<NearbyPayloadStatus>();
    _statusWaiters[pid] = waiter;
    return waiter.future;
  }

  void _completePayload(int pid, NearbyPayloadStatus status) {
    _terminal[pid] = status;
    _statusWaiters.remove(pid)?.complete(status);
  }

  Future<bool> _waitForAck(int pid) {
    final known = _acks[pid];
    if (known != null) return Future<bool>.value(known);
    final waiter = Completer<bool>();
    _ackWaiters[pid] = waiter;
    return waiter.future;
  }

  /// Wakes up every waiting send loop so it can notice that it was aborted.
  void _abortWaiters() {
    final statusWaiters = List<Completer<NearbyPayloadStatus>>.of(
      _statusWaiters.values,
    );
    _statusWaiters.clear();
    for (final waiter in statusWaiters) {
      waiter.complete(NearbyPayloadStatus.canceled);
    }
    final ackWaiters = List<Completer<bool>>.of(_ackWaiters.values);
    _ackWaiters.clear();
    for (final waiter in ackWaiters) {
      waiter.complete(false);
    }
  }
}
