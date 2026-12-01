import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

/// Adds a full-screen, direction-aware swipe gesture for popping a route.
final class SwipeBackWrapper extends StatefulWidget {
  const SwipeBackWrapper({required this.child, super.key});

  final Widget child;

  @override
  State<SwipeBackWrapper> createState() => _SwipeBackWrapperState();
}

final class _SwipeBackWrapperState extends State<SwipeBackWrapper> {
  static const double _minimumDistance = 25;
  static const double _minimumFlingDistance = 8;
  static const double _minimumFlingVelocity = 150;

  int? _activePointer;
  Offset? _startPosition;
  Duration? _startTime;
  ModalRoute<dynamic>? _routeAtStart;
  bool _isRtl = false;

  void _handlePointerDown(PointerDownEvent event) {
    if (_activePointer != null || event.kind != PointerDeviceKind.touch) return;

    final navigator = Navigator.of(context, rootNavigator: true);
    final route = ModalRoute.of(context);
    if (!navigator.canPop() || route == null || !route.isCurrent) return;

    _activePointer = event.pointer;
    _startPosition = event.position;
    _startTime = event.timeStamp;
    _routeAtStart = route;
    _isRtl = Directionality.of(context) == TextDirection.rtl;
  }

  void _handlePointerUp(PointerUpEvent event) {
    if (event.pointer != _activePointer) return;

    final start = _startPosition;
    final startedAt = _startTime;
    final route = _routeAtStart;
    final dx = start == null ? 0.0 : event.position.dx - start.dx;
    final dy = start == null ? 0.0 : event.position.dy - start.dy;
    final logicalDistance = _isRtl ? -dx : dx;
    final elapsedMicros =
        startedAt == null ? 0 : (event.timeStamp - startedAt).inMicroseconds;
    final velocity =
        elapsedMicros <= 0 ? 0.0 : logicalDistance * 1000000 / elapsedMicros;
    _resetPointer();

    final horizontalDominates = dy.abs() <= math.max(40, dx.abs() * 0.7);
    final completedSwipe =
        logicalDistance >= _minimumDistance ||
        (logicalDistance >= _minimumFlingDistance &&
            velocity >= _minimumFlingVelocity);
    if (mounted &&
        route?.isCurrent == true &&
        horizontalDominates &&
        completedSwipe) {
      unawaited(_popSafely());
    }
  }

  Future<void> _popSafely() async {
    if (!mounted) return;
    try {
      await Navigator.of(context).maybePop();
    } catch (_) {
      // Route disposal during a pointer sequence should not escape as an error.
    }
  }

  void _resetPointer([PointerEvent? event]) {
    if (event != null && event.pointer != _activePointer) return;
    _activePointer = null;
    _startPosition = null;
    _startTime = null;
    _routeAtStart = null;
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: _handlePointerDown,
    onPointerUp: _handlePointerUp,
    onPointerCancel: _resetPointer,
    child: widget.child,
  );
}
