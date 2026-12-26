import 'dart:io';
import 'package:flutter/material.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';
import '../models/battery_info.dart';
// Gene - Dec, 26, 2026: support configurable macOS menu bar readout and dual-mode window resizing
import '../models/quiet_hours_config.dart';

class TrayWindowService with TrayListener, WindowListener {
  // Gene - Dec, 26, 2026: compact and expanded cockpit window presets tuned to content height
  static const Size compactSize = Size(440, 575);
  static const Size expandedSize = Size(840, 535);
  static const Size minWindowSize = Size(400, 520);
  static const Size maxWindowSize = Size(1200, 840);

  VoidCallback? _onShow;
  VoidCallback? _onTest;
  VoidCallback? _onQuit;
  VoidCallback? _onToggleTheme;
  // Gene - Oct 24, 2026: Added update callbacks for menu bar and tray integration.
  VoidCallback? _onCheckForUpdates;
  VoidCallback? _onInstallUpdate;
  // Gene - Dec, 26, 2026: tray actions for Snooze, Dismiss, Meeting Mode pause, and Cockpit toggle
  VoidCallback? _onSnooze;
  VoidCallback? _onDismiss;
  VoidCallback? _onPauseOneHour;
  VoidCallback? _onResumeMonitoring;
  VoidCallback? _onToggleExpand;

  bool _hasUpdate = false;
  String? _updateVersion;
  bool _isCheckingUpdates = false;
  bool _isAlarmActive = false;
  bool _isAlarmSnoozed = false;
  bool _isPaused = false;
  bool _isExpanded = false;
  bool _isInitialized = false;

  Future<void> init({
    required VoidCallback onShow,
    required VoidCallback onTest,
    required VoidCallback onQuit,
    VoidCallback? onToggleTheme,
    VoidCallback? onCheckForUpdates,
    VoidCallback? onInstallUpdate,
    VoidCallback? onSnooze,
    VoidCallback? onDismiss,
    VoidCallback? onPauseOneHour,
    VoidCallback? onResumeMonitoring,
    VoidCallback? onToggleExpand,
    bool startExpanded = false,
  }) async {
    if (!Platform.isMacOS && !Platform.isWindows && !Platform.isLinux) {
      return;
    }

    _onShow = onShow;
    _onTest = onTest;
    _onQuit = onQuit;
    _onToggleTheme = onToggleTheme;
    _onCheckForUpdates = onCheckForUpdates;
    _onInstallUpdate = onInstallUpdate;
    _onSnooze = onSnooze;
    _onDismiss = onDismiss;
    _onPauseOneHour = onPauseOneHour;
    _onResumeMonitoring = onResumeMonitoring;
    _onToggleExpand = onToggleExpand;
    _isExpanded = startExpanded;

    try {
      await windowManager.ensureInitialized();
      windowManager.addListener(this);

      // Gene - Dec, 26, 2026: use bounded resizable dual-mode window instead of fixed 380px column
      // final windowOptions = WindowOptions(
      //   size: const Size(380, 710),
      //   minimumSize: const Size(380, 710),
      //   maximumSize: const Size(380, 710),
      //   center: true,
      //   backgroundColor: Colors.transparent,
      //   skipTaskbar: false,
      //   title: 'Batterie',
      //   titleBarStyle:
      //       Platform.isMacOS ? TitleBarStyle.hidden : TitleBarStyle.normal,
      //   windowButtonVisibility: true,
      // );
      final initialSize = startExpanded ? expandedSize : compactSize;
      final windowOptions = WindowOptions(
        size: initialSize,
        minimumSize: minWindowSize,
        maximumSize: maxWindowSize,
        center: true,
        backgroundColor: Colors.transparent,
        skipTaskbar: false,
        title: 'Batterie',
        titleBarStyle:
            Platform.isMacOS ? TitleBarStyle.hidden : TitleBarStyle.normal,
        windowButtonVisibility: true,
      );

      await windowManager.waitUntilReadyToShow(windowOptions, () async {
        await windowManager.setPreventClose(true);
        await windowManager.setResizable(true);
        await windowManager.show();
        await windowManager.focus();
      });

      trayManager.addListener(this);
      await _setupTrayIcon(false);
      await _updateContextMenu();

      _isInitialized = true;
    } catch (e) {
      debugPrint('TrayWindowService init error: $e');
    }
  }

  /// Switches smoothly between compact 440x680 popover and 840x620 cockpit.
  Future<void> setWindowMode(bool expanded) async {
    _isExpanded = expanded;
    if (!_isInitialized) return;
    try {
      final target = expanded ? expandedSize : compactSize;
      await windowManager.setMinimumSize(minWindowSize);
      await windowManager.setMaximumSize(maxWindowSize);
      await windowManager.setResizable(true);
      await windowManager.setSize(target, animate: true);
    } catch (e) {
      debugPrint('Error switching window mode: $e');
    }
  }

  Future<void> _setupTrayIcon(bool isRinging) async {
    try {
      final iconPath = Platform.isWindows
          ? (isRinging
              ? 'assets/icons/tray_icon_ringing.ico'
              : 'assets/icons/tray_icon.ico')
          : (isRinging
              ? 'assets/icons/tray_icon_ringing.png'
              : 'assets/icons/tray_icon.png');
      await trayManager.setIcon(iconPath);
      await trayManager.setToolTip('Batterie');
    } catch (e) {
      debugPrint('Error setting tray icon: $e');
    }
  }

  Future<void> _updateContextMenu({String? batterySummary, String? detailSummary}) async {
    final menu = Menu(
      items: [
        MenuItem(
          key: 'status',
          label: batterySummary ?? 'Batterie: Monitoring',
          disabled: true,
        ),
        if (detailSummary != null && detailSummary.isNotEmpty)
          MenuItem(
            key: 'telemetry_status',
            label: detailSummary,
            disabled: true,
          ),
        if (_isAlarmActive || _isAlarmSnoozed) ...[
          MenuItem.separator(),
          if (_isAlarmActive)
            MenuItem(
              key: 'snooze_alarm',
              label: 'Snooze Alarm',
            ),
          MenuItem(
            key: 'dismiss_alarm',
            label: 'Dismiss Alarm',
          ),
        ],
        if (_hasUpdate) ...[
          MenuItem.separator(),
          MenuItem(
            key: 'install_update',
            label: 'Install Update (v${_updateVersion ?? ""})',
          ),
        ] else ...[
          MenuItem(
            key: 'check_updates',
            label: _isCheckingUpdates
                ? 'Checking for Updates…'
                : 'Check for Updates…',
            disabled: _isCheckingUpdates,
          ),
        ],
        MenuItem.separator(),
        MenuItem(
          key: 'show_app',
          label: 'Show Dashboard',
        ),
        MenuItem(
          key: 'toggle_expand',
          label: _isExpanded ? 'Compact Popover' : 'Expand Cockpit',
        ),
        MenuItem(
          key: 'hide_app',
          label: Platform.isMacOS ? 'Hide to Menu Bar' : 'Hide to System Tray',
        ),
        MenuItem.separator(),
        MenuItem(
          key: _isPaused ? 'resume_monitoring' : 'pause_1h',
          label: _isPaused ? 'Resume Alarms' : 'Meeting Mode (Pause 1h)',
        ),
        MenuItem(
          key: 'test_alarm',
          label: 'Test Alarm Sound',
        ),
        MenuItem(
          key: 'toggle_theme',
          label: 'Toggle Dark / Light Theme',
        ),
        MenuItem.separator(),
        MenuItem(
          key: 'quit_app',
          label: 'Quit',
        ),
      ],
    );
    try {
      await trayManager.setContextMenu(menu);
    } catch (e) {
      debugPrint('Error setting context menu: $e');
    }
  }

  /// Formats macOS menu bar text according to [MenuBarDisplayMode].
  static String formatMenuBarTitle(
    BatteryInfo info,
    MenuBarDisplayMode mode, {
    required bool isRinging,
    bool isPaused = false,
  }) {
    if (isRinging) return alarmModeTitle(info.percentage);
    if (!info.hasBattery) return '';
    if (mode == MenuBarDisplayMode.iconOnly) return '';

    final pausePrefix = isPaused ? '⏸ ' : '';
    final pct = '${info.percentage}%';

    switch (mode) {
      case MenuBarDisplayMode.iconOnly:
        return '';
      case MenuBarDisplayMode.percentage:
        return '$pausePrefix$pct';
      case MenuBarDisplayMode.percentageAndTime:
        final tr = info.timeRemaining;
        if (tr != null && tr.isNotEmpty && tr != '0:00') {
          return '$pausePrefix$pct · $tr';
        }
        return '$pausePrefix$pct';
      case MenuBarDisplayMode.percentageAndWatts:
        final w = info.formattedWatts;
        if (w != null) {
          return '$pausePrefix$pct · $w';
        }
        return '$pausePrefix$pct';
    }
  }

  Future<void> updateTray(
    BatteryInfo info,
    bool isRinging, {
    bool? hasUpdate,
    String? updateVersion,
    bool? isCheckingUpdates,
    bool? isAlarmActive,
    bool? isAlarmSnoozed,
    bool? isPaused,
    bool? isExpanded,
    MenuBarDisplayMode menuBarMode = MenuBarDisplayMode.percentage,
  }) async {
    if (!_isInitialized) return;
    if (hasUpdate != null) _hasUpdate = hasUpdate;
    if (updateVersion != null) _updateVersion = updateVersion;
    if (isCheckingUpdates != null) _isCheckingUpdates = isCheckingUpdates;
    if (isAlarmActive != null) _isAlarmActive = isAlarmActive;
    if (isAlarmSnoozed != null) _isAlarmSnoozed = isAlarmSnoozed;
    if (isPaused != null) _isPaused = isPaused;
    if (isExpanded != null) _isExpanded = isExpanded;

    final detailParts = <String>[];
    if (info.formattedWatts != null) detailParts.add(info.formattedWatts!);
    if (info.healthPercent != null) {
      detailParts.add('Health ${info.healthPercent!.round()}%');
    }
    if (info.temperatureCelsius != null) {
      detailParts.add('${info.temperatureCelsius!.toStringAsFixed(1)}°C');
    }
    final detailSummary = detailParts.join(' · ');

    try {
      final flags = [
        if (isRinging) '[ALARM RINGING]',
        if (_isPaused) '[PAUSED]',
      ].join(' ');
      final summary = flags.isEmpty ? info.statusText : '${info.statusText} $flags';
      await trayManager.setToolTip(
        detailSummary.isEmpty ? 'Batterie: $summary' : 'Batterie: $summary ($detailSummary)',
      );
      await _setupTrayIcon(isRinging);
      await _updateContextMenu(
        batterySummary: summary,
        detailSummary: detailSummary,
      );
    } catch (e) {
      debugPrint('Error updating tray: $e');
    }

    final title = formatMenuBarTitle(
      info,
      menuBarMode,
      isRinging: isRinging,
      isPaused: _isPaused,
    );
    await _attempt('tray title', () => trayManager.setTitle(title));
  }

  /// Text shown next to the tray icon while an alarm is ringing.
  static String alarmModeTitle(int percentage) => '⚠ $percentage%';

  /// Alarm takeover: surface the window above every other window and Space,
  /// and flag the menu bar and Dock so the alarm is visible from anywhere.
  Future<void> enterAlarmMode(BatteryInfo info) async {
    await _attempt('visible on all Spaces',
        () => windowManager.setVisibleOnAllWorkspaces(true, visibleOnFullScreen: true));
    await _attempt('always on top', () => windowManager.setAlwaysOnTop(true));
    await bringToFront();
    await _attempt('dock badge', () => windowManager.setBadgeLabel('!'));
    await _attempt('tray title',
        () => trayManager.setTitle(alarmModeTitle(info.percentage)));
  }

  /// Undo [enterAlarmMode]: back to a normal window, no badge, no tray text.
  Future<void> exitAlarmMode() async {
    await _attempt('always on top', () => windowManager.setAlwaysOnTop(false));
    await _attempt('visible on all Spaces',
        () => windowManager.setVisibleOnAllWorkspaces(false));
    await _attempt('dock badge', () => windowManager.setBadgeLabel(''));
    await _attempt('tray title', () => trayManager.setTitle(''));
  }

  Future<void> _attempt(String what, Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      debugPrint('Alarm mode: $what unavailable on this platform: $e');
    }
  }

  Future<void> bringToFront() async {
    try {
      final isVisible = await windowManager.isVisible();
      if (!isVisible) {
        await windowManager.show();
      }
      final isMinimized = await windowManager.isMinimized();
      if (isMinimized) {
        await windowManager.restore();
      }
      await windowManager.focus();
    } catch (e) {
      debugPrint('Error bringing window to front: $e');
    }
  }

  Future<void> minimizeToTray() async {
    try {
      await windowManager.hide();
    } catch (e) {
      debugPrint('Error hiding window: $e');
    }
  }

  double? _lastFixedHeight;

  /// Legacy helper retained for backward compatibility with existing tests.
  Future<void> updateContentHeight(double contentHeight) async {
    if (!Platform.isMacOS && !Platform.isWindows && !Platform.isLinux) {
      return;
    }
    if (!_isInitialized) return;

    final targetHeight = contentHeight.ceilToDouble();
    if (_lastFixedHeight != null && (targetHeight - _lastFixedHeight!).abs() < 2.0) {
      return;
    }
    _lastFixedHeight = targetHeight;

    try {
      const fixedWidth = 380.0;
      final fixedSize = Size(fixedWidth, targetHeight);
      await windowManager.setMinimumSize(fixedSize);
      await windowManager.setMaximumSize(fixedSize);
      await windowManager.setSize(fixedSize);
      await windowManager.setResizable(false);
    } catch (e) {
      debugPrint('Error updating window fixed size: $e');
    }
  }

  // TrayListener callbacks
  @override
  void onTrayIconMouseDown() async {
    try {
      final isVisible = await windowManager.isVisible();
      if (isVisible) {
        await minimizeToTray();
      } else {
        await bringToFront();
        _onShow?.call();
      }
    } catch (_) {
      bringToFront();
      _onShow?.call();
    }
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'snooze_alarm':
        _onSnooze?.call();
        break;
      case 'dismiss_alarm':
        _onDismiss?.call();
        break;
      case 'pause_1h':
        _onPauseOneHour?.call();
        break;
      case 'resume_monitoring':
        _onResumeMonitoring?.call();
        break;
      case 'toggle_expand':
        bringToFront();
        _onToggleExpand?.call();
        break;
      case 'install_update':
        bringToFront();
        _onInstallUpdate?.call();
        break;
      case 'check_updates':
        bringToFront();
        _onCheckForUpdates?.call();
        break;
      case 'show_app':
        bringToFront();
        _onShow?.call();
        break;
      case 'hide_app':
        minimizeToTray();
        break;
      case 'test_alarm':
        _onTest?.call();
        break;
      case 'toggle_theme':
        _onToggleTheme?.call();
        break;
      case 'quit_app':
        quit();
        break;
    }
  }

  @override
  void onWindowMinimize() async {
    if (Platform.isWindows) {
      await minimizeToTray();
    }
  }

  @override
  void onWindowClose() async {
    await minimizeToTray();
  }

  Future<void> quit() async {
    trayManager.removeListener(this);
    windowManager.removeListener(this);
    await windowManager.setPreventClose(false);
    _onQuit?.call();
    await windowManager.destroy();
    exit(0);
  }

  void dispose() {
    trayManager.removeListener(this);
    windowManager.removeListener(this);
  }
}
