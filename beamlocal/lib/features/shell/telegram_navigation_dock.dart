import 'package:flutter/material.dart';

/// Bottom floating navigation dock with sliding selection indicator between
/// Home and Settings destinations.
final class TelegramNavigationDock extends StatelessWidget {
  const TelegramNavigationDock({
    required this.page,
    required this.selectedPage,
    required this.onPageSelected,
    required this.homeLabel,
    required this.settingsLabel,
    super.key,
  });

  final double page;
  final int selectedPage;
  final ValueChanged<int> onPageSelected;
  final String homeLabel;
  final String settingsLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Material(
        color: scheme.surfaceContainerLow,
        elevation: 3,
        shadowColor: scheme.shadow.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final pillWidth = constraints.maxWidth / 2 - 10;
            final logicalStart =
                constraints.maxWidth / 4 -
                pillWidth / 2 +
                page * constraints.maxWidth / 2;
            return SizedBox(
              height: 66,
              child: Stack(
                children: <Widget>[
                  PositionedDirectional(
                    start: logicalStart,
                    top: 6,
                    width: pillWidth,
                    height: 54,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(23),
                      ),
                    ),
                  ),
                  Row(
                    children: <Widget>[
                      _DockDestination(
                        label: homeLabel,
                        selected: selectedPage == 0,
                        activeIcon: Icons.home,
                        inactiveIcon: Icons.home_outlined,
                        onTap: () => onPageSelected(0),
                      ),
                      _DockDestination(
                        label: settingsLabel,
                        selected: selectedPage == 1,
                        activeIcon: Icons.settings,
                        inactiveIcon: Icons.settings_outlined,
                        onTap: () => onPageSelected(1),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

final class _DockDestination extends StatelessWidget {
  const _DockDestination({
    required this.label,
    required this.selected,
    required this.activeIcon,
    required this.inactiveIcon,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final IconData activeIcon;
  final IconData inactiveIcon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground =
        selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 66,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 120),
                  child: Icon(
                    selected ? activeIcon : inactiveIcon,
                    key: ValueKey<bool>(selected),
                    size: 22,
                    color: foreground,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: foreground,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
