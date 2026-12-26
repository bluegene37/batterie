// Gene - Dec, 26, 2026: rolling 24h power history ring buffer, alarm activity log, and session drain analytics

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../models/battery_info.dart';
import '../models/power_history.dart';

class PowerHistoryService {
  static const int maxSamples = 1440;
  static const int maxEvents = 100;
  static const Duration retentionWindow = Duration(hours: 24);
  static const Duration minSampleInterval = Duration(seconds: 60);

  final DateTime Function() _clock;
  final Future<File> Function()? _storageFileProvider;
  final List<PowerSample> _samples = [];
  final List<AlarmLogEntry> _events = [];
  Timer? _flushTimer;
  bool _dirty = false;
  // Gene - Dec, 26, 2026: track active disk write so awaiting flush() waits for in-flight writes to finish
  Future<void>? _activeFlush;

  PowerHistoryService({
    DateTime Function()? clock,
    Future<File> Function()? storageFileProvider,
  })  : _clock = clock ?? DateTime.now,
        _storageFileProvider = storageFileProvider;

  List<PowerSample> get samples => List.unmodifiable(_samples);
  List<AlarmLogEntry> get events => List.unmodifiable(_events);

  Future<File?> _resolveStorageFile() async {
    try {
      if (_storageFileProvider != null) {
        return await _storageFileProvider();
      }
      if (Platform.environment.containsKey('FLUTTER_TEST')) {
        return null;
      }
      final dir = await getApplicationSupportDirectory();
      return File('${dir.path}/power_history.json');
    } catch (e) {
      debugPrint('PowerHistoryService storage resolve error: $e');
      return null;
    }
  }

  Future<void> load() async {
    final file = await _resolveStorageFile();
    if (file == null || !file.existsSync()) return;

    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;

      _samples.clear();
      final rawSamples = decoded['samples'] as List<dynamic>? ?? [];
      for (final item in rawSamples) {
        if (item is Map<String, dynamic>) {
          _samples.add(PowerSample.fromJson(item));
        }
      }

      _events.clear();
      final rawEvents = decoded['events'] as List<dynamic>? ?? [];
      for (final item in rawEvents) {
        if (item is Map<String, dynamic>) {
          _events.add(AlarmLogEntry.fromJson(item));
        }
      }

      _prune();
    } catch (e) {
      debugPrint('PowerHistoryService corrupt history ignored: $e');
      _samples.clear();
      _events.clear();
    }
  }

  bool recordSample(BatteryInfo info, {bool force = false}) {
    if (!info.hasBattery) return false;
    final now = _clock();
    final nowMs = now.millisecondsSinceEpoch;

    if (!force && _samples.isNotEmpty) {
      final last = _samples.last;
      final elapsedMs = nowMs - last.timestampMs;
      final stateChanged = last.isCharging != info.isCharging ||
          last.percentage != info.percentage;
      if (!stateChanged && elapsedMs < minSampleInterval.inMilliseconds) {
        return false;
      }
    }

    _samples.add(PowerSample(
      timestampMs: nowMs,
      percentage: info.percentage,
      powerWatts: info.powerWatts,
      isCharging: info.isCharging,
      temperatureCelsius: info.temperatureCelsius,
    ));
    _prune();
    _scheduleFlush();
    return true;
  }

  void recordEvent({
    required AlarmLogType type,
    required String ruleLabel,
    required int percentage,
    required String detail,
  }) {
    _events.insert(
      0,
      AlarmLogEntry(
        timestampMs: _clock().millisecondsSinceEpoch,
        type: type,
        ruleLabel: ruleLabel,
        percentage: percentage,
        detail: detail,
      ),
    );
    if (_events.length > maxEvents) {
      _events.removeRange(maxEvents, _events.length);
    }
    _dirty = true;
    flush();
  }

  Future<void> clearEvents() async {
    _events.clear();
    _dirty = true;
    await flush();
  }

  Future<void> clearAll() async {
    _samples.clear();
    _events.clear();
    _dirty = true;
    await flush();
  }

  /// Estimates H:MM time remaining (or time to full) from recent trend when OS gives none.
  String? estimateTimeRemaining(BatteryInfo info) {
    if (!info.hasBattery || _samples.length < 2) return null;

    final targetCharging = info.isCharging;
    final session = _currentSessionSamples(targetCharging);
    if (session.length < 2) return null;

    final first = session.first;
    final last = session.last;
    final spanMs = last.timestampMs - first.timestampMs;
    if (spanMs < const Duration(minutes: 3).inMilliseconds) return null;

    final spanHours = spanMs / (1000.0 * 3600.0);
    final deltaPct = targetCharging
        ? (last.percentage - first.percentage).toDouble()
        : (first.percentage - last.percentage).toDouble();

    if (deltaPct <= 0.5) return null;
    final ratePctPerHour = deltaPct / spanHours;
    if (ratePctPerHour <= 0.1 || ratePctPerHour > 200.0) return null;

    final remainingPct = targetCharging
        ? (100 - info.percentage).toDouble()
        : info.percentage.toDouble();
    if (remainingPct <= 0) return null;

    final minutes = ((remainingPct / ratePctPerHour) * 60.0).round();
    return BatteryInfo.formatMinutes(minutes);
  }

  SessionInsights computeSessionInsights() {
    if (_samples.isEmpty) return SessionInsights.empty;
    final latest = _samples.last;
    final session = _currentSessionSamples(latest.isCharging);

    final nowMs = _clock().millisecondsSinceEpoch;
    final cutoff24h = nowMs - retentionWindow.inMilliseconds;
    final triggers24h = _events
        .where((e) =>
            e.timestampMs >= cutoff24h &&
            (e.type == AlarmLogType.triggered ||
                e.type == AlarmLogType.gentleAlert))
        .length;

    if (session.isEmpty) {
      return SessionInsights(
        isChargingSession: latest.isCharging,
        totalTriggers24h: triggers24h,
      );
    }

    final first = session.first;
    final last = session.last;
    final duration = Duration(milliseconds: (last.timestampMs - first.timestampMs).clamp(0, 86400000));

    final wattsSamples = session
        .map((s) => s.powerWatts)
        .whereType<double>()
        .toList();
    final avgWatts = wattsSamples.isEmpty
        ? null
        : wattsSamples.reduce((a, b) => a + b) / wattsSamples.length;

    double? drainRate;
    Duration? fullRuntime;
    if (!latest.isCharging && duration.inMinutes >= 3) {
      final deltaPct = (first.percentage - last.percentage).toDouble();
      if (deltaPct > 0) {
        final hours = duration.inMilliseconds / (1000.0 * 3600.0);
        drainRate = deltaPct / hours;
        if (drainRate > 0.5 && drainRate < 150.0) {
          final totalMinutes = ((100.0 / drainRate) * 60.0).round();
          fullRuntime = Duration(minutes: totalMinutes);
        }
      }
    }

    return SessionInsights(
      drainRatePercentPerHour: drainRate,
      averageWatts: avgWatts,
      estimatedFullRuntime: fullRuntime,
      sessionDuration: duration,
      isChargingSession: latest.isCharging,
      totalTriggers24h: triggers24h,
    );
  }

  List<PowerSample> _currentSessionSamples(bool isCharging) {
    final result = <PowerSample>[];
    for (int i = _samples.length - 1; i >= 0; i--) {
      if (_samples[i].isCharging != isCharging) break;
      result.add(_samples[i]);
    }
    return result.reversed.toList();
  }

  void _prune() {
    final cutoffMs =
        _clock().millisecondsSinceEpoch - retentionWindow.inMilliseconds;
    _samples.removeWhere((s) => s.timestampMs < cutoffMs);
    if (_samples.length > maxSamples) {
      _samples.removeRange(0, _samples.length - maxSamples);
    }
  }

  void _scheduleFlush() {
    _dirty = true;
    _flushTimer ??= Timer(const Duration(seconds: 60), () {
      _flushTimer = null;
      flush();
    });
  }

  // Future<void> flush() async {
  //   _flushTimer?.cancel();
  //   _flushTimer = null;
  //   if (!_dirty) return;
  //   _dirty = false;
  //
  //   final file = await _resolveStorageFile();
  //   if (file == null) return;
  //
  //   try {
  //     if (!file.parent.existsSync()) {
  //       await file.parent.create(recursive: true);
  //     }
  //     final payload = jsonEncode({
  //       'schemaVersion': 1,
  //       'samples': _samples.map((s) => s.toJson()).toList(),
  //       'events': _events.map((e) => e.toJson()).toList(),
  //     });
  //     await file.writeAsString(payload);
  //   } catch (e) {
  //     debugPrint('PowerHistoryService flush error: $e');
  //   }
  // }

  // Gene - Dec, 26, 2026: serialize flushes so callers awaiting flush() wait for any write started by recordEvent()
  Future<void> flush() async {
    _flushTimer?.cancel();
    _flushTimer = null;

    while (_activeFlush != null) {
      await _activeFlush;
      if (!_dirty) return;
    }
    if (!_dirty) return;
    _dirty = false;

    final future = _writeToDisk();
    _activeFlush = future;
    try {
      await future;
    } finally {
      if (identical(_activeFlush, future)) {
        _activeFlush = null;
      }
    }

    if (_dirty) {
      await flush();
    }
  }

  Future<void> _writeToDisk() async {
    final file = await _resolveStorageFile();
    if (file == null) return;

    try {
      if (!file.parent.existsSync()) {
        await file.parent.create(recursive: true);
      }
      final payload = jsonEncode({
        'schemaVersion': 1,
        'samples': _samples.map((s) => s.toJson()).toList(),
        'events': _events.map((e) => e.toJson()).toList(),
      });
      await file.writeAsString(payload);
    } catch (e) {
      debugPrint('PowerHistoryService flush error: $e');
    }
  }

  void dispose() {
    _flushTimer?.cancel();
    _flushTimer = null;
  }
}
