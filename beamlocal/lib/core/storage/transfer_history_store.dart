import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

final class TransferHistoryEntry {
  const TransferHistoryEntry({
    required this.name,
    required this.path,
    required this.sizeBytes,
    required this.completedAt,
    this.isReceived = true,
    this.sha256,
    this.peakSpeedMBps,
    this.averageSpeedMBps,
    this.durationMs,
  });

  final String name;
  final String path;
  final int sizeBytes;
  final DateTime completedAt;
  final bool isReceived;
  final String? sha256;
  final double? peakSpeedMBps;
  final double? averageSpeedMBps;
  final int? durationMs;

  bool get isVerified {
    final digest = sha256;
    return digest != null && RegExp(r'^[0-9a-f]{64}$').hasMatch(digest);
  }

  TransferHistoryEntry copyWithPath(String newPath) => TransferHistoryEntry(
    name: name,
    path: newPath,
    sizeBytes: sizeBytes,
    completedAt: completedAt,
    isReceived: isReceived,
    sha256: sha256,
    peakSpeedMBps: peakSpeedMBps,
    averageSpeedMBps: averageSpeedMBps,
    durationMs: durationMs,
  );

  Map<String, Object> toJson() {
    final digest = sha256;
    final peak = peakSpeedMBps;
    final average = averageSpeedMBps;
    final elapsed = durationMs;
    return <String, Object>{
      'name': name,
      'path': path,
      'sizeBytes': sizeBytes,
      'completedAt': completedAt.toIso8601String(),
      'isReceived': isReceived,
      if (digest != null && RegExp(r'^[0-9a-f]{64}$').hasMatch(digest))
        'sha256': digest,
      if (peak != null && peak.isFinite && peak >= 0) 'peakSpeedMBps': peak,
      if (average != null && average.isFinite && average >= 0)
        'averageSpeedMBps': average,
      if (elapsed != null && elapsed >= 0) 'durationMs': elapsed,
    };
  }

  static TransferHistoryEntry? fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final name = value['name'];
    final path = value['path'];
    final size = value['sizeBytes'];
    final completedAt = value['completedAt'];
    final isReceived = value['isReceived'];
    if (name is! String ||
        path is! String ||
        size is! int ||
        completedAt is! String) {
      return null;
    }
    final date = DateTime.tryParse(completedAt);
    if (date == null) return null;
    return TransferHistoryEntry(
      name: name,
      path: path,
      sizeBytes: size,
      completedAt: date,
      isReceived: isReceived is bool ? isReceived : true,
      sha256:
          value['sha256'] is String &&
                  RegExp(r'^[0-9a-f]{64}$').hasMatch(value['sha256'] as String)
              ? value['sha256'] as String
              : null,
      peakSpeedMBps: _validSpeed(value['peakSpeedMBps']),
      averageSpeedMBps: _validSpeed(value['averageSpeedMBps']),
      durationMs:
          value['durationMs'] is int && (value['durationMs'] as int) >= 0
              ? value['durationMs'] as int
              : null,
    );
  }

  static double? _validSpeed(Object? value) {
    if (value is! num) return null;
    final speed = value.toDouble();
    return speed.isFinite && speed >= 0 ? speed : null;
  }
}

final class TransferHistoryStore {
  const TransferHistoryStore();

  static const String _key = 'fast_flow.received.history.v1';
  static const int _maximumEntries = 30;
  static final StreamController<List<TransferHistoryEntry>> _updates =
      StreamController<List<TransferHistoryEntry>>.broadcast(sync: true);
  static Future<void> _writeQueue = Future<void>.value();

  Stream<List<TransferHistoryEntry>> get updates => _updates.stream;

  Future<List<TransferHistoryEntry>> load() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.reload();
    final raw = preferences.getString(_key);
    if (raw == null || raw.isEmpty) return const <TransferHistoryEntry>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<Object?>) return const <TransferHistoryEntry>[];
      return decoded
          .map(TransferHistoryEntry.fromJson)
          .whereType<TransferHistoryEntry>()
          .toList(growable: false);
    } on FormatException {
      return const <TransferHistoryEntry>[];
    }
  }

  Future<void> add(TransferHistoryEntry entry) {
    final operation = _writeQueue.then((_) => _addSerialized(entry));
    _writeQueue = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _addSerialized(TransferHistoryEntry entry) async {
    final preferences = await SharedPreferences.getInstance();
    final existing = await load(); // also refreshes the preferences cache
    final entries = List<TransferHistoryEntry>.unmodifiable(
      <TransferHistoryEntry>[entry, ...existing].take(_maximumEntries),
    );
    final next = entries.map((value) => value.toJson()).toList(growable: false);
    final saved = await preferences.setString(_key, jsonEncode(next));
    if (!saved) throw StateError('Could not save received-file history.');
    _updates.add(entries);
  }

  Future<void> updateEntryPath({
    required String oldPath,
    required String newPath,
  }) {
    if (oldPath.isEmpty || newPath.isEmpty || oldPath == newPath) {
      return Future<void>.value();
    }
    final operation = _writeQueue.then(
      (_) => _updateEntryPathSerialized(oldPath, newPath),
    );
    _writeQueue = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _updateEntryPathSerialized(
    String oldPath,
    String newPath,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    final existing = await load();
    var changed = false;
    final updated = List<TransferHistoryEntry>.unmodifiable(
      existing.map((entry) {
        if (entry.isReceived && entry.path == oldPath) {
          changed = true;
          return entry.copyWithPath(newPath);
        }
        return entry;
      }),
    );
    if (!changed) return;
    final next = updated.map((value) => value.toJson()).toList(growable: false);
    final saved = await preferences.setString(_key, jsonEncode(next));
    if (!saved) throw StateError('Could not update received-file history.');
    _updates.add(updated);
  }
}
