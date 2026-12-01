import 'package:flutter/services.dart';

import '../transfer/transfer_models.dart';

const MethodChannel _appChannel = MethodChannel('com.fastflow.transfer/app');

/// Sends the app to the background, like pressing Home. The transfer keeps
/// running thanks to the foreground service.
Future<void> moveAppToBackground() async {
  try {
    await _appChannel.invokeMethod<bool>('moveToBackground');
  } on PlatformException {
    // Nothing to do: the user can still press Home.
  } on MissingPluginException {
    // Same (tests, or an engine without the native side).
  }
}

/// False only when Android says Wi-Fi is off. Unknown counts as on.
Future<bool> isWifiOn() async {
  try {
    return await _appChannel.invokeMethod<bool>('isWifiEnabled') ?? true;
  } on PlatformException {
    return true;
  } on MissingPluginException {
    return true;
  }
}

/// Something Android has switched off that BeamLocal needs.
enum RadioIssue { wifi, location, bluetooth }

/// The radio problem a failure is about, if it is one.
RadioIssue? radioIssueFor(TransferFailure failure) => switch (failure) {
  TransferFailure.wifiOff => RadioIssue.wifi,
  TransferFailure.locationOff => RadioIssue.location,
  TransferFailure.bluetoothOff => RadioIssue.bluetooth,
  _ => null,
};

/// Asks Android to switch the radio on. Android shows its own confirmation
/// (Bluetooth, Location) or a small Wi-Fi panel. True when it is on afterwards.
Future<bool> enableRadio(RadioIssue issue) async {
  try {
    return await _appChannel.invokeMethod<bool>('enableRadio', issue.name) ??
        false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}
