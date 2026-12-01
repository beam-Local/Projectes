import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/native/app_channel.dart';
import '../../core/storage/history_recorder.dart';
import '../../core/storage/transfer_file.dart';
import '../../core/transfer/active_transfer.dart';
import '../../core/transfer/pairing_payload.dart';
import '../../core/transfer/transfer_models.dart';
import '../../core/transfer/transfer_service_provider.dart';
import '../../shared/l10n/app_text.dart';
import '../transfer/widgets/cancel_transfer_dialog.dart';
import '../transfer/widgets/radio_prompt_dialog.dart';
import '../transfer/widgets/simulation_badge.dart';
import '../transfer/widgets/transfer_progress_view.dart';
import '../transfer/widgets/transfer_status_page.dart';
import '../transfer/widgets/transfer_text_formatters.dart';
import 'scan_pairing_screen.dart';

enum _SendStage { searching, connecting, sending, done, failed }

final class SendScreen extends StatefulWidget {
  const SendScreen({required this.files, this.resume = false, super.key});

  final List<TransferFile> files;

  /// True when reopened from the Home banner for a transfer that kept running.
  final bool resume;

  @override
  State<SendScreen> createState() => _SendScreenState();
}

final class _SendScreenState extends State<SendScreen> {
  final List<TransferPeer> _peers = <TransferPeer>[];
  late final StreamSubscription<TransferEvent> _subscription;
  _SendStage _stage = _SendStage.searching;
  TransferPeer? _peer;
  String? _authCode;
  TransferProgress? _progress;
  TransferCompleted? _completed;
  TransferFailure? _failure;
  bool _keepRunning = false;

  @override
  void initState() {
    super.initState();
    _subscription = transferService.events.listen(_onEvent);
    if (widget.resume && !activeTransfer.isIdle) {
      _restore();
    } else {
      unawaited(transferService.startDiscovery(deviceName: defaultDeviceName));
    }
  }

  /// Takes over a transfer that kept running while this screen was closed.
  void _restore() {
    final saved = activeTransfer;
    _peer = saved.peer;
    _progress = saved.progress;
    _completed = saved.completed;
    _failure = saved.failure;
    _stage = switch (saved.stage) {
      ActiveTransferStage.done => _SendStage.done,
      ActiveTransferStage.failed => _SendStage.failed,
      _ => _SendStage.sending,
    };
    saved.takeBack();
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
      case PeerFound(:final peer):
        if (!_peers.contains(peer)) setState(() => _peers.add(peer));
      case PeerLost(:final peerId):
        setState(() => _peers.removeWhere((peer) => peer.id == peerId));
      case ConnectionRequested(:final peer, :final authCode):
        setState(() {
          _peer = peer;
          _authCode = authCode;
          _stage = _SendStage.connecting;
        });
      case PeerConnected(:final peer):
        if (_stage == _SendStage.connecting) {
          setState(() => _stage = _SendStage.sending);
          historyRecorder.expectSend(widget.files);
          unawaited(transferService.sendFiles(peer.id, widget.files));
        }
      case PeerDisconnected():
        if (_stage == _SendStage.connecting || _stage == _SendStage.sending) {
          _fail(TransferFailure.connectionLost);
        }
      case TransferProgress progress:
        setState(() => _progress = progress);
      case TransferCompleted completed:
        setState(() {
          _completed = completed;
          _stage = _SendStage.done;
        });
      case TransferFailed(:final failure):
        if (_stage != _SendStage.done) _fail(failure);
      case TransferStarted() || FileReceived():
        break;
    }
  }

  void _fail(TransferFailure failure) {
    setState(() {
      _failure = failure;
      _stage = _SendStage.failed;
    });
    final issue = radioIssueFor(failure);
    if (issue != null) unawaited(_offerRadioFix(issue));
  }

  /// Popup with a "Turn on" button; when it worked, try again straight away.
  Future<void> _offerRadioFix(RadioIssue issue) async {
    final enabled = await showRadioDialog(context, issue);
    if (enabled && mounted && _stage == _SendStage.failed) _retry();
  }

  /// Opens the camera; a valid code connects to that phone straight away.
  Future<void> _scanQr() async {
    final payload = await Navigator.of(context).push<PairingPayload>(
      MaterialPageRoute<PairingPayload>(
        builder: (_) => const ScanPairingScreen(),
      ),
    );
    if (payload == null || !mounted) return;
    setState(() {
      _peer = TransferPeer(id: payload.sessionId, name: payload.deviceName);
      _authCode = null;
      _stage = _SendStage.connecting;
    });
    await transferService.stopDiscovery();
    await transferService.connectWithQr(payload);
  }

  Future<void> _connect(TransferPeer peer) async {
    setState(() {
      _peer = peer;
      _authCode = null;
      _stage = _SendStage.connecting;
    });
    await transferService.stopDiscovery();
    await transferService.connect(peer);
  }

  void _retry() {
    setState(() {
      _peers.clear();
      _peer = null;
      _authCode = null;
      _progress = null;
      _failure = null;
      _stage = _SendStage.searching;
    });
    unawaited(transferService.startDiscovery(deviceName: defaultDeviceName));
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

  /// Back during a transfer: go to Home, the transfer keeps running.
  void _leaveInBackground() {
    _keepRunning = true;
    activeTransfer.detach(
      direction: TransferDirection.send,
      peer: _peer,
      progress: _progress,
      received: const <FileReceived>[],
      files: widget.files,
    );
    _finish();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _stage != _SendStage.sending,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leaveInBackground();
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(appText(context, 'Send', 'إرسال', 'Envoyer')),
        actions: const <Widget>[SimulationBadge()],
      ),
      body: Column(
        children: <Widget>[
          if (_stage == _SendStage.searching ||
              _stage == _SendStage.connecting)
            const WifiOffPrompt(),
          Expanded(
            child: switch (_stage) {
              _SendStage.searching => _buildSearching(context),
              _SendStage.connecting => _buildConnecting(context),
              _SendStage.sending => _buildSending(context),
              _SendStage.done => _buildDone(context),
              _SendStage.failed => _buildFailed(context),
            },
          ),
        ],
      ),
    ),
  );

  Widget _buildSearching(BuildContext context) {
    final total = widget.files.fold<int>(
      0,
      (sum, file) => sum + (file.sizeBytes < 0 ? 0 : file.sizeBytes),
    );
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Card(
          child: ListTile(
            leading: const Icon(Icons.folder_copy_outlined),
            title: Text(
              appText(
                context,
                '${widget.files.length} files selected',
                'تم اختيار ${widget.files.length} ملف',
                '${widget.files.length} fichiers sélectionnés',
              ),
            ),
            subtitle: Text(formatFileSize(total)),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => unawaited(_scanQr()),
          icon: const Icon(Icons.qr_code_scanner_rounded),
          label: Text(
            appText(
              context,
              'Scan QR code',
              'مسح رمز QR',
              'Scanner le code QR',
            ),
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: <Widget>[
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                appText(
                  context,
                  'Looking for nearby devices…',
                  'جارٍ البحث عن أجهزة قريبة…',
                  'Recherche d’appareils à proximité…',
                ),
                style: theme.textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_peers.isEmpty)
          Text(
            appText(
              context,
              'Ask the other person to open Receive on their phone.',
              'اطلب من الشخص الآخر فتح "استقبال" على هاتفه.',
              'Demandez à l’autre personne d’ouvrir « Recevoir » sur son téléphone.',
            ),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          for (final peer in _peers)
            Card(
              child: ListTile(
                leading: const Icon(Icons.smartphone_rounded),
                title: Text(peer.name),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => unawaited(_connect(peer)),
              ),
            ),
      ],
    );
  }

  Widget _buildConnecting(BuildContext context) {
    final theme = Theme.of(context);
    final code = _authCode;
    final name = _peer?.name ?? '';
    return TransferStatusPage(
      icon: Icons.sync_rounded,
      title: appText(
        context,
        'Connecting to $name…',
        'جارٍ الاتصال بـ $name…',
        'Connexion à $name…',
      ),
      message:
          code == null
              ? null
              : appText(
                context,
                'Check that the same code appears on the other phone.',
                'تأكد أن نفس الرمز يظهر على الهاتف الآخر.',
                'Vérifiez que le même code s’affiche sur l’autre téléphone.',
              ),
      actions: <Widget>[
        OutlinedButton(
          onPressed: () => unawaited(_cancelAndClose()),
          child: Text(appText(context, 'Cancel', 'إلغاء', 'Annuler')),
        ),
      ],
      child:
          code == null
              ? const Center(child: CircularProgressIndicator())
              : Text(
                code,
                textAlign: TextAlign.center,
                style: theme.textTheme.displayMedium?.copyWith(
                  letterSpacing: 8,
                  fontWeight: FontWeight.w700,
                ),
              ),
    );
  }

  Widget _buildSending(BuildContext context) => TransferStatusPage(
    icon: Icons.upload_rounded,
    title: appText(
      context,
      'Sending to ${_peer?.name ?? ''}',
      'جارٍ الإرسال إلى ${_peer?.name ?? ''}',
      'Envoi vers ${_peer?.name ?? ''}',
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
        'Files sent successfully',
        'تم إرسال الملفات بنجاح',
        'Fichiers envoyés avec succès',
      ),
      message: completed == null ? null : transferSummaryLine(context, completed),
      actions: <Widget>[
        FilledButton(
          onPressed: _finish,
          child: Text(appText(context, 'Done', 'تم', 'Terminé')),
        ),
      ],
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
