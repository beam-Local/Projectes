import 'dart:async';

import 'package:flutter/widgets.dart';

import '../storage/transfer_file.dart';
import 'transfer_models.dart';
import 'transfer_service_provider.dart';

enum ActiveTransferStage { idle, running, done, failed }

/// A transfer whose screen was left with Back while files were still moving.
///
/// The engine keeps working without a screen. This object listens to its
/// events for that time, so the Home screen can show a banner and the screen
/// can be reopened with everything it knew.
final class ActiveTransfer extends ChangeNotifier {
  StreamSubscription<TransferEvent>? _subscription;
  final List<FileReceived> _received = <FileReceived>[];

  /// Latest progress. Separate from [notifyListeners] so the banner can
  /// refresh several times a second without rebuilding the whole Home screen.
  final ValueNotifier<TransferProgress?> progressNotifier =
      ValueNotifier<TransferProgress?>(null);

  ActiveTransferStage _stage = ActiveTransferStage.idle;
  TransferDirection _direction = TransferDirection.send;
  TransferPeer? _peer;
  TransferProgress? _progress;
  TransferCompleted? _completed;
  TransferFailure? _failure;
  List<TransferFile> _files = const <TransferFile>[];

  ActiveTransferStage get stage => _stage;
  TransferDirection get direction => _direction;
  TransferPeer? get peer => _peer;
  TransferProgress? get progress => _progress;
  TransferCompleted? get completed => _completed;
  TransferFailure? get failure => _failure;
  List<TransferFile> get files => _files;
  List<FileReceived> get received => List<FileReceived>.of(_received);

  bool get isIdle => _stage == ActiveTransferStage.idle;
  bool get isRunning => _stage == ActiveTransferStage.running;

  /// A screen is being left while its transfer is running: remember it.
  void detach({
    required TransferDirection direction,
    required TransferPeer? peer,
    required TransferProgress? progress,
    required List<FileReceived> received,
    required List<TransferFile> files,
  }) {
    _unsubscribe();
    _direction = direction;
    _peer = peer;
    _progress = progress;
    _completed = null;
    _failure = null;
    _files = List<TransferFile>.of(files);
    _received
      ..clear()
      ..addAll(received);
    _stage = ActiveTransferStage.running;
    progressNotifier.value = progress;
    _subscription = transferService.events.listen(_onEvent);
    notifyListeners();
  }

  /// A screen took the transfer back (it read the getters first). Safe to
  /// call while a screen is being built: listeners are told after the frame.
  void takeBack() {
    _unsubscribe();
    _reset();
    WidgetsBinding.instance.addPostFrameCallback((_) => notifyListeners());
  }

  /// Forget a finished transfer that nobody opened.
  void clear() {
    _unsubscribe();
    _reset();
    notifyListeners();
  }

  void _reset() {
    _stage = ActiveTransferStage.idle;
    _peer = null;
    _progress = null;
    _completed = null;
    _failure = null;
    _files = const <TransferFile>[];
    _received.clear();
  }

  void _unsubscribe() {
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) unawaited(subscription.cancel());
  }

  void _onEvent(TransferEvent event) {
    if (_stage != ActiveTransferStage.running) return;
    switch (event) {
      case TransferProgress value:
        _progress = value;
        progressNotifier.value = value;
      case FileReceived file:
        _received.add(file);
      case TransferCompleted value:
        _completed = value;
        _finish(ActiveTransferStage.done);
      case TransferFailed(failure: final reason):
        _failure = reason;
        _finish(ActiveTransferStage.failed);
      case PeerDisconnected():
        _failure = TransferFailure.connectionLost;
        _finish(ActiveTransferStage.failed);
      case PeerFound() ||
          PeerLost() ||
          ConnectionRequested() ||
          PeerConnected() ||
          TransferStarted():
        break;
    }
  }

  void _finish(ActiveTransferStage next) {
    _stage = next;
    _unsubscribe();
    // Nobody is looking at the transfer any more: release the radios.
    unawaited(transferService.stop());
    notifyListeners();
  }
}

/// The one transfer that may keep running without its screen.
final ActiveTransfer activeTransfer = ActiveTransfer();
