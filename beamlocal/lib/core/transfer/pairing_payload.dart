import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// What the receiving phone shows in its QR code.
///
/// Example: `fastflow://pair?v=1&n=Galaxy+A70&s=ff-3F9K2&t=Qx7mR2...`
///
/// * `v`: protocol version.
/// * `n`: name of the receiving phone.
/// * `s`: session id, so the sender finds exactly this phone.
/// * `t`: secret token (128 random bits), new for every receive session.
///
/// It never contains file names or personal data. The connection itself is
/// encrypted by the transport; the secret [token] is what proves that the
/// sender really scanned *this* phone's screen (see [proofFor]).
final class PairingPayload {
  const PairingPayload({
    required this.deviceName,
    required this.sessionId,
    required this.token,
    this.version = currentVersion,
  });

  static const int currentVersion = 1;
  static const String scheme = 'fastflow';
  static const String host = 'pair';

  static const int _tokenBytes = 16;
  static const int _sessionLength = 5;
  static const int _maxNameLength = 40;

  /// No I, L, O, 0 or 1, so the id is easy to read if someone types it.
  static const String _sessionAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  static final RegExp _sessionPattern = RegExp(r'^ff-[A-Z2-9]{5}$');
  static final RegExp _tokenPattern = RegExp(r'^[A-Za-z0-9_-]{22}$');

  final int version;
  final String deviceName;
  final String sessionId;
  final String token;

  /// Creates a fresh payload. Pass [random] only in tests.
  factory PairingPayload.generate({
    required String deviceName,
    Random? random,
  }) {
    final rng = random ?? Random.secure();
    final id =
        List<String>.generate(
          _sessionLength,
          (_) => _sessionAlphabet[rng.nextInt(_sessionAlphabet.length)],
        ).join();
    final bytes = Uint8List.fromList(
      List<int>.generate(_tokenBytes, (_) => rng.nextInt(256)),
    );
    return PairingPayload(
      deviceName: _cleanName(deviceName),
      sessionId: 'ff-$id',
      token: base64UrlEncode(bytes).replaceAll('=', ''),
    );
  }

  /// Reads a scanned QR text. Returns null for anything that is not a valid
  /// Fast Flow pairing code, so random QR codes are ignored safely.
  static PairingPayload? tryParse(String? raw) {
    if (raw == null) return null;
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != scheme || uri.host != host) return null;
    final params = uri.queryParameters;
    final version = int.tryParse(params['v'] ?? '');
    final name = params['n'];
    final session = params['s'];
    final token = params['t'];
    if (version != currentVersion ||
        name == null ||
        session == null ||
        token == null) {
      return null;
    }
    if (!_sessionPattern.hasMatch(session) || !_tokenPattern.hasMatch(token)) {
      return null;
    }
    final cleaned = _cleanName(name);
    if (cleaned.isEmpty) return null;
    return PairingPayload(
      deviceName: cleaned,
      sessionId: session,
      token: token,
    );
  }

  Uri toUri() => Uri(
    scheme: scheme,
    host: host,
    queryParameters: <String, String>{
      'v': '$version',
      'n': deviceName,
      's': sessionId,
      't': token,
    },
  );

  /// The text to put inside the QR code.
  String encode() => toUri().toString();

  /// Proof the sender sends after connecting, computed from the secret
  /// [token]. It is tied to [channelToken] (the authentication token of the
  /// encrypted connection), so a proof copied from one connection is useless
  /// on another one.
  String proofFor(String channelToken) {
    final mac = Hmac(sha256, utf8.encode(token));
    final digest = mac.convert(
      utf8.encode('fastflow-pair-v$version|$sessionId|$channelToken'),
    );
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  /// Receiver side: true only if [proof] was made with this payload's token
  /// for this very [channelToken].
  bool verifyProof(String proof, String channelToken) =>
      _constantTimeEquals(proof, proofFor(channelToken));

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return difference == 0;
  }

  static String _cleanName(String value) {
    final cleaned =
        value
            .replaceAll(RegExp(r'[\u0000-\u001F\u007F]'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
    if (cleaned.length <= _maxNameLength) return cleaned;
    return cleaned.substring(0, _maxNameLength).trimRight();
  }
}
