import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';

import '../../core/native/app_channel.dart' show moveAppToBackground;
import '../../core/native/native_bridge.dart';
import '../../core/storage/transfer_history_store.dart';
import '../../core/transfer/active_transfer.dart';
import '../../core/transfer/transfer_models.dart' show TransferDirection;
import '../../shared/l10n/app_text.dart';
import '../picker/file_picker_screen.dart';
import '../receive/receive_screen.dart';
import '../send/send_screen.dart';
import '../transfer/widgets/apk_install_helper.dart';
import 'widgets/active_transfer_banner.dart';
import 'widgets/hero_action_card.dart';
import 'widgets/recent_transfer_card.dart';

final class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

final class _HomeScreenState extends State<HomeScreen> {
  final TransferHistoryStore _historyStore = const TransferHistoryStore();
  final FastFlowNativeBridge _bridge = const FastFlowNativeBridge();
  List<TransferHistoryEntry> _history = const <TransferHistoryEntry>[];
  late final StreamSubscription<List<TransferHistoryEntry>>
  _historySubscription;
  bool _openingTransfer = false;
  bool _installingApk = false;
  int _historyLoadVersion = 0;

  @override
  void initState() {
    super.initState();
    _historySubscription = _historyStore.updates.listen((entries) {
      _historyLoadVersion++;
      if (mounted) setState(() => _history = entries);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadHistory());
    });
  }

  Future<void> _loadHistory() async {
    final version = ++_historyLoadVersion;
    try {
      final entries = await _historyStore.load();
      if (mounted && version == _historyLoadVersion) {
        setState(() => _history = entries);
      }
    } catch (_) {
      // Keep the last successfully loaded history if local storage is unavailable.
    }
  }

  Future<void> _openActiveTransfer() => _openTransfer(
    activeTransfer.direction == TransferDirection.send
        ? SendScreen(files: activeTransfer.files, resume: true)
        : const ReceiveScreen(resume: true),
    resuming: true,
  );

  Future<void> _openTransfer(Widget screen, {bool resuming = false}) async {
    if (_openingTransfer) return;
    if (!resuming) {
      if (activeTransfer.isRunning) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              appText(
                context,
                'A transfer is still running. Open it from the banner.',
                'هناك عملية نقل جارية. افتحها من الشريط.',
                'Un transfert est en cours. Ouvrez-le depuis la bannière.',
              ),
            ),
          ),
        );
        return;
      }
      // A finished transfer that nobody opened: forget it.
      if (!activeTransfer.isIdle) activeTransfer.clear();
    }
    setState(() => _openingTransfer = true);
    try {
      await Navigator.of(
        context,
      ).push<void>(CupertinoPageRoute<void>(builder: (_) => screen));
    } finally {
      if (mounted) setState(() => _openingTransfer = false);
    }
  }

  @override
  void dispose() {
    unawaited(_historySubscription.cancel());
    super.dispose();
  }

  Future<void> _openReceivedFile(TransferHistoryEntry entry) async {
    if (entry.isReceived && isApkTransferTarget(entry.name, entry.path)) {
      if (_installingApk) return;
      setState(() => _installingApk = true);
      try {
        await installReceivedApk(context, bridge: _bridge, path: entry.path);
      } finally {
        if (mounted) setState(() => _installingApk = false);
      }
      return;
    }
    try {
      final chooserTitle = appText(
        context,
        'Open received file',
        'فتح الملف المستلم',
        'Ouvrir le fichier reçu',
      );
      await _bridge.openLocalFile(entry.path, chooserTitle: chooserTitle);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              appText(
                context,
                'Could not open this file. Check that it is still available.',
                'تعذر فتح هذا الملف. تحقق من توفره.',
                'Impossible d’ouvrir ce fichier. Vérifiez qu’il est toujours disponible.',
              ),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: activeTransfer,
    builder:
        (context, _) => PopScope(
          // While a transfer runs, Back must not close the app.
          canPop: !activeTransfer.isRunning,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) unawaited(moveAppToBackground());
          },
          child: _buildScaffold(context),
        ),
  );

  Widget _buildScaffold(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        'BeamLocal',
        style: Theme.of(
          context,
        ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      centerTitle: false,
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        children: <Widget>[
          Text(
            appText(
              context,
              'Share directly',
              'نقل ملفاتك مباشرة',
              'Partage direct',
            ),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 6),
          Text(
            appText(
              context,
              'Browse and prepare your files',
              'تصفح ملفاتك وجهزها',
              'Parcourez et préparez vos fichiers',
            ),
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 22),
          ActiveTransferBanner(onTap: _openActiveTransfer),
          HeroActionCard(
            title: appText(context, 'Send', 'إرسال', 'Envoyer'),
            subtitle: appText(
              context,
              'Choose photos, files, or apps',
              'اختر صورك وملفاتك وتطبيقاتك',
              'Choisissez des photos, fichiers ou applications',
            ),
            icon: Icons.send_rounded,
            gradient: const <Color>[Color(0xFF096B62), Color(0xFF12A18E)],
            onTap: () => _openTransfer(const FilePickerScreen()),
          ),
          const SizedBox(height: 14),
          HeroActionCard(
            title: appText(context, 'Receive', 'استلام', 'Recevoir'),
            subtitle: appText(
              context,
              'Create a secure connection to receive files',
              'أنشئ اتصالاً آمناً لاستقبال الملفات',
              'Créez une connexion sécurisée pour recevoir des fichiers',
            ),
            icon: Icons.download_rounded,
            gradient: const <Color>[Color(0xFF344A86), Color(0xFF5E79C2)],
            onTap: () => _openTransfer(const ReceiveScreen()),
          ),
          const SizedBox(height: 28),
          Text(
            appText(
              context,
              'Recent transfers',
              'عمليات النقل الأخيرة',
              'Transferts récents',
            ),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          if (_history.isEmpty) ...<Widget>[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: <Widget>[
                    Icon(
                      Icons.history_rounded,
                      size: 34,
                      color: Theme.of(context).colorScheme.secondary,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      appText(
                        context,
                        'Completed transfers will appear here.',
                        'ستظهر عمليات النقل المكتملة هنا.',
                        'Les transferts terminés apparaîtront ici.',
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ] else
            Column(
              children: _history
                  .take(8)
                  .map(
                    (entry) => RecentTransferCard(
                      entry: entry,
                      onOpen: () => unawaited(_openReceivedFile(entry)),
                    ),
                  )
                  .toList(growable: false),
            ),
        ],
      ),
    ),
  );
}
