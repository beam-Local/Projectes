/// A nearby device that can send or receive files.
final class TransferPeer {
  const TransferPeer({required this.id, required this.name});

  /// Opaque identifier issued by the engine (valid for one session only).
  final String id;

  /// Human-readable device name shown in the UI.
  final String name;

  @override
  bool operator ==(Object other) => other is TransferPeer && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

enum TransferDirection { send, receive }

/// Why a connection or transfer failed. The UI maps each value to a message
/// in the user's language, so the engine never produces user-facing text.
enum TransferFailure {
  permissionDenied,
  bluetoothOff,
  wifiOff,
  locationOff,
  connectionRejected,
  connectionLost,
  storageFull,
  verificationFailed,
  cancelled,
  unknown,
}

/// Everything the engine reports to the UI. Handle it with an exhaustive
/// `switch`, so adding a new event forces every screen to consider it.
sealed class TransferEvent {
  const TransferEvent();
}

final class PeerFound extends TransferEvent {
  const PeerFound(this.peer);

  final TransferPeer peer;
}

final class PeerLost extends TransferEvent {
  const PeerLost(this.peerId);

  final String peerId;
}

/// Both devices show [authCode], so the two users can confirm they are
/// connecting to each other. When [incoming] is true the other device started
/// the connection and this device must call `acceptConnection` or
/// `rejectConnection`.
final class ConnectionRequested extends TransferEvent {
  const ConnectionRequested({
    required this.peer,
    required this.authCode,
    required this.incoming,
  });

  final TransferPeer peer;
  final String authCode;
  final bool incoming;
}

final class PeerConnected extends TransferEvent {
  const PeerConnected(this.peer);

  final TransferPeer peer;
}

final class PeerDisconnected extends TransferEvent {
  const PeerDisconnected(this.peerId);

  final String peerId;
}

final class TransferStarted extends TransferEvent {
  const TransferStarted({
    required this.peerId,
    required this.direction,
    required this.fileCount,
    required this.totalBytes,
  });

  final String peerId;
  final TransferDirection direction;
  final int fileCount;
  final int totalBytes;
}

final class TransferProgress extends TransferEvent {
  const TransferProgress({
    required this.peerId,
    required this.direction,
    required this.transferredBytes,
    required this.totalBytes,
    required this.currentFileName,
    required this.currentFileIndex,
    required this.fileCount,
  });

  final String peerId;
  final TransferDirection direction;
  final int transferredBytes;
  final int totalBytes;
  final String currentFileName;

  /// Zero-based index of the file being transferred.
  final int currentFileIndex;
  final int fileCount;

  /// Overall progress from 0.0 to 1.0.
  double get fraction {
    if (totalBytes <= 0) return 0.0;
    final value = transferredBytes / totalBytes;
    return value > 1 ? 1.0 : value;
  }
}

/// A file was fully received and saved in the app's private folder. The
/// caller still has to publish it to the gallery (`indexReceivedMediaFile`).
final class FileReceived extends TransferEvent {
  const FileReceived({
    required this.peerId,
    required this.fileName,
    required this.localPath,
    required this.sizeBytes,
    required this.sha256,
    required this.verified,
  });

  final String peerId;
  final String fileName;
  final String localPath;
  final int sizeBytes;

  /// Lowercase hex SHA-256 of the saved file.
  final String sha256;

  /// True only when [sha256] was compared with the hash the sender computed.
  /// Show the "Verified" badge only when this is true.
  final bool verified;
}

final class TransferCompleted extends TransferEvent {
  const TransferCompleted({
    required this.peerId,
    required this.direction,
    required this.fileCount,
    required this.totalBytes,
    required this.duration,
  });

  final String peerId;
  final TransferDirection direction;
  final int fileCount;
  final int totalBytes;
  final Duration duration;
}

final class TransferFailed extends TransferEvent {
  const TransferFailed({required this.failure, this.peerId});

  final TransferFailure failure;

  /// Null when the failure is not tied to one device (for example when
  /// Bluetooth is off).
  final String? peerId;
}
