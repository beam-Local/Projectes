import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:permission_handler/permission_handler.dart';

import '../../diagnostics/error_reporter.dart';
import '../transfer_models.dart';

/// Android runtime permissions and Google Nearby radio error mapping.
abstract final class NearbyPermissions {
  static Future<TransferFailure?> prepare({
    required bool advertise,
    required bool discover,
  }) async {
    if (!Platform.isAndroid) return TransferFailure.unknown;
    try {
      final sdk = (await DeviceInfoPlugin().androidInfo).version.sdkInt;
      final needed = <Permission>[];
      // Matches the manifest: location is declared up to Android 12 (API 31).
      if (sdk <= 31) needed.add(Permission.location);
      if (sdk >= 31) {
        needed.add(Permission.bluetoothConnect);
        if (advertise) needed.add(Permission.bluetoothAdvertise);
        if (discover) needed.add(Permission.bluetoothScan);
      }
      if (sdk >= 33) needed.add(Permission.nearbyWifiDevices);
      final results = await needed.request();
      if (results.values.any((status) => !status.isGranted)) {
        return TransferFailure.permissionDenied;
      }
      if (sdk >= 33) {
        // Optional: without it the transfer still runs, only the
        // notification stays hidden.
        await Permission.notification.request();
      }
      if (sdk <= 31 && !await Permission.location.serviceStatus.isEnabled) {
        return TransferFailure.locationOff;
      }
    } on Exception catch (error, stack) {
      reportError(error, stack, source: 'nearby.permissions');
      return TransferFailure.unknown;
    }
    return null;
  }

  static bool isAlreadyActive(PlatformException error) =>
      (error.message ?? '').toUpperCase().contains('ALREADY');

  static TransferFailure mapError(PlatformException error) {
    final text = '${error.code} ${error.message ?? ''}'.toUpperCase();
    if (text.contains('MISSING_PERMISSION')) {
      return TransferFailure.permissionDenied;
    }
    if (text.contains('BLUETOOTH')) return TransferFailure.bluetoothOff;
    if (text.contains('WIFI') || text.contains('WI-FI')) {
      return TransferFailure.wifiOff;
    }
    if (text.contains('LOCATION')) return TransferFailure.locationOff;
    return TransferFailure.unknown;
  }
}
