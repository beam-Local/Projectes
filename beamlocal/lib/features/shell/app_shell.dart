import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/settings/app_preferences.dart';
import '../home/home_screen.dart';
import '../settings/settings_screen.dart';
import 'telegram_navigation_dock.dart';

/// Root two-page shell coordinating Home and Settings views with the bottom dock.
final class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

final class _AppShellState extends State<AppShell> {
  final PageController _pageController = PageController();
  int _selectedPage = 0;

  Future<void> _selectPage(int index) async {
    if (index < 0 || index > 1 || !_pageController.hasClients) return;
    try {
      await _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } catch (_) {
      // A tab tap during shell disposal should not escape as an async error.
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = appPreferences.locale.languageCode == 'ar';
    final fr = appPreferences.locale.languageCode == 'fr';
    return Scaffold(
      body: PageView(
        controller: _pageController,
        physics: const BouncingScrollPhysics(parent: PageScrollPhysics()),
        onPageChanged: (index) => setState(() => _selectedPage = index),
        children: const <Widget>[HomeScreen(), SettingsScreen()],
      ),
      bottomNavigationBar: AnimatedBuilder(
        animation: _pageController,
        builder: (context, _) {
          final page =
              _pageController.hasClients
                  ? (_pageController.page ?? _selectedPage.toDouble())
                  : _selectedPage.toDouble();
          return TelegramNavigationDock(
            page: page.clamp(0.0, 1.0),
            selectedPage: _selectedPage,
            onPageSelected: (index) => unawaited(_selectPage(index)),
            homeLabel:
                ar
                    ? 'الرئيسية'
                    : fr
                    ? 'Accueil'
                    : 'Home',
            settingsLabel:
                ar
                    ? 'الإعدادات'
                    : fr
                    ? 'Paramètres'
                    : 'Settings',
          );
        },
      ),
    );
  }
}
