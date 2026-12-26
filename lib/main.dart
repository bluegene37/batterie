import 'package:flutter/material.dart';
import 'controllers/battery_alarm_controller.dart';
import 'services/battery_service.dart';
// Gene - Dec, 26, 2026: wire shared NativePlatformService and PowerHistoryService into BatteryService and controller
import 'services/native_platform_service.dart';
import 'services/power_history_service.dart';
import 'services/tray_window_service.dart';
import 'theme/app_theme.dart';
import 'ui/dashboard_screen.dart';
// Gene - Oct 24, 2026: Added UpdateStatus import for tray update state wiring.
import 'models/update_info.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final nativePlatform = NativePlatformService();
  final historyService = PowerHistoryService();
  final batteryService = BatteryService(
    nativePlatform: nativePlatform,
    fallbackEtaEstimator: historyService.estimateTimeRemaining,
  );
  final controller = BatteryAlarmController(
    batteryService: batteryService,
    nativePlatform: nativePlatform,
    historyService: historyService,
  );
  final trayService = TrayWindowService();

  await controller.init();

  // Gene - Dec, 26, 2026: wire Snooze, Dismiss, Meeting Mode, Expand Cockpit, and updater quit into TrayWindowService
  await trayService.init(
    onShow: () => controller.refreshSystemAudioState(),
    onTest: () => controller.testAlarm(),
    onToggleTheme: () => controller.toggleThemeMode(),
    onCheckForUpdates: () => controller.checkForUpdates(manual: true),
    onInstallUpdate: () => controller.installUpdate(),
    onSnooze: () => controller.snooze(),
    onDismiss: () => controller.dismiss(),
    onPauseOneHour: () => controller.pauseFor(const Duration(hours: 1)),
    onResumeMonitoring: () => controller.resumeMonitoring(),
    onToggleExpand: () =>
        controller.setExpandedWindowMode(!controller.expandedWindowMode),
    startExpanded: controller.expandedWindowMode,
    onQuit: () {
      controller.flushHistory();
      controller.dispose();
      batteryService.dispose();
    },
  );

  // Surface window when macOS Dock icon or second instance fires reopen event
  nativePlatform.events.listen((event) {
    if (event.type == NativeEventType.secondInstance) {
      trayService.bringToFront();
    }
  });

  // Hook controller to tray & window: ringing takes the window over
  // (always on top, every Space, menu bar + Dock flags); ending it restores
  // a normal window.
  controller.onAlarmTriggered = () async {
    await trayService.enterAlarmMode(controller.batteryInfo);
    await trayService.updateTray(
      controller.batteryInfo,
      true,
      isAlarmActive: true,
      isAlarmSnoozed: false,
      isPaused: controller.isPaused,
      isExpanded: controller.expandedWindowMode,
      menuBarMode: controller.menuBarDisplayMode,
    );
  };
  controller.onAlarmEnded = () async {
    await trayService.exitAlarmMode();
    await trayService.updateTray(
      controller.batteryInfo,
      false,
      isAlarmActive: controller.alarmState.isActive,
      isAlarmSnoozed: controller.alarmState.isSnoozed,
      isPaused: controller.isPaused,
      isExpanded: controller.expandedWindowMode,
      menuBarMode: controller.menuBarDisplayMode,
    );
  };
  controller.onWindowModeChanged = (expanded) {
    trayService.setWindowMode(expanded);
  };
  controller.onQuitForUpdate = () {
    trayService.quit();
  };

  controller.addListener(() {
    trayService.updateTray(
      controller.batteryInfo,
      controller.alarmState.isRinging,
      hasUpdate: controller.hasUpdateAvailable,
      updateVersion: controller.updateInfo?.version,
      isCheckingUpdates: controller.updateStatus == UpdateStatus.checking,
      isAlarmActive: controller.alarmState.isActive,
      isAlarmSnoozed: controller.alarmState.isSnoozed,
      isPaused: controller.isPaused,
      isExpanded: controller.expandedWindowMode,
      menuBarMode: controller.menuBarDisplayMode,
    );
  });

  runApp(BatteryAlarmApp(
    controller: controller,
    trayService: trayService,
  ));
}

class BatteryAlarmApp extends StatelessWidget {
  final BatteryAlarmController controller;
  final TrayWindowService trayService;

  const BatteryAlarmApp({
    super.key,
    required this.controller,
    required this.trayService,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'Batterie',
          debugShowCheckedModeBanner: false,
          themeMode: controller.themeMode,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeAnimationDuration: const Duration(milliseconds: 140),
          home: DashboardScreen(
            controller: controller,
            trayService: trayService,
            onMinimizeToTray: () => trayService.minimizeToTray(),
          ),
        );
      },
    );
  }
}
