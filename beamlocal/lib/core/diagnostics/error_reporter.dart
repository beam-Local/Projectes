import 'package:flutter/foundation.dart';

/// The single place where unexpected errors are recorded.
///
/// For now it only writes to the device log (visible with `adb logcat`).
/// To add Crashlytics or Sentry later, forward the error from here and no
/// other file needs to change.
void reportError(Object error, StackTrace? stack, {required String source}) {
  debugPrint('[FastFlow][$source] $error');
  if (stack != null) debugPrint('$stack');
}
