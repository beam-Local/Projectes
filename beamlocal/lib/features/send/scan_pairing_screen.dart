import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/transfer/pairing_payload.dart';
import '../../shared/l10n/app_text.dart';

/// Camera screen that reads the receiver's QR code. It closes itself with the
/// [PairingPayload] as soon as a valid BeamLocal code is seen; every other
/// QR code is ignored.
final class ScanPairingScreen extends StatefulWidget {
  const ScanPairingScreen({super.key});

  @override
  State<ScanPairingScreen> createState() => _ScanPairingScreenState();
}

final class _ScanPairingScreenState extends State<ScanPairingScreen> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _handled = false;
  bool _sawOtherCode = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final barcode in capture.barcodes) {
      final payload = PairingPayload.tryParse(barcode.rawValue);
      if (payload != null) {
        _handled = true;
        Navigator.of(context).pop(payload);
        return;
      }
    }
    if (!_sawOtherCode && mounted) setState(() => _sawOtherCode = true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          appText(context, 'Scan QR code', 'مسح رمز QR', 'Scanner le code QR'),
        ),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          MobileScanner(controller: _controller, onDetect: _onDetect),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 3),
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
            ),
          ),
          PositionedDirectional(
            start: 16,
            end: 16,
            bottom: 32,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _sawOtherCode
                      ? appText(
                        context,
                        'This is not a BeamLocal code. Scan the code shown on the receiving phone.',
                        'هذا ليس رمز BeamLocal. امسح الرمز الظاهر على الهاتف المستقبل.',
                        'Ce n’est pas un code BeamLocal. Scannez le code affiché sur le téléphone récepteur.',
                      )
                      : appText(
                        context,
                        'Point the camera at the code on the receiving phone. If the camera does not work, go back and choose the phone from the list.',
                        'وجّه الكاميرا نحو الرمز على الهاتف المستقبل. إذا لم تعمل الكاميرا، ارجع واختر الهاتف من القائمة.',
                        'Pointez la caméra vers le code du téléphone récepteur. Si la caméra ne fonctionne pas, revenez et choisissez le téléphone dans la liste.',
                      ),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
