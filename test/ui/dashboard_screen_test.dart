// Gene - Nov, 24, 2026: Added dart:io import for platform-aware footnote assertion.
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:batterie/controllers/battery_alarm_controller.dart';
import 'package:batterie/models/battery_info.dart';
import 'package:batterie/services/alarm_service.dart';
import 'package:batterie/services/settings_service.dart';
import 'package:batterie/services/tray_window_service.dart';
// Gene - Nov, 24, 2026: Added UpdateInfo and UpdateService imports for DashboardScreen up-to-date banner dismissal test.
import 'package:batterie/models/update_info.dart';
import 'package:batterie/services/update_service.dart';
import 'package:batterie/ui/dashboard_screen.dart';

class MockAlarmService extends AlarmService {
  // Gene - Dec, 26, 2026: match new escalateVolume and overrideSystemMute optional params
  @override
  Future<void> startAlarm({
    required String soundType,
    String? customPath,
    double volume = 1.0,
    int repeatCount = 0,
    bool escalateVolume = false,
    bool overrideSystemMute = false,
    VoidCallback? onComplete,
  }) async {}

  @override
  Future<void> stopAlarm() async {}
}

class FakeTrayWindowService extends TrayWindowService {
  bool? lastExpandedMode;

  @override
  Future<void> setWindowMode(bool expanded) async {
    lastExpandedMode = expanded;
  }
}

// Gene - Nov, 24, 2026: Added FakeUpdateService for DashboardScreen up-to-date banner dismissal regression test.
class FakeDashboardUpdateService extends UpdateService {
  @override
  Future<UpdateInfo?> checkForUpdates({bool throwOnError = false}) async {
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('DashboardScreen renders wide cockpit telemetry, thresholds, settings, and takeover', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final mockAlarm = MockAlarmService();
    final settingsService = SettingsService();
    final controller = BatteryAlarmController(
      alarmService: mockAlarm,
      settingsService: settingsService,
    );
    await controller.init();

    controller.evaluateBattery(const BatteryInfo(
      percentage: 75,
      isCharging: false,
      source: PowerSource.battery,
      powerWatts: -12.4,
      healthPercent: 92,
      cycleCount: 150,
      temperatureCelsius: 33.2,
    ));

    // Default test viewport is 800x600 (>= 720px -> Expanded 2-column cockpit)
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          controller: controller,
          onMinimizeToTray: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Left live telemetry column
    expect(find.text('75%'), findsOneWidget);
    expect(find.textContaining('Discharging'), findsWidgets);
    expect(find.text('92%'), findsOneWidget);
    expect(find.text('150'), findsOneWidget);
    expect(find.text('33.2°C'), findsOneWidget);

    // Right column defaults to Alarms tab
    expect(find.text('Alarm Thresholds'), findsOneWidget);
    expect(find.text('Add Threshold'), findsOneWidget);

    // Switch to Settings tab
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Alarm Sound & Volume'), findsOneWidget);
    expect(find.text('Test Alarm'), findsOneWidget);
    expect(find.text('Quiet Hours'), findsOneWidget);

    // Switch back to Alarms tab
    await tester.tap(find.text('Alarms'));
    await tester.pumpAndSettle();

    // Verify no ringing banner when idle
    expect(find.text('BATTERY ALARM TRIGGERED!'), findsNothing);

    // Simulate battery dropping to 20%
    controller.evaluateBattery(const BatteryInfo(
      percentage: 20,
      isCharging: false,
      source: PowerSource.battery,
    ));

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Verify the alarm takeover replaces the dashboard.
    expect(find.text('BATTERY ALARM TRIGGERED!'), findsOneWidget);
    expect(find.text('Snooze (5m)'), findsOneWidget);
    expect(find.text('Dismiss'), findsOneWidget);
    expect(find.text('20%'), findsOneWidget);
    expect(find.text('Alarm Thresholds'), findsNothing);

    // Dismiss returns to the normal dashboard.
    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();
    expect(find.text('BATTERY ALARM TRIGGERED!'), findsNothing);
    expect(find.text('Alarm Thresholds'), findsOneWidget);

    controller.dispose();
  });

  // Gene - Dec, 26, 2026: verify compact 4-tab popover switches cleanly across Monitor, Alarms, Insights, and Settings without overflow
  testWidgets('Compact popover (440x680) renders 4 tabs cleanly without overflow', (tester) async {
    tester.view.physicalSize = const Size(440, 680);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final controller = BatteryAlarmController(
      alarmService: MockAlarmService(),
      settingsService: SettingsService(),
    );
    await controller.init();
    controller.evaluateBattery(const BatteryInfo(
      percentage: 83,
      isCharging: false,
      source: PowerSource.battery,
      timeRemaining: '5:10',
      powerWatts: -10.5,
      healthPercent: 95,
    ));

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          controller: controller,
          onMinimizeToTray: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Monitor'), findsOneWidget);
    expect(find.text('Alarms'), findsOneWidget);
    expect(find.text('Insights'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('83%'), findsOneWidget);

    await tester.tap(find.text('Alarms'));
    await tester.pumpAndSettle();
    expect(find.text('Alarm Thresholds'), findsOneWidget);

    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
    expect(find.text('24-Hour Battery & Power'), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Quiet Hours'), findsOneWidget);
    expect(tester.takeException(), isNull);

    controller.dispose();
  });

  testWidgets('Snoozed alarm shows the dashboard with a snooze banner', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = BatteryAlarmController(
      alarmService: MockAlarmService(),
      settingsService: SettingsService(),
    );
    await controller.init();

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(controller: controller, onMinimizeToTray: () {}),
      ),
    );
    await tester.pumpAndSettle();

    controller.evaluateBattery(const BatteryInfo(
      percentage: 9,
      isCharging: false,
      source: PowerSource.battery,
    ));
    await tester.pump();
    await tester.tap(find.text('Snooze (5m)'));
    await tester.pumpAndSettle();

    expect(find.text('Alarm Snoozed (5m)'), findsOneWidget);
    expect(find.text('Alarm Thresholds'), findsOneWidget);
    expect(find.text('BATTERY ALARM TRIGGERED!'), findsNothing);

    controller.dispose();
  });

  testWidgets('Menu bar footnote renders and is wrapped in Flexible to prevent overflow', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = BatteryAlarmController(
      alarmService: MockAlarmService(),
      settingsService: SettingsService(),
    );
    await controller.init();

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(controller: controller, onMinimizeToTray: () {}),
      ),
    );
    await tester.pumpAndSettle();

    final footnoteFinder = find.textContaining(
      Platform.isWindows ? 'Lives in system tray' : 'Lives in menu bar',
    );
    expect(footnoteFinder, findsOneWidget);
    expect(
      find.ancestor(of: footnoteFinder, matching: find.byType(Flexible)),
      findsOneWidget,
    );

    controller.dispose();
  });

  testWidgets('Theme toggle button toggles controller theme mode', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = BatteryAlarmController(
      alarmService: MockAlarmService(),
      settingsService: SettingsService(),
    );
    await controller.init();

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        darkTheme: ThemeData.dark(),
        themeMode: controller.themeMode,
        home: DashboardScreen(controller: controller, onMinimizeToTray: () {}),
      ),
    );
    await tester.pumpAndSettle();

    expect(controller.themeMode, equals(ThemeMode.light));

    // Gene - Dec, 26, 2026: updated tooltip assertion for Precision Instrument theme toggle
    final themeToggleFinder = find.byTooltip('Switch to dark mode');
    expect(themeToggleFinder, findsOneWidget);

    await tester.tap(themeToggleFinder);
    await tester.pumpAndSettle();

    expect(controller.themeMode, equals(ThemeMode.dark));
    controller.dispose();
  });

  testWidgets('Expand toggle switches controller expandedWindowMode', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = BatteryAlarmController(
      alarmService: MockAlarmService(),
      settingsService: SettingsService(),
    );
    await controller.init();
    final fakeTray = FakeTrayWindowService();
    controller.onWindowModeChanged = (expanded) => fakeTray.setWindowMode(expanded);

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          controller: controller,
          trayService: fakeTray,
          onMinimizeToTray: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Expand to 2-column cockpit'));
    await tester.pumpAndSettle();

    expect(controller.expandedWindowMode, isTrue);
    expect(fakeTray.lastExpandedMode, isTrue);

    controller.dispose();
  });

  testWidgets('Repeat count dropdown updates controller repeatCount in Settings tab', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = BatteryAlarmController(
      alarmService: MockAlarmService(),
      settingsService: SettingsService(),
    );
    await controller.init();

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          controller: controller,
          onMinimizeToTray: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(controller.repeatCount, equals(3));
    expect(find.text('Repeat Alarm:'), findsOneWidget);

    await tester.ensureVisible(find.text('3 times'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('3 times'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('5 times').last);
    await tester.pumpAndSettle();

    expect(controller.repeatCount, equals(5));
    controller.dispose();
  });

  testWidgets('Tapping X closes the Batterie is Up to Date banner in DashboardScreen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = BatteryAlarmController(
      alarmService: MockAlarmService(),
      settingsService: SettingsService(),
      updateService: FakeDashboardUpdateService(),
    );
    await controller.init();

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          controller: controller,
          onMinimizeToTray: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await controller.checkForUpdates(manual: true);
    await tester.pumpAndSettle();

    expect(find.text('Batterie is Up to Date'), findsOneWidget);

    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pumpAndSettle();

    expect(find.text('Batterie is Up to Date'), findsNothing);
    expect(controller.updateStatus, equals(UpdateStatus.idle));

    controller.dispose();
  });
}
