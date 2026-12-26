import 'package:flutter_test/flutter_test.dart';
import 'package:batterie/models/battery_info.dart';
import 'package:batterie/models/threshold_rule.dart';
import 'package:batterie/models/alarm_state.dart';

void main() {
  group('ThresholdRule tests', () {
    test('ThresholdRule serializes and deserializes correctly', () {
      final rule = ThresholdRule(
        id: 'rule-1',
        percentage: 15,
        label: 'Urgent Battery',
        isEnabled: true,
        soundType: 'siren',
        customSoundPath: null,
      );

      final json = rule.toJson();
      final fromJson = ThresholdRule.fromJson(json);

      expect(fromJson.id, equals('rule-1'));
      expect(fromJson.percentage, equals(15));
      expect(fromJson.label, equals('Urgent Battery'));
      expect(fromJson.isEnabled, isTrue);
      expect(fromJson.soundType, equals('siren'));
      expect(fromJson.customSoundPath, isNull);
    });

    test('ThresholdRule copyWith updates fields correctly', () {
      final rule = ThresholdRule(
        id: 'rule-2',
        percentage: 20,
        label: 'Warning',
        isEnabled: true,
        soundType: 'bell',
      );

      final updated = rule.copyWith(percentage: 25, isEnabled: false);
      expect(updated.percentage, equals(25));
      expect(updated.isEnabled, isFalse);
      expect(updated.label, equals('Warning'));
      expect(updated.soundType, equals('bell'));
    });
  });

  group('BatteryInfo tests', () {
    test('BatteryInfo status description works for discharging and charging', () {
      final discharging = BatteryInfo(
        percentage: 18,
        isCharging: false,
        source: PowerSource.battery,
      );
      expect(discharging.percentage, equals(18));
      expect(discharging.isDischarging, isTrue);
      expect(discharging.statusText, contains('18%'));
      expect(discharging.statusText, contains('Discharging'));

      final charging = BatteryInfo(
        percentage: 85,
        isCharging: true,
        source: PowerSource.ac,
      );
      expect(charging.isCharging, isTrue);
      expect(charging.isDischarging, isFalse);
      expect(charging.statusText, contains('85%'));
      expect(charging.statusText, contains('Charging'));
    });
  });

  group('AlarmState tests', () {
    test('AlarmState tracks ringing and snooze correctly', () {
      final idle = AlarmState.idle();
      expect(idle.status, equals(AlarmStatus.idle));
      expect(idle.isRinging, isFalse);
      expect(idle.isSnoozed, isFalse);

      final rule = ThresholdRule(
        id: 'rule-10',
        percentage: 10,
        label: 'Critical',
        isEnabled: true,
        soundType: 'siren',
      );

      final ringing = AlarmState.ringing(rule);
      expect(ringing.status, equals(AlarmStatus.ringing));
      expect(ringing.isRinging, isTrue);
      expect(ringing.triggeredRule?.percentage, equals(10));

      final snoozeUntil = DateTime.now().add(const Duration(minutes: 5));
      final snoozed = ringing.toSnoozed(snoozeUntil);
      expect(snoozed.status, equals(AlarmStatus.snoozed));
      expect(snoozed.isRinging, isFalse);
      expect(snoozed.isSnoozed, isTrue);
      expect(snoozed.snoozeUntil, equals(snoozeUntil));
    });
  });

  // Gene - Dec, 26, 2026: cover Batterie 2.0 telemetry fields, v1->v2 rule migration, and QuietHours overnight windows
  group('Batterie 2.0 extended models', () {
    test('ThresholdRule migrates v1 JSON without type/urgency cleanly', () {
      final legacy = ThresholdRule.fromJson({
        'id': 'legacy-1',
        'percentage': 20,
        'label': 'Warning',
        'isEnabled': true,
        'soundType': 'siren',
      });
      expect(legacy.type, equals(ThresholdType.lowBattery));
      expect(legacy.urgency, equals(AlarmUrgency.takeover));
      expect(legacy.escalateVolume, isFalse);
      expect(legacy.webhookUrl, isNull);
    });

    test('ThresholdRule round-trips high-charge rule and strips automation on safe export', () {
      const rule = ThresholdRule(
        id: 'high-80',
        percentage: 80,
        label: 'Unplug',
        soundType: 'chime',
        type: ThresholdType.highBattery,
        urgency: AlarmUrgency.gentle,
        escalateVolume: true,
        webhookUrl: 'https://hooks.example.com/notify',
        shellCommand: 'echo unplug',
      );
      final full = ThresholdRule.fromJson(rule.toJson());
      expect(full, equals(rule));

      final safe = ThresholdRule.fromJson(rule.toJson(includeAutomation: false));
      expect(safe.webhookUrl, isNull);
      expect(safe.shellCommand, isNull);
      expect(safe.type, equals(ThresholdType.highBattery));
    });

    test('BatteryInfo.fromNativeMap parses telemetry and desktop no-battery state', () {
      final laptop = BatteryInfo.fromNativeMap({
        'hasBattery': true,
        'percentage': 76,
        'isCharging': false,
        'isOnAc': false,
        'timeRemainingMinutes': 245,
        'powerWatts': -13.8,
        'voltageVolts': 11.7,
        'amperageAmps': -1.18,
        'healthPercent': 92.4,
        'cycleCount': 142,
        'temperatureCelsius': 32.6,
        'condition': 'normal',
      });
      expect(laptop.hasBattery, isTrue);
      expect(laptop.timeRemaining, equals('4:05'));
      expect(laptop.formattedWatts, equals('-13.8 W'));
      expect(laptop.condition, equals(BatteryCondition.normal));

      final desktop = BatteryInfo.fromNativeMap({'hasBattery': false});
      expect(desktop.hasBattery, isFalse);
      expect(desktop.isDischarging, isFalse);
      expect(desktop.statusText, contains('No battery'));
    });
  });
}
