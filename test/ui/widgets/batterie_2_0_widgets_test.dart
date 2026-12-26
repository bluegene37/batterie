// Gene - Dec, 26, 2026: widget tests for PowerHistoryChart, TelemetryStrip, and AlarmTakeover v2 palettes

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:batterie/models/alarm_state.dart';
import 'package:batterie/models/battery_info.dart';
import 'package:batterie/models/power_history.dart';
import 'package:batterie/models/threshold_rule.dart';
import 'package:batterie/theme/app_theme.dart';
import 'package:batterie/ui/widgets/alarm_takeover.dart';
import 'package:batterie/ui/widgets/power_history_chart.dart';
import 'package:batterie/ui/widgets/telemetry_strip.dart';

void main() {
  testWidgets('TelemetryStrip renders health, cycles, temp, and electrical power cleanly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(12),
            child: TelemetryStrip(
              info: BatteryInfo(
                percentage: 78,
                isCharging: false,
                healthPercent: 91.4,
                cycleCount: 184,
                temperatureCelsius: 33.4,
                voltageVolts: 11.8,
                amperageAmps: -1.2,
                condition: BatteryCondition.normal,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('91%'), findsOneWidget);
    expect(find.text('184'), findsOneWidget);
    expect(find.text('33.4°C'), findsOneWidget);
    expect(find.text('11.8V'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PowerHistoryChart renders % and Watts toggle modes cleanly', (tester) async {
    final base = DateTime(2026, 12, 26, 8, 0).millisecondsSinceEpoch;
    final samples = [
      PowerSample(timestampMs: base, percentage: 90, powerWatts: -11.0, isCharging: false),
      PowerSample(timestampMs: base + 1800000, percentage: 82, powerWatts: -14.5, isCharging: false),
      PowerSample(timestampMs: base + 3600000, percentage: 95, powerWatts: 45.0, isCharging: true),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(12),
            child: PowerHistoryChart(
              samples: samples,
              rules: const [
                ThresholdRule(id: 'l', percentage: 20, label: 'Low'),
                ThresholdRule(
                  id: 'h',
                  percentage: 80,
                  label: 'Unplug',
                  type: ThresholdType.highBattery,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('24-Hour Battery & Power'), findsOneWidget);
    expect(find.text('Watts'), findsOneWidget);

    await tester.tap(find.text('Watts'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('AlarmTakeover renders thermal and charge-limit headlines and quick snooze chips', (tester) async {
    int? snoozedFor;
    const thermalRule = ThresholdRule(
      id: 't1',
      percentage: 42,
      label: 'Battery Hot',
      type: ThresholdType.highTemperature,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: AlarmTakeover(
            alarmState: AlarmState.ringing(thermalRule),
            batteryInfo: const BatteryInfo(
              percentage: 65,
              isCharging: true,
              temperatureCelsius: 43.2,
              powerWatts: 58.0,
            ),
            snoozeMinutes: 5,
            onSnooze: () {},
            onSnoozeForMinutes: (m) => snoozedFor = m,
            onDismiss: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('THERMAL WARNING!'), findsOneWidget);
    expect(find.text('43.2°C'), findsOneWidget);
    expect(find.text('+10m'), findsOneWidget);

    await tester.tap(find.text('+10m'));
    await tester.pump();
    expect(snoozedFor, equals(10));
  });
}
