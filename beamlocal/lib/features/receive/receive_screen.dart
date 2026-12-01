import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/native/app_channel.dart';
import '../../core/native/native_bridge.dart';
import '../../core/storage/transfer_file.dart';
import '../../core/transfer/active_transfer.dart';
import '../../core/transfer/pairing_payload.dart';
import '../../core/transfer/transfer_models.dart';
import '../../core/transfer/transfer_service_provider.dart';
import '../../shared/l10n/app_text.dart';
import '../transfer/widgets/apk_install_helper.dart';
import '../transfer/widgets/cancel_transfer_dialog.dart';
import '../transfer/widgets/pairing_qr_view.dart';
import '../transfer/widgets/radio_prompt_dialog.dart';
import '../transfer/widgets/simulation_badge.dart';
import '../transfer/widgets/transfer_progress_view.dart';
import '../transfer/widgets/transfer_status_page.dart';
import '../transfer/widgets/transfer_text_formatters.dart';

enum _ReceiveStage { waiting, incoming, receiving, done, failed }

final class ReceiveScreen extends StatefulWidget {
  const ReceiveScreen({this.resume = false, super.key});

  /// True when reopened from the Home banner for a transfer that kept running.
  final bool resume;

  @override
  State<ReceiveScreen> createState() => _ReceiveScreenState();
}

final class _ReceiveScreenState extends State<ReceiveScreen> {
  final FastFlowNativeBridge _bridge = const FastFlowNativeBridge();
  final List<FileReceived> _received = <FileReceived>[];
  late final StreamSubscription<TransferEvent> _subscription;
  _ReceiveStage _stage = _ReceiveStage.waiting;
  TransferPeer? _peer;
  String? _authCode;
  TransferProgress? _progress;
  TransferCompleted? _completed;
  TransferFailure? _failure;
  PairingPayload? _pairing;
  bool _keepRunning = false;
  String? _installingPath;

  @override
  void initState() {
    super.initState();
    _subscription = transferService.events.listen(_onEvent);
    if (widget.resume && !activeTransfer.isIdle) {
      _restore();
    } else {
      unawaited(_startReceiving());
    }
  }

  /// Takes over a transfer that kept running while this screen was closed.
  void _restore() {
    final saved = activeTransfer;
    _peer = saved.peer;
    _progress = saved.progress;
    _completed = saved.completed;
    _failure = saved.failure;
    _received.addAll(saved.received);
    _stage = switch (saved.stage) {
      ActiveTransferStage.done => _ReceiveStage.done,
      ActiveTransferStage.failed => _ReceiveStage.failed,
      _ => _ReceiveStage.receiving,
    };
    saved.takeBack();
  }

  Future<void> _startReceiving() async {
    final payload = await transferService.startReceiving(
      deviceName: defaultDeviceName,
    );
    if (mounted) setState(() => _pairing = payload);
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    if (!_keepRunning) unawaited(transferService.stop());
    super.dispose();
  }

  void _onEvent(TransferEvent event) {
    if (!mounted) return;
    switch (event) {
      case ConnectionRequested(:final peer, :final authCode, :final incoming):
        if (incoming && _stage == _ReceiveStage.waiting) {
          setState(() {
            _peer = peer;
            _authCode = authCode;
            _stage = _ReceiveStage.incoming;
          });
        }
      case PeerConnected(:final peer):
        setState(() {
          _peer = peer;
          _stage = _ReceiveStage.receiving;
        });
      case PeerDisconnected():
        if (_stage == _ReceiveStage.receiving ||
            _stage == _ReceiveStage.incoming) {
          _fail(TransferFailure.connectionLost);
        }
      case TransferProgress progress:
        setState(() {
          _progress = progress;
          _stage = _ReceiveStage.receiving;
        });
      case FileReceived file:
        setState(() => _received.add(file));
      case TransferCompleted completed:
        setState(() {
          _completed = completed;
          _stage = _ReceiveStage.done;
        });
      case TransferFailed(:final failure, :final peerId):
        // A failure with no peer (Bluetooth off, permission denied...) must
        // also show while we are only waiting for a sender.
        if (_stage == _ReceiveStage.incoming ||
            _stage == _ReceiveStage.receiving ||
            (_stage == _ReceiveStage.waiting && peerId == null)) {
          _fail(failure);
        }
      case PeerFound() || PeerLost() || TransferStarted():
        break;
    }
  }

  void _fail(TransferFailure failure) {
    setState(() {
      _failure = failure;
      _stage = _ReceiveStage.failed;
    });
    final issue = radioIssueFor(failure);
    if (issue != null) unawaited(_offerRadioFix(issue));
  }

  /// Popup with a "Turn on" button; when it worked, try again straight away.
  Future<void> _offerRadioFix(RadioIssue issue) async {
    final enabled = await showRadioDialog(context, issue);
    if (enabled && mounted && _stage == _ReceiveStage.failed) _retry();
  }

  Future<void> _accept() async {
    final peer = _peer;
    if (peer == null) return;
    await transferService.acceptConnection(peer.id);
  }

  Future<void> _decline() async {
    final peer = _peer;
    // Go back to waiting first, so the engine's "rejected" event is ignored.
    setState(() {
      _peer = null;
      _authCode = null;
      _stage = _ReceiveStage.waiting;
    });
    if (peer != null) await transferService.rejectConnection(peer.id);
    unawaited(_startReceiving());
  }

  void _retry() {
    setState(() {
      _peer = null;
      _authCode = null;
      _progress = null;
      _failure = null;
      _received.clear();
      _pairing = null;
      _stage = _ReceiveStage.waiting;
    });
    unawaited(_startReceiving());
  }

  Future<void> _cancelAndClose() async {
    final peer = _peer;
    if (peer != null) await transferService.cancel(peer.id);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _askToCancel() async {
    final leave = await confirmCancelTransfer(context);
    if (leave) await _cancelAndClose();
  }

  void _finish() => Navigator.of(context).popUntil((route) => route.isFirst);

  Future<void> _installReceivedFile(FileReceived file) async {
    if (_installingPath != null) return;
    setState(() => _installingPath = file.localPath);
    try {
      await installReceivedApk(context, bridge: _bridge, path: file.localPath);
    } finally {
      if (mounted) setState(() => _installingPath = null);
    }
  }

  /// Back during a transfer: go to Home, the transfer keeps running.
  void _leaveInBackground() {
    _keepRunning = true;
    activeTransfer.detach(
      direction: TransferDirection.receive,
      peer: _peer,
      progress: _progress,
      received: _received,
      files: const <TransferFile>[],
    );
    _finish();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _stage != _ReceiveStage.receiving,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leaveInBackground();
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(appText(context, 'Receive', 'استقبال', 'Recevoir')),
        actions: const <Widget>[SimulationBadge()],
      ),
      body: Column(
        children: <Widget>[
          if (_stage == _ReceiveStage.waiting ||
              _stage == _ReceiveStage.incoming)
            const WifiOffPrompt(),
          Expanded(
            child: switch (_stage) {
              _ReceiveStage.waiting => _buildWaiting(context),
              _ReceiveStage.incoming => _buildIncoming(context),
              _ReceiveStage.receiving => _buildReceiving(context),
              _ReceiveStage.done => _buildDone(context),
              _ReceiveStage.failed => _buildFailed(context),
            },
          ),
        ],
      ),
    ),
  );

  Widget _buildWaiting(BuildContext context) {
    final pairing = _pairing;
    return TransferStatusPage(
      icon: Icons.qr_code_2_rounded,
      title: appText(
        context,
        'Ready to receive',
        'جاهز للاستقبال',
        'Prêt à recevoir',
      ),
      message: appText(
        context,
        'Ask the sender to scan this code. Or they can pick this phone from their list.',
        'اطلب من المرسل مسح هذا الرمز. أو يمكنه اختيار هذا الهاتف من قائمته.',
        'Demandez à l’expéditeur de scanner ce code. Ou il peut choisir ce téléphone dans sa liste.',
      ),
      child:
          pairing == null
              ? const Center(child: CircularProgressIndicator())
              : PairingQrView(payload: pairing),
    );
  }

  Widget _buildIncoming(BuildContext context) {
    final theme = Theme.of(context);
    return TransferStatusPage(
      icon: Icons.download_rounded,
      title: appText(
        context,
        '${_peer?.name ?? ''} wants to send you files',
        '${_peer?.name ?? ''} يريد إرسال ملفات إليك',
        '${_peer?.name ?? ''} souhaite vous envoyer des fichiers',
      ),
      message: appText(
        context,
        'Accept only if the same code appears on the other phone.',
        'اقبل فقط إذا ظهر نفس الرمز على الهاتف الآخر.',
        'Acceptez uniquement si le même code s’affiche sur l’autre téléphone.',
      ),
      actions: <Widget>[
        FilledButton(
          onPressed: () => unawaited(_accept()),
          child: Text(appText(context, 'Accept', 'قبول', 'Accepter')),
        ),
        OutlinedButton(
          onPressed: () => unawaited(_decline()),
          child: Text(appText(context, 'Decline', 'رفض', 'Refuser')),
        ),
      ],
      child: Text(
        _authCode ?? '',
        textAlign: TextAlign.center,
        style: theme.textTheme.displayMedium?.copyWith(
          letterSpacing: 8,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildReceiving(BuildContext context) => TransferStatusPage(
    icon: Icons.download_rounded,
    title: appText(
      context,
      'Receiving from ${_peer?.name ?? ''}',
      'جارٍ الاستقبال من ${_peer?.name ?? ''}',
      'Réception depuis ${_peer?.name ?? ''}',
    ),
    actions: <Widget>[
      OutlinedButton(
        onPressed: () => unawaited(_askToCancel()),
        child: Text(appText(context, 'Cancel', 'إلغاء', 'Annuler')),
      ),
    ],
    child: TransferProgressView(progress: _progress),
  );

  Widget _buildDone(BuildContext context) {
    final completed = _completed;
    return TransferStatusPage(
      icon: Icons.check_circle_rounded,
      title: appText(
        context,
        'Files received',
        'تم استقبال الملفات',
        'Fichiers reçus',
      ),
      message: completed == null ? null : transferSummaryLine(context, completed),
      actions: <Widget>[
        FilledButton(
          onPressed: _finish,
          child: Text(appText(context, 'Done', 'تم', 'Terminé')),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final file in _received)
            Builder(
              builder: (tileContext) {
                final isApk = isApkTransferTarget(
                  file.fileName,
                  file.localPath,
                );
                final installing = _installingPath == file.localPath;
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    isApk
                        ? Icons.android_rounded
                        : Icons.insert_drive_file_outlined,
                  ),
                  title: Text(
                    file.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(formatFileSize(file.sizeBytes)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (file.verified)
                        const Icon(Icons.verified_rounded, size: 20),
                      if (isApk) ...<Widget>[
                        const SizedBox(width: 4),
                        if (installing)
                          const SizedBox(
                            width: 24,
                            height: 24,
                            child: Padding(
                              padding: EdgeInsets.all(4),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        else
                          IconButton(
                            tooltip: appText(
                              tileContext,
                              'Install app',
                              'تثبيت التطبيق',
                              'Installer l’application',
                            ),
                            onPressed:
                                () => unawaited(_installReceivedFile(file)),
                            icon: const Icon(Icons.install_mobile_rounded),
                          ),
                      ],
                    ],
                  ),
                  onTap:
                      isApk ? () => unawaited(_installReceivedFile(file)) : null,
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildFailed(BuildContext context) => TransferStatusPage(
    icon: Icons.error_outline_rounded,
    title: appText(
      context,
      'Transfer failed',
      'فشل النقل',
      'Échec du transfert',
    ),
    message: transferFailureText(context, _failure ?? TransferFailure.unknown),
    actions: <Widget>[
      FilledButton(
        onPressed: _retry,
        child: Text(appText(context, 'Try again', 'حاول مرة أخرى', 'Réessayer')),
      ),
      OutlinedButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(appText(context, 'Close', 'إغلاق', 'Fermer')),
      ),
    ],
  );
}
