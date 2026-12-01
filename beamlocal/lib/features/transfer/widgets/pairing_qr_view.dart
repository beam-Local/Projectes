import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/transfer/pairing_payload.dart';

/// The QR code the receiving phone shows. It is always dark on white, so it
/// scans reliably even in dark mode.
final class PairingQrView extends StatelessWidget {
  const PairingQrView({required this.payload, super.key});

  final PairingPayload payload;

  @override
  Widget build(BuildContext context) => Center(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: QrImageView(
          data: payload.encode(),
          size: 220,
          backgroundColor: Colors.white,
          errorCorrectionLevel: QrErrorCorrectLevel.M,
        ),
      ),
    ),
  );
}
