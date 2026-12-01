import 'dart:async';
import 'dart:typed_data';

import '../diagnostics/error_reporter.dart';
import '../native/native_bridge.dart';
import '../native/nearby_native.dart';
import '../storage/transfer_file.dart';
import 'nearby/nearby_pairing_coordinator.dart';
import 'nearby/nearby_protocol_codec.dart';
import 'nearby/nearby_receiver_session.dart';
import 'nearby/nearby_sender_session.dart';
import 'nearby/transfer_notification_controller.dart';
import 'pairing_payload.dart';
import 'transfer_models.dart';
import 'transfer_service.dart';

/// Orchestrates BeamLocal's P2P transfer engine over Google Nearby
/// Connections (`FastFlowNearby.kt`), wiring pairing, sender, receiver, and
/// foreground notifications (peer ids: endpoint id or QR session id).
final class NearbyTransferService implements TransferService {
  NearbyTransferService({
    FastFlowNativeBridge bridge = const FastFlowNativeBridge(),
    NearbyNative? nearby,
  }) : _native = nearby ?? NearbyNative() {
    _notifications = TransferNotificationController(_native);
    _pairingCoordinator = NearbyPairingCoordinator(
      native: _native,
      notifications: _notifications,
      emit: _emit,
      runSafe: _safe,
      sendJson: _sendJson,
      disconnectSafe: _disconnectSafe,
    );
    _sender = NearbySenderSession(
      native: _native,
      notifications: _notifications,
      emit: _emit,
      emitProgress: _emitProgress,
      runSafe: _safe,
      sendJson: _sendJson,
      disconnectSafe: _disconnectSafe,
    );
    _receiver = NearbyReceiverSession(
      bridge: bridge,
      native: _native,
      notifications: _notifications,
      isAuthorized: _pairingCoordinator.isAuthorized,
      emit: _emit,
      emitProgress: _emitProgress,
      runSafe: _safe,
      sendJson: _sendJson,
      disconnectSafe: _disconnectSafe,
    );
  }

  final NearbyNative _native;
  late final TransferNotificationController _notifications;
  late final NearbyPairingCoordinator _pairingCoordinator;
  late final NearbySenderSession _sender;
  late final NearbyReceiverSession _receiver;
  final StreamController<TransferEvent> _controller =
      StreamController<TransferEvent>.broadcast();

  StreamSubscription<NearbyNativeEvent>? _subscription;
  Future<void> _queue = Future<void>.value();
  DateTime _lastProgress = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  Stream<TransferEvent> get events => _controller.stream;

  void _emit(TransferEvent event) {
    if (!_controller.isClosed) _controller.add(event);
  }

  void _listen() {
    _subscription ??= _native.events.listen(
      _onNativeEvent,
      onError: (Object error, StackTrace stack) {
        reportError(error, stack, source: 'nearby.events');
      },
    );
  }

  /// Runs start/stop operations one after the other, so a late `stop()` from
  /// a closed screen can never undo a `startReceiving()` of the next screen.
  Future<T> _serialized<T>(Future<T> Function() action) {
    final next = _queue.then((_) => action());
    _queue = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<void> _safe(Future<void> Function() action) async {
    try {
      await action();
    } on Exception catch (error, stack) {
      reportError(error, stack, source: 'nearby');
    }
  }

  void _onNativeEvent(NearbyNativeEvent event) {
    switch (event) {
      case NativeEndpointFound(:final id, :final name, :final serviceId):
        _pairingCoordinator.onEndpointFound(id, name, serviceId);
      case NativeEndpointLost(:final id):
        _pairingCoordinator.onEndpointLost(id);
      case final NativeConnectionInitiated e:
        _pairingCoordinator.onConnectionInitiated(
          e.id, e.name, e.digits, e.rawToken,
          incoming: e.incoming,
        );
      case NativeConnectionResult(:final id, :final status):
        _pairingCoordinator.onConnectionResult(id, status);
      case NativeDisconnected(:final id):
        _onDisconnected(id);
      case NativeBytes(:final id, :final bytes):
        _onBytes(id, bytes);
      case NativeFileAnnounced(:final id, :final payloadId):
        _receiver.onFileAnnounced(id, payloadId);
      case final NativeProgress e:
        (e.incoming ? _receiver.reportProgress : _sender.reportProgress)(
          e.payloadId,
          e.transferredBytes,
        );
      case NativeSendDone(:final payloadId, :final status):
        _sender.onSendDone(payloadId, status);
      case NativeReceiveFailed(:final payloadId, :final status):
        _receiver.onReceiveFailed(payloadId, status);
      case final NativeFileReady e:
        _receiver.onFileReady(e.id, e.payloadId, e.path, e.sha256, e.size);
      case NativeFileCopyFailed(:final payloadId, :final storageFull):
        _receiver.onFileCopyFailed(payloadId, storageFull);
    }
  }

  @override
  Future<PairingPayload> startReceiving({required String deviceName}) =>
      _serialized(() {
        _listen();
        return _pairingCoordinator.startReceiving(deviceName: deviceName);
      });

  @override
  Future<void> acceptConnection(String peerId) =>
      _pairingCoordinator.acceptConnection(peerId);

  @override
  Future<void> rejectConnection(String peerId) =>
      _pairingCoordinator.rejectConnection(peerId);

  @override
  Future<void> startDiscovery({required String deviceName}) =>
      _serialized(() {
        _listen();
        return _pairingCoordinator.startDiscovery(deviceName: deviceName);
      });

  @override
  Future<void> stopDiscovery() =>
      _serialized(() => _safe(() => _native.stopDiscovery()));

  @override
  Future<void> connect(TransferPeer peer) async {
    _listen();
    await _pairingCoordinator.connect(peer);
  }

  @override
  Future<void> connectWithQr(PairingPayload payload) async {
    _listen();
    await _pairingCoordinator.connectWithQr(payload);
  }

  @override
  Future<void> sendFiles(String peerId, List<TransferFile> files) =>
      _sender.sendFiles(peerId, _pairingCoordinator.endpointFor(peerId), files);

  void _onBytes(String endpointId, Uint8List bytes) {
    final message = NearbyProtocolCodec.decode(bytes);
    if (message == null) return;
    switch (message['k']) {
      case 'hello':
        _pairingCoordinator.onHello(endpointId, message);
      case 'hello_ok':
        _pairingCoordinator.onHelloOk(endpointId);
      case 'plan':
        _receiver.onPlan(endpointId, message);
      case 'file':
        _receiver.onFileMeta(endpointId, message);
      case 'ack':
        _sender.onAck(message);
      case 'abort':
        _sender.onAbort(endpointId, message);
    }
  }

  void _onDisconnected(String endpointId) {
    _pairingCoordinator.onDisconnected(endpointId);
    final uiPeerId = _sender.handleDisconnected(endpointId);
    final wasReceivingFromPeer = _receiver.handleDisconnected(endpointId);
    if (uiPeerId != null || wasReceivingFromPeer) _notifications.stop();
    _emit(PeerDisconnected(uiPeerId ?? endpointId));
  }

  @override
  Future<void> cancel(String peerId) async {
    final endpointId = _pairingCoordinator.endpointFor(peerId);
    await _sender.cancelActive();
    _receiver.cancelActive();
    _notifications.stop();
    await _disconnectSafe(endpointId);
    _emit(TransferFailed(failure: TransferFailure.cancelled, peerId: peerId));
  }

  @override
  Future<void> stop() => _serialized(() async {
    _notifications.stop();
    _pairingCoordinator.reset();
    _sender.reset();
    _receiver.reset();
    await _safe(() => _native.stopDiscovery());
    await _safe(() => _native.stopAdvertising());
    await _safe(() => _native.stopAll());
  });

  Future<void> _disconnectSafe(String endpointId) =>
      _safe(() => _native.disconnect(endpointId));

  Future<void> _sendJson(String endpointId, Map<String, Object?> message) =>
      _safe(() async {
        await _native.sendBytes(endpointId, NearbyProtocolCodec.encode(message));
      });

  /// Progress updates can come many times per second; the screen only needs
  /// a few per second.
  static const Duration _progressGap = Duration(milliseconds: 150);

  void _emitProgress(TransferProgress progress) {
    final now = DateTime.now();
    if (progress.fraction < 1 && now.difference(_lastProgress) < _progressGap) {
      return;
    }
    _lastProgress = now;
    _emit(progress);
    _notifications.updateProgress(progress);
  }
}
