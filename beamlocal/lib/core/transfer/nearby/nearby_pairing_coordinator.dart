import 'dart:async';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../../diagnostics/error_reporter.dart';
import '../../native/nearby_native.dart';
import '../pairing_payload.dart';
import '../transfer_models.dart';
import 'nearby_permissions.dart';
import 'nearby_protocol_codec.dart';
import 'transfer_notification_controller.dart';

/// Coordinates Nearby advertising, discovery, connection requests, and QR
/// HMAC proof verification for both receiver and sender roles.
final class NearbyPairingCoordinator {
  NearbyPairingCoordinator({
    required NearbyNative native,
    required TransferNotificationController notifications,
    required void Function(TransferEvent event) emit,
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
       _safe = runSafe,
       _sendJson = sendJson,
       _disconnectSafe = disconnectSafe;

  final NearbyNative _native;
  final TransferNotificationController _notifications;
  final void Function(TransferEvent event) _emit;
  final Future<void> Function(Future<void> Function() action) _safe;
  final Future<void> Function(String endpointId, Map<String, Object?> message)
  _sendJson;
  final Future<void> Function(String endpointId) _disconnectSafe;

  String _deviceName = nearbyGenericName;
  String? _modelName;

  // Receiver pairing & authorization state.
  PairingPayload? _pairing;
  final Set<String> _incomingEndpoints = <String>{};
  final Set<String> _awaitingProof = <String>{};
  final Set<String> _authorized = <String>{};
  final Map<String, Timer> _proofTimers = <String, Timer>{};
  final Map<String, String> _tokens = <String, String>{};
  final Map<String, String> _peerNames = <String, String>{};

  // Sender discovery & QR session state.
  final Map<String, NearbyEndpoint> _endpoints = <String, NearbyEndpoint>{};
  final Map<String, String> _sessionToEndpoint = <String, String>{};
  PairingPayload? _qrPayload;
  String? _qrEndpointId;
  Completer<String?>? _sessionWaiter;
  String? _sessionWaiterId;
  Timer? _helloTimer;

  bool isAuthorized(String endpointId) => _authorized.contains(endpointId);

  /// Maps the id the screen uses back to the Nearby endpoint id.
  String endpointFor(String peerId) {
    final qr = _qrPayload;
    final qrEndpoint = _qrEndpointId;
    if (qr != null && qrEndpoint != null && peerId == qr.sessionId) {
      return qrEndpoint;
    }
    return _sessionToEndpoint[peerId] ?? peerId;
  }

  /// The screens ask for the generic app name; other phones should see this
  /// phone's real model instead (for example "Redmi 8A").
  Future<String> _resolveDeviceName(String requested) async {
    if (requested != nearbyGenericName) return requested;
    final known = _modelName;
    if (known != null) return known;
    var name = requested;
    try {
      final info = await DeviceInfoPlugin().androidInfo;
      final brand = info.brand.trim();
      final model = info.model.trim();
      if (model.isNotEmpty) {
        final brandInModel =
            brand.isEmpty || model.toLowerCase().startsWith(brand.toLowerCase());
        name =
            brandInModel
                ? model
                : '${brand[0].toUpperCase()}${brand.substring(1)} $model';
      }
    } on Exception catch (error, stack) {
      reportError(error, stack, source: 'nearby.name');
    }
    _modelName = name;
    return name;
  }

  Future<PairingPayload> startReceiving({required String deviceName}) async {
    _deviceName = await _resolveDeviceName(deviceName);
    final payload = PairingPayload.generate(deviceName: _deviceName);
    _pairing = payload;
    final failure = await NearbyPermissions.prepare(
      advertise: true,
      discover: false,
    );
    if (failure != null) {
      _emit(TransferFailed(failure: failure));
      return payload;
    }
    try {
      await _native.stopAdvertising();
      await _native.startAdvertising(
        name: '${payload.sessionId}|${payload.deviceName}',
        serviceId: nearbyServiceId,
      );
      await _notifications.showReadyToReceive();
    } on PlatformException catch (error, stack) {
      if (!NearbyPermissions.isAlreadyActive(error)) {
        reportError(error, stack, source: 'nearby.advertise');
        _emit(TransferFailed(failure: NearbyPermissions.mapError(error)));
      }
    }
    return payload;
  }

  Future<void> startDiscovery({required String deviceName}) async {
    _deviceName = await _resolveDeviceName(deviceName);
    final failure = await NearbyPermissions.prepare(
      advertise: false,
      discover: true,
    );
    if (failure != null) {
      _emit(TransferFailed(failure: failure));
      return;
    }
    await _beginDiscovery();
  }

  Future<bool> _beginDiscovery() async {
    try {
      await _native.stopDiscovery();
      _endpoints.clear();
      _sessionToEndpoint.clear();
      await _native.startDiscovery(serviceId: nearbyServiceId);
      return true;
    } on PlatformException catch (error, stack) {
      if (NearbyPermissions.isAlreadyActive(error)) return true;
      reportError(error, stack, source: 'nearby.discovery');
      _emit(TransferFailed(failure: NearbyPermissions.mapError(error)));
      return false;
    }
  }

  void onEndpointFound(
    String endpointId,
    String endpointName,
    String serviceId,
  ) {
    if (serviceId != nearbyServiceId) return;
    final match = nearbyAdvertisedNamePattern.firstMatch(endpointName);
    if (match == null) return;
    final sessionId = match.group(1)!;
    final name = NearbyProtocolCodec.cleanLabel(match.group(2)!);
    if (name.isEmpty) return;
    _endpoints[endpointId] = NearbyEndpoint(sessionId: sessionId, name: name);
    _sessionToEndpoint[sessionId] = endpointId;
    _emit(PeerFound(TransferPeer(id: endpointId, name: name)));
    final waiter = _sessionWaiter;
    if (waiter != null &&
        _sessionWaiterId == sessionId &&
        !waiter.isCompleted) {
      waiter.complete(endpointId);
    }
  }

  void onEndpointLost(String endpointId) {
    final endpoint = _endpoints.remove(endpointId);
    if (endpoint != null) _sessionToEndpoint.remove(endpoint.sessionId);
    _emit(PeerLost(endpointId));
  }

  Future<void> connect(TransferPeer peer) async {
    _qrPayload = null;
    _qrEndpointId = null;
    await _requestConnection(peer.id);
  }

  Future<void> connectWithQr(PairingPayload payload) async {
    final failure = await NearbyPermissions.prepare(
      advertise: false,
      discover: true,
    );
    if (failure != null) {
      _emit(TransferFailed(failure: failure));
      return;
    }
    var endpointId = _sessionToEndpoint[payload.sessionId];
    if (endpointId == null) {
      final waiter = Completer<String?>();
      _sessionWaiter = waiter;
      _sessionWaiterId = payload.sessionId;
      if (!await _beginDiscovery()) {
        _sessionWaiter = null;
        _sessionWaiterId = null;
        return;
      }
      endpointId = await waiter.future.timeout(
        nearbyDiscoveryTimeout,
        onTimeout: () => null,
      );
      if (identical(_sessionWaiter, waiter)) {
        _sessionWaiter = null;
        _sessionWaiterId = null;
      }
    }
    if (endpointId == null) {
      _emit(const TransferFailed(failure: TransferFailure.connectionLost));
      return;
    }
    _qrPayload = payload;
    _qrEndpointId = endpointId;
    await _requestConnection(endpointId, qr: payload);
  }

  Future<void> _requestConnection(
    String endpointId, {
    PairingPayload? qr,
  }) async {
    final nickname =
        qr == null ? _deviceName : 'qr|${qr.sessionId}|$_deviceName';
    try {
      await _native.requestConnection(name: nickname, endpointId: endpointId);
    } on PlatformException catch (error, stack) {
      reportError(error, stack, source: 'nearby.request');
      _emit(
        TransferFailed(
          failure: NearbyPermissions.mapError(error),
          peerId: endpointId,
        ),
      );
    }
  }

  void onConnectionInitiated(
    String endpointId,
    String rawName,
    String digits,
    String rawToken, {
    required bool incoming,
  }) {
    if (incoming) {
      _incomingEndpoints.add(endpointId);
      _onIncomingInitiated(endpointId, rawName, digits, rawToken);
    } else {
      _onOutgoingInitiated(endpointId, digits, rawToken);
    }
  }

  void _onIncomingInitiated(
    String endpointId,
    String rawName,
    String digits,
    String rawToken,
  ) {
    final sender = NearbyProtocolCodec.parseSenderName(rawName);
    _tokens[endpointId] = rawToken;
    _peerNames[endpointId] = sender.name;
    final pairing = _pairing;
    if (pairing != null && sender.qrSession == pairing.sessionId) {
      // The sender says it scanned our QR code. Accept the connection, but
      // trust nothing until the proof arrives.
      _awaitingProof.add(endpointId);
      _proofTimers[endpointId] = Timer(
        nearbyProofTimeout,
        () => _dropUnproven(endpointId),
      );
      unawaited(_accept(endpointId));
    } else {
      _emit(
        ConnectionRequested(
          peer: _peerFor(endpointId),
          authCode: digits,
          incoming: true,
        ),
      );
    }
  }

  void _onOutgoingInitiated(String endpointId, String digits, String rawToken) {
    _tokens[endpointId] = rawToken;
    _peerNames[endpointId] =
        _endpoints[endpointId]?.name ?? nearbyGenericName;
    if (_qrEndpointId != endpointId) {
      _emit(
        ConnectionRequested(
          peer: _peerFor(endpointId),
          authCode: digits,
          incoming: false,
        ),
      );
    }
    unawaited(_accept(endpointId));
  }

  void onConnectionResult(String endpointId, NearbyConnectionStatus status) {
    if (_incomingEndpoints.contains(endpointId)) {
      _onReceiverResult(endpointId, status);
    } else {
      _onSenderResult(endpointId, status);
    }
  }

  void _onReceiverResult(String endpointId, NearbyConnectionStatus status) {
    switch (status) {
      case NearbyConnectionStatus.connected:
        if (!_awaitingProof.contains(endpointId)) {
          _emit(PeerConnected(_peerFor(endpointId)));
        }
      case NearbyConnectionStatus.rejected:
        _emit(
          TransferFailed(
            failure: TransferFailure.connectionRejected,
            peerId: endpointId,
          ),
        );
      case NearbyConnectionStatus.error:
        _emit(
          TransferFailed(failure: TransferFailure.unknown, peerId: endpointId),
        );
    }
  }

  void _onSenderResult(String endpointId, NearbyConnectionStatus status) {
    switch (status) {
      case NearbyConnectionStatus.connected:
        if (_qrEndpointId == endpointId) {
          unawaited(_sendHello(endpointId));
        } else {
          _emit(PeerConnected(_peerFor(endpointId)));
        }
      case NearbyConnectionStatus.rejected:
        _emit(
          TransferFailed(
            failure: TransferFailure.connectionRejected,
            peerId: endpointId,
          ),
        );
      case NearbyConnectionStatus.error:
        _emit(
          TransferFailed(failure: TransferFailure.unknown, peerId: endpointId),
        );
    }
  }

  Future<void> acceptConnection(String peerId) async {
    _authorized.add(peerId);
    await _accept(peerId);
  }

  Future<void> rejectConnection(String peerId) =>
      _safe(() => _native.rejectConnection(peerId));

  Future<void> _accept(String endpointId) async {
    try {
      await _native.acceptConnection(endpointId);
    } on PlatformException catch (error, stack) {
      reportError(error, stack, source: 'nearby.accept');
      _emit(
        TransferFailed(
          failure: NearbyPermissions.mapError(error),
          peerId: endpointId,
        ),
      );
    }
  }

  void _dropUnproven(String endpointId) {
    _proofTimers.remove(endpointId)?.cancel();
    if (!_awaitingProof.remove(endpointId)) return;
    unawaited(_disconnectSafe(endpointId));
    _emit(
      TransferFailed(
        failure: TransferFailure.connectionRejected,
        peerId: endpointId,
      ),
    );
  }

  void onHello(String endpointId, Map<String, dynamic> message) {
    final pairing = _pairing;
    final token = _tokens[endpointId];
    final proof = message['proof'];
    if (!_awaitingProof.contains(endpointId) ||
        pairing == null ||
        token == null ||
        proof is! String) {
      return;
    }
    if (!pairing.verifyProof(proof, token)) {
      _dropUnproven(endpointId);
      return;
    }
    _proofTimers.remove(endpointId)?.cancel();
    _awaitingProof.remove(endpointId);
    _authorized.add(endpointId);
    unawaited(_sendJson(endpointId, <String, Object?>{'k': 'hello_ok'}));
    _emit(PeerConnected(_peerFor(endpointId)));
  }

  Future<void> _sendHello(String endpointId) async {
    final payload = _qrPayload;
    final token = _tokens[endpointId];
    if (payload == null || token == null) return;
    _helloTimer?.cancel();
    _helloTimer = Timer(nearbyProofTimeout, () {
      _emit(
        TransferFailed(
          failure: TransferFailure.connectionRejected,
          peerId: endpointId,
        ),
      );
      unawaited(_disconnectSafe(endpointId));
    });
    await _sendJson(endpointId, <String, Object?>{
      'k': 'hello',
      'proof': payload.proofFor(token),
    });
  }

  void onHelloOk(String endpointId) {
    final payload = _qrPayload;
    if (payload == null || _qrEndpointId != endpointId) return;
    _helloTimer?.cancel();
    _emit(
      PeerConnected(
        TransferPeer(id: payload.sessionId, name: payload.deviceName),
      ),
    );
  }

  void onDisconnected(String endpointId) {
    _proofTimers.remove(endpointId)?.cancel();
    _awaitingProof.remove(endpointId);
    _authorized.remove(endpointId);
    _incomingEndpoints.remove(endpointId);
    if (_qrEndpointId == endpointId) _helloTimer?.cancel();
  }

  void reset() {
    for (final timer in _proofTimers.values) {
      timer.cancel();
    }
    _proofTimers.clear();
    _helloTimer?.cancel();
    _helloTimer = null;
    _incomingEndpoints.clear();
    _awaitingProof.clear();
    _authorized.clear();
    _tokens.clear();
    _peerNames.clear();
    _pairing = null;
    _qrPayload = null;
    _qrEndpointId = null;
    final waiter = _sessionWaiter;
    if (waiter != null && !waiter.isCompleted) waiter.complete(null);
    _sessionWaiter = null;
    _sessionWaiterId = null;
    _endpoints.clear();
    _sessionToEndpoint.clear();
  }

  TransferPeer _peerFor(String endpointId) => TransferPeer(
    id: endpointId,
    name: _peerNames[endpointId] ?? nearbyGenericName,
  );
}
