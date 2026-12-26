import 'package:flutter/material.dart';
import 'package:flutter_driver/driver_extension.dart';
import 'package:batterie/controllers/battery_alarm_controller.dart';
import 'package:batterie/main.dart' as app;
// Gene - Dec, 26, 2026: support compact/cockpit mode switching and realistic sample history for QA screenshot capture
import 'package:batterie/models/battery_info.dart';
import 'package:batterie/services/battery_service.dart';
import 'package:batterie/services/native_platform_service.dart';
import 'package:batterie/services/power_history_service.dart';
import 'package:batterie/services/tray_window_service.dart';

void main() async {
  BatteryAlarmController? controller;
  TrayWindowService? trayService;

  enableFlutterDriverExtension(handler: (message) async {
    if (message == 'light') {
      await controller?.setThemeMode(ThemeMode.light);
      return 'ok';
    } else if (message == 'dark') {
      await controller?.setThemeMode(ThemeMode.dark);
      return 'ok';
    } else if (message == 'compact') {
      await controller?.setExpandedWindowMode(false);
      await trayService?.setWindowMode(false);
      return 'ok';
    } else if (message == 'cockpit') {
      await controller?.setExpandedWindowMode(true);
      await trayService?.setWindowMode(true);
      return 'ok';
    }
    return 'unknown';
  });

  final nativePlatform = NativePlatformService();
  final historyService = PowerHistoryService();
  final batteryService = BatteryService(
    nativePlatform: nativePlatform,
    fallbackEtaEstimator: historyService.estimateTimeRemaining,
  );
  controller = BatteryAlarmController(
    batteryService: batteryService,
    nativePlatform: nativePlatform,
    historyService: historyService,
  );
  trayService = TrayWindowService();

  await controller.init(scheduleUpdateChecks: false);

  // Seed a realistic 2-hour power trend if the chart is empty on a fresh QA run
  if (historyService.samples.length < 4) {
    final now = DateTime.now();
    for (int i = 10; i >= 1; i--) {
      final t = now.subtract(Duration(minutes: i * 12));
      final pct = (92 - (10 - i)).clamp(20, 100);
      final fake = PowerHistoryService(clock: () => t);
      fake.recordSample(BatteryInfo(
        percentage: pct,
        isCharging: false,
        powerWatts: -11.5 - (i % 3) * 1.4,
      ));
      historyService.recordSample(
        BatteryInfo(
          percentage: pct,
          isCharging: false,
          powerWatts: -11.5 - (i % 3) * 1.4,
        ),
        force: true,
      );
    }
  }

  await trayService.init(
    onShow: () {},
    onTest: () => controller?.testAlarm(),
    onToggleTheme: () => controller?.toggleThemeMode(),
    onToggleExpand: () =>
        controller?.setExpandedWindowMode(!(controller.expandedWindowMode)),
    startExpanded: false,
    onQuit: () {
      controller?.dispose();
      batteryService.dispose();
    },
  );
  controller.onWindowModeChanged = (expanded) => trayService?.setWindowMode(expanded);

  runApp(app.BatteryAlarmApp(
    controller: controller,
    trayService: trayService,
  ));
}
