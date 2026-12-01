import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;

import '../../diagnostics/error_reporter.dart';
import '../../native/nearby_native.dart';
import '../../settings/app_preferences.dart';
import '../transfer_models.dart';

/// Manages the Android foreground transfer service, 1-second progress
/// notification throttling, and localized transfer notification text.
final class TransferNotificationController {
  TransferNotificationController(this._native);

  final NearbyNative _native;
  bool _active = false;
  DateTime _lastNotification = DateTime.fromMillisecondsSinceEpoch(0);

  bool get isActive => _active;

  static String _t(String en, String ar, String fr) =>
      switch (appPreferences.locale.languageCode) {
        'ar' => ar,
        'fr' => fr,
        _ => en,
      };

  static String _transferTitle({required bool sending}) =>
      sending
          ? _t('Sending files', 'جارٍ إرسال الملفات', 'Envoi des fichiers')
          : _t(
            'Receiving files',
            'جارٍ استقبال الملفات',
            'Réception des fichiers',
          );

  static bool _liveProgress({required bool sending}) =>
      sending
          ? appPreferences.sendNotifications
          : appPreferences.receiveNotifications;

  Future<void> showReadyToReceive() => _show(
    sending: false,
    title: 'BeamLocal',
    text: _t(
      'Ready to receive files',
      'جاهز لاستقبال الملفات',
      'Prêt à recevoir des fichiers',
    ),
  );

  Future<void> showTransferPreparing({required bool sending}) => _show(
    sending: sending,
    title: _transferTitle(sending: sending),
    text: _t('Preparing…', 'جارٍ التحضير…', 'Préparation…'),
    progress: _liveProgress(sending: sending) ? 0 : -1,
  );

  Future<void> showBackgroundSavingIfInactive({
    required String fileName,
    required bool hasActiveReceive,
  }) async {
    final visible =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (!visible && !hasActiveReceive && !_active) {
      await _show(
        sending: false,
        title: _t(
          'Saving files',
          'جارٍ حفظ الملفات',
          'Enregistrement des fichiers',
        ),
        text: fileName,
      );
    }
  }

  void updateProgress(TransferProgress progress) {
    if (!_active) return;
    final sending = progress.direction == TransferDirection.send;
    if (!_liveProgress(sending: sending)) return;
    final now = DateTime.now();
    if (progress.fraction < 1 &&
        now.difference(_lastNotification) < const Duration(seconds: 1)) {
      return;
    }
    _lastNotification = now;
    unawaited(
      _show(
        sending: sending,
        title: _transferTitle(sending: sending),
        text:
            '${progress.currentFileIndex + 1}/${progress.fileCount} · '
            '${progress.currentFileName}',
        progress: (progress.fraction * 100).floor(),
      ),
    );
  }

  void stop() {
    if (!_active) return;
    _active = false;
    unawaited(_safe(() => _native.stopForeground()));
  }

  /// Starts the foreground service (so Android keeps the transfer alive in
  /// the background) or updates its notification.
  Future<void> _show({
    required bool sending,
    required String title,
    required String text,
    int progress = -1,
  }) async {
    _active = true;
    await _safe(
      () => _native.startForeground(
        title: title,
        text: text,
        progress: progress,
        sending: sending,
        channelName: _t('Transfers', 'عمليات النقل', 'Transferts'),
      ),
    );
  }

  Future<void> _safe(Future<void> Function() action) async {
    try {
      await action();
    } on Exception catch (error, stack) {
      reportError(error, stack, source: 'nearby.notifications');
    }
  }
}
