// Gene - Dec, 26, 2026: unit tests for PowerHistoryService ring buffer, EWMA ETA, session metrics, and JSON persistence

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:batterie/models/battery_info.dart';
import 'package:batterie/models/power_history.dart';
import 'package:batterie/services/power_history_service.dart';

void main() {
  group('PowerHistoryService', () {
    late Directory tempDir;
    late DateTime now;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('batterie_history_test_');
      now = DateTime(2026, 12, 26, 10, 0);
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('records samples, computes drain rate and EWMA ETA, and prunes >24h', () async {
      final file = File('${tempDir.path}/power_history.json');
      final service = PowerHistoryService(
        clock: () => now,
        storageFileProvider: () async => file,
      );

      // 80% -> 70% over 60 minutes = 10%/hr drain rate
      service.recordSample(const BatteryInfo(
        percentage: 80,
        isCharging: false,
        powerWatts: -12.0,
      ));
      now = now.add(const Duration(minutes: 30));
      service.recordSample(const BatteryInfo(
        percentage: 75,
        isCharging: false,
        powerWatts: -14.0,
      ));
      now = now.add(const Duration(minutes: 30));
      const latest = BatteryInfo(
        percentage: 70,
        isCharging: false,
        powerWatts: -13.0,
      );
      service.recordSample(latest);

      final eta = service.estimateTimeRemaining(latest);
      expect(eta, equals('7:00'));

      final insights = service.computeSessionInsights();
      expect(insights.drainRatePercentPerHour, closeTo(10.0, 0.1));
      expect(insights.averageWatts, closeTo(-13.0, 0.1));
      expect(insights.estimatedFullRuntime?.inHours, equals(10));

      // Advance 25 hours -> old samples pruned
      now = now.add(const Duration(hours: 25));
      service.recordSample(const BatteryInfo(percentage: 68, isCharging: false));
      expect(service.samples.length, equals(1));
      expect(service.samples.first.percentage, equals(68));

      service.dispose();
    });

    test('persists and reloads samples and activity events, ignoring corrupt JSON', () async {
      final file = File('${tempDir.path}/power_history.json');
      final service = PowerHistoryService(
        clock: () => now,
        storageFileProvider: () async => file,
      );

      service.recordSample(const BatteryInfo(percentage: 55, isCharging: false), force: true);
      service.recordEvent(
        type: AlarmLogType.triggered,
        ruleLabel: 'Warning',
        percentage: 20,
        detail: 'Low battery',
      );
      await service.flush();

      final reloaded = PowerHistoryService(
        clock: () => now,
        storageFileProvider: () async => file,
      );
      await reloaded.load();
      expect(reloaded.samples.length, equals(1));
      expect(reloaded.events.length, equals(1));
      expect(reloaded.events.first.ruleLabel, equals('Warning'));

      // Corrupt JSON falls back cleanly
      await file.writeAsString('{broken json');
      final recovered = PowerHistoryService(
        clock: () => now,
        storageFileProvider: () async => file,
      );
      await recovered.load();
      expect(recovered.samples, isEmpty);
      expect(recovered.events, isEmpty);

      service.dispose();
      reloaded.dispose();
      recovered.dispose();
    });
  });
}
