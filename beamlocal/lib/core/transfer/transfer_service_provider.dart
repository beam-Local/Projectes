import 'package:flutter/foundation.dart';

import 'fake_transfer_service.dart';
import 'nearby_transfer_service.dart';
import 'transfer_service.dart';

/// Set with `flutter run --dart-define=FAST_FLOW_FAKE=true` to use the
/// simulated engine (handy for trying the screens on one phone).
const bool _useFake = bool.fromEnvironment('FAST_FLOW_FAKE');

/// The one place that decides which engine the app uses.
///
/// By default the real engine (Nearby Connections) is used. The simulated
/// engine is for debug builds only: a release build refuses to start with it,
/// so a fake engine can never reach users by accident.
final TransferService transferService = _create();

TransferService _create() {
  if (_useFake) {
    if (kReleaseMode) {
      throw UnsupportedError('The simulated engine cannot be used in release.');
    }
    return FakeTransferService();
  }
  return NearbyTransferService();
}

/// True while the simulated engine is in use, so screens can say so.
bool get isTransferSimulated => transferService is FakeTransferService;
