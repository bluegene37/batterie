// Gene - Dec, 26, 2026: unit tests for pure-Dart AlarmEngine covering low/high/thermal rules, critical-override snooze, per-rule hysteresis, Quiet Hours, and Meeting Mode

import 'package:flutter_test/flutter_test.dart';
import 'package:batterie/models/alarm_state.dart';
import 'package:batterie/models/battery_info.dart';
import 'package:batterie/models/quiet_hours_config.dart';
import 'package:batterie/models/threshold_rule.dart';
import 'package:batterie/services/alarm_engine.dart';

void main() {
  group('AlarmEngine', () {
    late DateTime currentTime;
    late AlarmEngine engine;

    const low20 = ThresholdRule(
      id: 'low-20',
      percentage: 20,
      label: 'Warning',
      type: ThresholdType.lowBattery,
      urgency: AlarmUrgency.takeover,
    );
    const low10 = ThresholdRule(
      id: 'low-10',
      percentage: 10,
      label: 'Critical',
      type: ThresholdType.lowBattery,
      urgency: AlarmUrgency.takeover,
    );
    const high80 = ThresholdRule(
      id: 'high-80',
      percentage: 80,
      label: 'Unplug Charger',
      type: ThresholdType.highBattery,
      urgency: AlarmUrgency.gentle,
    );
    const temp42 = ThresholdRule(
      id: 'temp-42',
      percentage: 42,
      label: 'Battery Hot',
      type: ThresholdType.highTemperature,
      urgency: AlarmUrgency.takeover,
    );

    setUp(() {
      currentTime = DateTime(2026, 12, 26, 14, 0);
      engine = AlarmEngine(clock: () => currentTime);
    });

    test('critical lower threshold breaks through an active snooze', () {
      const rules = [low20, low10];

      // Trigger 20% and snooze for 10 minutes
      final t1 = engine.evaluate(
        info: const BatteryInfo(percentage: 19, isCharging: false),
        rules: rules,
        quietHours: const QuietHoursConfig(),
      );
      expect(t1.action, equals(AlarmAction.startTakeover));
      expect(t1.triggeredRule?.id, equals('low-20'));

      engine.snooze(10);
      expect(engine.state.isSnoozed, isTrue);

      // Still snoozed at 15% (same 20% rule)
      final t2 = engine.evaluate(
        info: const BatteryInfo(percentage: 15, isCharging: false),
        rules: rules,
        quietHours: const QuietHoursConfig(),
      );
      expect(t2.action, equals(AlarmAction.none));
      expect(engine.state.isSnoozed, isTrue);

      // Battery drops to 10% -> must break through snooze immediately!
      final t3 = engine.evaluate(
        info: const BatteryInfo(percentage: 10, isCharging: false),
        rules: rules,
        quietHours: const QuietHoursConfig(),
      );
      expect(t3.action, equals(AlarmAction.startTakeover));
      expect(t3.triggeredRule?.id, equals('low-10'));
      expect(engine.state.isRinging, isTrue);
    });

    test('high-charge rule triggers on AC and auto-disarms on unplug', () {
      const rules = [high80];

      final t1 = engine.evaluate(
        info: const BatteryInfo(
          percentage: 80,
          isCharging: true,
          source: PowerSource.ac,
        ),
        rules: rules,
        quietHours: const QuietHoursConfig(),
      );
      expect(t1.action, equals(AlarmAction.startGentle));
      expect(t1.triggeredRule?.id, equals('high-80'));
      expect(engine.state.isGentleAlert, isTrue);

      // Unplugging immediately disarms high-charge rule
      final t2 = engine.evaluate(
        info: const BatteryInfo(
          percentage: 80,
          isCharging: false,
          source: PowerSource.battery,
        ),
        rules: rules,
        quietHours: const QuietHoursConfig(),
      );
      expect(t2.action, equals(AlarmAction.stop));
      expect(t2.autoDisarmedRule?.id, equals('high-80'));
      expect(engine.state.status, equals(AlarmStatus.idle));
    });

    test('high-temperature rule triggers at >= 42C and auto-clears at <= 40C', () {
      const rules = [temp42];

      final t1 = engine.evaluate(
        info: const BatteryInfo(
          percentage: 60,
          isCharging: false,
          temperatureCelsius: 42.5,
        ),
        rules: rules,
        quietHours: const QuietHoursConfig(),
      );
      expect(t1.action, equals(AlarmAction.startTakeover));
      expect(t1.triggeredRule?.id, equals('temp-42'));

      // 41C still inside hysteresis band -> stays ringing
      final t2 = engine.evaluate(
        info: const BatteryInfo(
          percentage: 60,
          isCharging: false,
          temperatureCelsius: 41.0,
        ),
        rules: rules,
        quietHours: const QuietHoursConfig(),
      );
      expect(t2.action, equals(AlarmAction.none));
      expect(engine.state.isRinging, isTrue);

      // 40C (42 - 2) auto-clears
      final t3 = engine.evaluate(
        info: const BatteryInfo(
          percentage: 60,
          isCharging: false,
          temperatureCelsius: 40.0,
        ),
        rules: rules,
        quietHours: const QuietHoursConfig(),
      );
      expect(t3.action, equals(AlarmAction.stop));
      expect(engine.state.status, equals(AlarmStatus.idle));
    });

    test('per-rule hysteresis tracks multiple dismissed rules independently', () {
      const rules = [low20, low10];

      // Trigger & dismiss 20%
      engine.evaluate(
        info: const BatteryInfo(percentage: 19, isCharging: false),
        rules: rules,
        quietHours: const QuietHoursConfig(),
      );
      engine.dismiss();

      // Trigger & dismiss 10%
      engine.evaluate(
        info: const BatteryInfo(percentage: 10, isCharging: false),
        rules: rules,
        quietHours: const QuietHoursConfig(),
      );
      engine.dismiss();

      // Recovering to 15% re-arms 10% (15 >= 10+2), but 20% stays dismissed (15 < 20+2)
      final eval15 = engine.evaluate(
        info: const BatteryInfo(percentage: 15, isCharging: false),
        rules: rules,
        quietHours: const QuietHoursConfig(),
      );
      expect(eval15.action, equals(AlarmAction.none));
      expect(engine.dismissedRuleIds, contains('low-20'));
      expect(engine.dismissedRuleIds, isNot(contains('low-10')));
    });

    test('Quiet Hours allowCriticalOnly permits <= 10% takeover while muting 20%', () {
      currentTime = DateTime(2026, 12, 26, 23, 30);
      const quiet = QuietHoursConfig(
        enabled: true,
        startMinutes: 22 * 60,
        endMinutes: 7 * 60,
        behavior: QuietHoursBehavior.allowCriticalOnly,
      );

      final eval20 = engine.evaluate(
        info: const BatteryInfo(percentage: 18, isCharging: false),
        rules: const [low20, low10],
        quietHours: quiet,
      );
      expect(eval20.action, equals(AlarmAction.startVisualOnly));

      final eval10 = engine.evaluate(
        info: const BatteryInfo(percentage: 10, isCharging: false),
        rules: const [low20, low10],
        quietHours: quiet,
      );
      expect(eval10.action, equals(AlarmAction.startTakeover));
      expect(eval10.triggeredRule?.id, equals('low-10'));
    });

    test('Meeting Mode pause suppresses alarms and clears on expiry or unplug', () {
      engine.setPauseState(PauseState(
        pausedUntil: currentTime.add(const Duration(minutes: 30)),
      ));

      final paused = engine.evaluate(
        info: const BatteryInfo(percentage: 10, isCharging: false),
        rules: const [low10],
        quietHours: const QuietHoursConfig(),
      );
      expect(paused.action, equals(AlarmAction.none));
      expect(paused.pausedSkippedRule?.id, equals('low-10'));

      // Advance past pause expiry
      currentTime = currentTime.add(const Duration(minutes: 31));
      final resumed = engine.evaluate(
        info: const BatteryInfo(percentage: 10, isCharging: false),
        rules: const [low10],
        quietHours: const QuietHoursConfig(),
      );
      expect(resumed.pauseCleared, isTrue);
      expect(resumed.action, equals(AlarmAction.startTakeover));
    });

    test('no-battery desktop never triggers and disarms any active state', () {
      engine.evaluate(
        info: const BatteryInfo(percentage: 10, isCharging: false),
        rules: const [low10],
        quietHours: const QuietHoursConfig(),
      );
      expect(engine.state.isRinging, isTrue);

      final desktop = engine.evaluate(
        info: const BatteryInfo(
          percentage: 100,
          isCharging: true,
          source: PowerSource.ac,
          hasBattery: false,
        ),
        rules: const [low10, high80],
        quietHours: const QuietHoursConfig(),
      );
      expect(desktop.action, equals(AlarmAction.stop));
      expect(engine.state.status, equals(AlarmStatus.idle));
    });
  });
}
