import 'dart:async';

import '../diagnostics/error_reporter.dart';
import '../transfer/transfer_models.dart';
import '../transfer/transfer_service_provider.dart';
import 'transfer_file.dart';
import 'transfer_history_store.dart';

/// Writes finished transfers to the history, whatever screen is open.
///
/// It listens to the engine for the whole life of the app, so a transfer that
/// ends while the user is on Home (or in Settings) is still recorded.
///
/// * Received files: one entry per file, as soon as it is verified.
/// * Sent files: one entry per file when the whole transfer completes. The
///   engine does not report the names of sent files, so the send screen tells
///   this recorder which files it is about to send ([expectSend]).
final class HistoryRecorder {
  final TransferHistoryStore _store = const TransferHistoryStore();
  StreamSubscription<TransferEvent>? _subscription;
  List<TransferFile> _sending = const <TransferFile>[];

  void start() {
    _subscription ??= transferService.events.listen(_onEvent);
  }

  /// Called by the send screen right before it starts sending [files].
  void expectSend(List<TransferFile> files) {
    _sending = List<TransferFile>.of(files);
  }

  void _onEvent(TransferEvent event) {
    switch (event) {
      case FileReceived file:
        unawaited(
          _add(
            TransferHistoryEntry(
              name: file.fileName,
              path: file.localPath,
              sizeBytes: file.sizeBytes,
              completedAt: DateTime.now(),
              sha256: file.verified ? file.sha256 : null,
            ),
          ),
        );
      case TransferCompleted(direction: TransferDirection.send):
        final files = _sending;
        _sending = const <TransferFile>[];
        final now = DateTime.now();
        for (final file in files) {
          unawaited(
            _add(
              TransferHistoryEntry(
                name: file.name,
                path: file.sourcePath ?? file.contentUri?.toString() ?? '',
                sizeBytes: file.sizeBytes,
                completedAt: now,
                isReceived: false,
              ),
            ),
          );
        }
      case TransferFailed():
        _sending = const <TransferFile>[];
      default:
        break;
    }
  }

  Future<void> _add(TransferHistoryEntry entry) async {
    try {
      await _store.add(entry);
    } on Object catch (error, stack) {
      reportError(error, stack, source: 'history');
    }
  }
}

final HistoryRecorder historyRecorder = HistoryRecorder();
