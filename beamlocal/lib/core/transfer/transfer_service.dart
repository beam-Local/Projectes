import '../storage/transfer_file.dart';
import 'pairing_payload.dart';
import 'transfer_models.dart';

/// The only thing the UI knows about the transfer engine.
///
/// Typical flow:
///
/// * Receiver: [startReceiving] (returns the QR payload to show) ->
///   `PeerConnected` -> `TransferStarted` -> `TransferProgress`... ->
///   `FileReceived`... -> `TransferCompleted`. If the sender did not scan the
///   QR code, a `ConnectionRequested(incoming: true)` arrives first and the
///   user confirms the code with [acceptConnection].
/// * Sender, QR code: [connectWithQr] -> `PeerConnected` -> [sendFiles] ->
///   `TransferStarted` -> `TransferProgress`... -> `TransferCompleted`.
/// * Sender, manual: [startDiscovery] -> `PeerFound` -> [connect] ->
///   `ConnectionRequested(incoming: false)` -> `PeerConnected` -> [sendFiles].
///
/// Problems are reported as `TransferFailed` events, not as thrown
/// exceptions, so the UI has a single place to handle them.
abstract interface class TransferService {
  /// Broadcast stream of everything that happens. Safe to listen to from
  /// several screens.
  Stream<TransferEvent> get events;

  /// Receiver side: become visible to nearby senders as [deviceName].
  ///
  /// Returns the pairing payload to show as a QR code. A sender that scans it
  /// is accepted without any manual confirmation.
  Future<PairingPayload> startReceiving({required String deviceName});

  /// Sender side: look for nearby receivers.
  Future<void> startDiscovery({required String deviceName});

  Future<void> stopDiscovery();

  /// Sender side: ask [peer] to connect.
  Future<void> connect(TransferPeer peer);

  /// Sender side: connect straight to the receiver that showed [payload].
  ///
  /// The engine must prove it knows the secret token (see
  /// `PairingPayload.proofFor`), so no code comparison is needed.
  Future<void> connectWithQr(PairingPayload payload);

  /// Receiver side: accept an incoming connection after the user compared
  /// the code.
  Future<void> acceptConnection(String peerId);

  Future<void> rejectConnection(String peerId);

  /// Sender side: send [files] to a connected peer.
  Future<void> sendFiles(String peerId, List<TransferFile> files);

  /// Cancel the transfer or connection with [peerId].
  Future<void> cancel(String peerId);

  /// Stop discovery, advertising and any transfer, and release the radios.
  Future<void> stop();
}
