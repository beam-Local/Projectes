import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/diagnostics/error_reporter.dart';
import 'core/settings/app_preferences.dart';
import 'core/storage/history_recorder.dart';
import 'core/storage/media_scanner_service.dart';
import 'core/theme/app_theme.dart';
import 'features/shell/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    reportError(details.exception, details.stack, source: 'flutter');
  };
  ui.PlatformDispatcher.instance.onError = (error, stack) {
    reportError(error, stack, source: 'async');
    return true; // handled: the app keeps running instead of crashing
  };
  await appPreferences.load();
  historyRecorder.start();
  runApp(const FastFlowApp());
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(const MediaScannerService().prewarmMediaCache());
  });
}

final class FastFlowApp extends StatelessWidget {
  const FastFlowApp({super.key});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: appPreferences,
    builder:
        (context, _) => MaterialApp(
          title: 'BeamLocal',
          debugShowCheckedModeBanner: false,
          locale: appPreferences.locale,
          themeMode: appPreferences.themeMode,
          supportedLocales: const <Locale>[
            Locale('en'),
            Locale('ar'),
            Locale('fr'),
          ],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          home: const AppShell(),
        ),
  );
}
