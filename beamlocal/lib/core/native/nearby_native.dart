import 'dart:typed_data';

import 'package:flutter/services.dart'
    show EventChannel, MethodChannel, PlatformException;

/// Dart side of Fast Flow's own Nearby Connections layer (`FastFlowNearby.kt`).
///
/// Calls go through a method channel. Everything that happens later (a phone
/// found, a message received, progress...) arrives as a [NearbyNativeEvent].
class NearbyNative {
  NearbyNative({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  }) : _methods = methodChannel ?? const MethodChannel(_methodChannelName),
       _eventChannel = eventChannel ?? const EventChannel(_eventChannelName);

  static const String _methodChannelName = 'com.fastflow.transfer/nearby';
  static const String _eventChannelName = 'com.fastflow.transfer/nearby_events';

  final MethodChannel _methods;
  final EventChannel _eventChannel;

  Stream<NearbyNativeEvent>? _events;

  /// All events from the native layer. Safe to listen to more than once.
  Stream<NearbyNativeEvent> get events => _events ??= _eventChannel
      .receiveBroadcastStream()
      .expand<NearbyNativeEvent>((raw) {
        final event = NearbyNativeEvent._fromMap(raw);
        return event == null ? const <NearbyNativeEvent>[] : [event];
      })
      .asBroadcastStream();

  Future<void> startAdvertising({
    required String name,
    required String serviceId,
  }) => _methods.invokeMethod<void>('startAdvertising', <String, Object?>{
    'name': name,
    'serviceId': serviceId,
  });

  Future<void> stopAdvertising() =>
      _methods.invokeMethod<void>('stopAdvertising');

  Future<void> startDiscovery({required String serviceId}) => _methods
      .invokeMethod<void>('startDiscovery', <String, Object?>{
        'serviceId': serviceId,
      });

  Future<void> stopDiscovery() => _methods.invokeMethod<void>('stopDiscovery');

  Future<void> requestConnection({
    required String name,
    required String endpointId,
  }) => _methods.invokeMethod<void>('requestConnection', <String, Object?>{
    'name': name,
    'endpointId': endpointId,
  });

  Future<void> acceptConnection(String endpointId) => _methods
      .invokeMethod<void>('acceptConnection', <String, Object?>{
        'endpointId': endpointId,
      });

  Future<void> rejectConnection(String endpointId) => _methods
      .invokeMethod<void>('rejectConnection', <String, Object?>{
        'endpointId': endpointId,
      });

  Future<void> disconnect(String endpointId) => _methods
      .invokeMethod<void>('disconnect', <String, Object?>{
        'endpointId': endpointId,
      });

  Future<void> stopAll() => _methods.invokeMethod<void>('stopAll');

  /// Sends a small message. Returns the payload id.
  Future<int> sendBytes(String endpointId, Uint8List bytes) async {
    final id = await _methods.invokeMethod<int>('sendBytes', <String, Object?>{
      'endpointId': endpointId,
      'bytes': bytes,
    });
    return id ?? 0;
  }

  /// Reads the file once and returns its size and SHA-256.
  /// [source] is a plain path or a `content://` address.
  Future<NearbyFileInfo> prepareFile(String source) async {
    final reply = await _methods.invokeMapMethod<String, Object?>(
      'prepareFile',
      <String, Object?>{'source': source},
    );
    final size = reply?['size'];
    final sha = reply?['sha256'];
    if (size is! int || sha is! String) {
      throw PlatformException(
        code: 'prepare_failed',
        message: 'The native layer returned an unexpected reply.',
      );
    }
    return NearbyFileInfo(size: size, sha256: sha);
  }

  /// Sends a file straight from a path or a `content://` address, with no
  /// temporary copy. Returns the payload id.
  Future<int> sendFile(String endpointId, String source) async {
    final id = await _methods.invokeMethod<int>('sendFile', <String, Object?>{
      'endpointId': endpointId,
      'source': source,
    });
    return id ?? 0;
  }

  /// Starts the foreground service (keeps a transfer alive in the background)
  /// or updates its notification. [progress] is 0..100, or -1 for no bar.
  /// Must be called while the app is visible.
  Future<void> startForeground({
    required String title,
    required String text,
    required int progress,
    required bool sending,
    required String channelName,
  }) => _methods.invokeMethod<void>('startForeground', <String, Object?>{
    'title': title,
    'text': text,
    'progress': progress,
    'sending': sending,
    'channelName': channelName,
  });

  Future<void> stopForeground() => _methods.invokeMethod<void>('stopForeground');

  Future<void> cancelPayload(int payloadId) => _methods.invokeMethod<void>(
    'cancelPayload',
    <String, Object?>{'payloadId': payloadId},
  );
}

/// Size and SHA-256 of a file that is about to be sent.
final class NearbyFileInfo {
  const NearbyFileInfo({required this.size, required this.sha256});

  final int size;
  final String sha256;
}

enum NearbyConnectionStatus { connected, rejected, error }

enum NearbyPayloadStatus { success, failure, canceled }

sealed class NearbyNativeEvent {
  const NearbyNativeEvent();

  static NearbyNativeEvent? _fromMap(Object? raw) {
    if (raw is! Map) return null;
    final type = raw['type'];
    final id = raw['id'];
    final pid = raw['pid'];
    switch (type) {
      case 'endpointFound':
        final name = raw['name'];
        final serviceId = raw['serviceId'];
        if (id is String && name is String && serviceId is String) {
          return NativeEndpointFound(id: id, name: name, serviceId: serviceId);
        }
      case 'endpointLost':
        if (id is String) return NativeEndpointLost(id);
      case 'connectionInitiated':
        final name = raw['name'];
        final digits = raw['digits'];
        final rawToken = raw['rawToken'];
        final incoming = raw['incoming'];
        if (id is String &&
            name is String &&
            digits is String &&
            rawToken is String &&
            incoming is bool) {
          return NativeConnectionInitiated(
            id: id,
            name: name,
            digits: digits,
            rawToken: rawToken,
            incoming: incoming,
          );
        }
      case 'connectionResult':
        if (id is String) {
          return NativeConnectionResult(
            id: id,
            status: switch (raw['status']) {
              'connected' => NearbyConnectionStatus.connected,
              'rejected' => NearbyConnectionStatus.rejected,
              _ => NearbyConnectionStatus.error,
            },
          );
        }
      case 'disconnected':
        if (id is String) return NativeDisconnected(id);
      case 'bytes':
        final bytes = raw['bytes'];
        if (id is String && bytes is Uint8List) {
          return NativeBytes(id: id, bytes: bytes);
        }
      case 'fileAnnounced':
        if (id is String && pid is int) {
          return NativeFileAnnounced(id: id, payloadId: pid);
        }
      case 'progress':
        final transferred = raw['transferred'];
        final total = raw['total'];
        final incoming = raw['incoming'];
        if (id is String &&
            pid is int &&
            transferred is int &&
            total is int &&
            incoming is bool) {
          return NativeProgress(
            id: id,
            payloadId: pid,
            transferredBytes: transferred,
            totalBytes: total,
            incoming: incoming,
          );
        }
      case 'sendDone':
        if (pid is int) {
          return NativeSendDone(
            payloadId: pid,
            status: _payloadStatus(raw['status']),
          );
        }
      case 'receiveFailed':
        if (pid is int) {
          return NativeReceiveFailed(
            payloadId: pid,
            status: _payloadStatus(raw['status']),
          );
        }
      case 'fileReady':
        final path = raw['path'];
        final sha = raw['sha256'];
        final size = raw['size'];
        if (id is String &&
            pid is int &&
            path is String &&
            sha is String &&
            size is int) {
          return NativeFileReady(
            id: id,
            payloadId: pid,
            path: path,
            sha256: sha,
            size: size,
          );
        }
      case 'fileCopyFailed':
        if (pid is int) {
          return NativeFileCopyFailed(
            payloadId: pid,
            storageFull: raw['reason'] == 'storage',
          );
        }
    }
    return null;
  }

  static NearbyPayloadStatus _payloadStatus(Object? value) => switch (value) {
    'success' => NearbyPayloadStatus.success,
    'canceled' => NearbyPayloadStatus.canceled,
    _ => NearbyPayloadStatus.failure,
  };
}

/// A nearby phone started advertising Fast Flow.
final class NativeEndpointFound extends NearbyNativeEvent {
  const NativeEndpointFound({
    required this.id,
    required this.name,
    required this.serviceId,
  });

  final String id;
  final String name;
  final String serviceId;
}

final class NativeEndpointLost extends NearbyNativeEvent {
  const NativeEndpointLost(this.id);

  final String id;
}

/// A connection is being set up. [digits] is the 4-digit code both phones
/// show; [rawToken] is the long secret token (hex) used for QR pairing.
final class NativeConnectionInitiated extends NearbyNativeEvent {
  const NativeConnectionInitiated({
    required this.id,
    required this.name,
    required this.digits,
    required this.rawToken,
    required this.incoming,
  });

  final String id;
  final String name;
  final String digits;
  final String rawToken;
  final bool incoming;
}

final class NativeConnectionResult extends NearbyNativeEvent {
  const NativeConnectionResult({required this.id, required this.status});

  final String id;
  final NearbyConnectionStatus status;
}

final class NativeDisconnected extends NearbyNativeEvent {
  const NativeDisconnected(this.id);

  final String id;
}

/// A small message arrived.
final class NativeBytes extends NearbyNativeEvent {
  const NativeBytes({required this.id, required this.bytes});

  final String id;
  final Uint8List bytes;
}

/// The other phone started sending a file.
final class NativeFileAnnounced extends NearbyNativeEvent {
  const NativeFileAnnounced({required this.id, required this.payloadId});

  final String id;
  final int payloadId;
}

final class NativeProgress extends NearbyNativeEvent {
  const NativeProgress({
    required this.id,
    required this.payloadId,
    required this.transferredBytes,
    required this.totalBytes,
    required this.incoming,
  });

  final String id;
  final int payloadId;
  final int transferredBytes;
  final int totalBytes;
  final bool incoming;
}

/// A file we sent finished (or failed).
final class NativeSendDone extends NearbyNativeEvent {
  const NativeSendDone({required this.payloadId, required this.status});

  final int payloadId;
  final NearbyPayloadStatus status;
}

/// A file we were receiving failed or was cancelled.
final class NativeReceiveFailed extends NearbyNativeEvent {
  const NativeReceiveFailed({required this.payloadId, required this.status});

  final int payloadId;
  final NearbyPayloadStatus status;
}

/// A received file was copied to [path] (a `.part` file in the app folder)
/// and its SHA-256 was computed while copying.
final class NativeFileReady extends NearbyNativeEvent {
  const NativeFileReady({
    required this.id,
    required this.payloadId,
    required this.path,
    required this.sha256,
    required this.size,
  });

  final String id;
  final int payloadId;
  final String path;
  final String sha256;
  final int size;
}

final class NativeFileCopyFailed extends NearbyNativeEvent {
  const NativeFileCopyFailed({
    required this.payloadId,
    required this.storageFull,
  });

  final int payloadId;
  final bool storageFull;
}
