import 'dart:async';

import '../storage/transfer_file.dart';
import 'pairing_payload.dart';
import 'transfer_models.dart';
import 'transfer_service.dart';

/// A simulated engine, used to build and test the screens without Bluetooth,
/// Wi-Fi or a second phone. It behaves like a real one: it finds a demo
/// device, asks for confirmation, then reports progress and completion.
final class FakeTransferService implements TransferService {
  FakeTransferService({
    this.bytesPerTick = 4 * 1024 * 1024,
    this.tick = const Duration(milliseconds: 200),
  });

  /// How many bytes each simulated tick transfers.
  final int bytesPerTick;
  final Duration tick;

  static const TransferPeer _demoPeer = TransferPeer(
    id: 'demo-1',
    name: 'Demo phone',
  );
  static const String _demoAuthCode = '4821';

  final StreamController<TransferEvent> _controller =
      StreamController<TransferEvent>.broadcast();
  final Map<String, Timer> _transfers = <String, Timer>{};
  Timer? _discoveryTimer;
  Timer? _incomingTimer;

  @override
  Stream<TransferEvent> get events => _controller.stream;

  void _emit(TransferEvent event) {
    if (!_controller.isClosed) _controller.add(event);
  }

  @override
  Future<void> startDiscovery({required String deviceName}) async {
    _discoveryTimer?.cancel();
    _discoveryTimer = Timer(
      const Duration(seconds: 1),
      () => _emit(const PeerFound(_demoPeer)),
    );
  }

  @override
  Future<void> stopDiscovery() async {
    _discoveryTimer?.cancel();
    _discoveryTimer = null;
  }

  @override
  Future<PairingPayload> startReceiving({required String deviceName}) async {
    final payload = PairingPayload.generate(deviceName: deviceName);
    _incomingTimer?.cancel();
    _incomingTimer = Timer(
      const Duration(seconds: 3),
      () => _emit(
        const ConnectionRequested(
          peer: _demoPeer,
          authCode: _demoAuthCode,
          incoming: true,
        ),
      ),
    );
    return payload;
  }

  @override
  Future<void> connectWithQr(PairingPayload payload) async {
    final peer = TransferPeer(id: payload.sessionId, name: payload.deviceName);
    Timer(const Duration(seconds: 1), () => _emit(PeerConnected(peer)));
  }

  @override
  Future<void> connect(TransferPeer peer) async {
    _emit(
      ConnectionRequested(
        peer: peer,
        authCode: _demoAuthCode,
        incoming: false,
      ),
    );
    Timer(const Duration(seconds: 1), () => _emit(PeerConnected(peer)));
  }

  @override
  Future<void> acceptConnection(String peerId) async {
    _emit(PeerConnected(TransferPeer(id: peerId, name: _demoPeer.name)));
    _simulate(
      peerId: peerId,
      direction: TransferDirection.receive,
      names: const <String>['IMG_0001.jpg', 'IMG_0002.jpg', 'clip.mp4'],
      sizes: const <int>[3 * 1024 * 1024, 4 * 1024 * 1024, 9 * 1024 * 1024],
    );
  }

  @override
  Future<void> rejectConnection(String peerId) async {
    _emit(
      TransferFailed(
        failure: TransferFailure.connectionRejected,
        peerId: peerId,
      ),
    );
  }

  @override
  Future<void> sendFiles(String peerId, List<TransferFile> files) async {
    _simulate(
      peerId: peerId,
      direction: TransferDirection.send,
      names: files.map((file) => file.name).toList(growable: false),
      sizes: files.map((file) => file.sizeBytes).toList(growable: false),
    );
  }

  @override
  Future<void> cancel(String peerId) async {
    _transfers.remove(peerId)?.cancel();
    _emit(
      TransferFailed(failure: TransferFailure.cancelled, peerId: peerId),
    );
  }

  @override
  Future<void> stop() async {
    _discoveryTimer?.cancel();
    _discoveryTimer = null;
    _incomingTimer?.cancel();
    _incomingTimer = null;
    for (final timer in _transfers.values) {
      timer.cancel();
    }
    _transfers.clear();
  }

  void _simulate({
    required String peerId,
    required TransferDirection direction,
    required List<String> names,
    required List<int> sizes,
  }) {
    _transfers.remove(peerId)?.cancel();
    final total = sizes.fold<int>(0, (sum, size) => sum + size);
    final startedAt = DateTime.now();
    var transferred = 0;
    // Keep demos short: big selections still finish in about 10 seconds.
    final step = total ~/ 50 > bytesPerTick ? total ~/ 50 : bytesPerTick;

    _emit(
      TransferStarted(
        peerId: peerId,
        direction: direction,
        fileCount: names.length,
        totalBytes: total,
      ),
    );

    _transfers[peerId] = Timer.periodic(tick, (timer) {
      transferred += step;
      if (transferred > total) transferred = total;

      // Find which file the transferred bytes currently fall inside.
      var index = 0;
      var remaining = transferred;
      while (index < sizes.length - 1 && remaining >= sizes[index]) {
        remaining -= sizes[index];
        index++;
      }

      _emit(
        TransferProgress(
          peerId: peerId,
          direction: direction,
          transferredBytes: transferred,
          totalBytes: total,
          currentFileName: names.isEmpty ? '' : names[index],
          currentFileIndex: index,
          fileCount: names.length,
        ),
      );

      if (transferred >= total) {
        timer.cancel();
        _transfers.remove(peerId);
        if (direction == TransferDirection.receive) {
          for (var i = 0; i < names.length; i++) {
            _emit(
              FileReceived(
                peerId: peerId,
                fileName: names[i],
                localPath: '/demo/${names[i]}',
                sizeBytes: sizes[i],
                sha256: 'demo',
                verified: true,
              ),
            );
          }
        }
        _emit(
          TransferCompleted(
            peerId: peerId,
            direction: direction,
            fileCount: names.length,
            totalBytes: total,
            duration: DateTime.now().difference(startedAt),
          ),
        );
      }
    });
  }
}
