import 'dart:async';
// Gene - Oct 24, 2026: Added dart:io for environment test detection.
import 'dart:io';
import 'package:flutter/material.dart';
import '../models/alarm_state.dart';
import '../models/battery_info.dart';
// Gene - Dec, 26, 2026: wire AlarmEngine, PowerHistoryService, AutomationService, NativePlatformService, and Quiet Hours/Profiles
import '../models/power_history.dart';
import '../models/quiet_hours_config.dart';
import '../models/rule_presets.dart';
import '../models/threshold_rule.dart';
import '../services/alarm_engine.dart';
import '../services/alarm_service.dart';
import '../services/automation_service.dart';
import '../services/battery_service.dart';
import '../services/native_platform_service.dart';
import '../services/power_history_service.dart';
import '../services/settings_service.dart';
// Gene - Oct 24, 2026: Added UpdateInfo and UpdateService imports for auto-update capabilities.
import '../models/update_info.dart';
import '../services/update_service.dart';

class BatteryAlarmController extends ChangeNotifier {
  final BatteryService? _batteryService;
  final AlarmService _alarmService;
  final SettingsService _settingsService;
  // Gene - Oct 24, 2026: Added UpdateService dependency.
  final UpdateService _updateService;
  // Gene - Dec, 26, 2026: inject native bridge, alarm state engine, history store, and automation runner
  final NativePlatformService _nativePlatform;
  final AlarmEngine _alarmEngine;
  final PowerHistoryService _historyService;
  final AutomationService _automationService;

  StreamSubscription<BatteryInfo>? _batterySubscription;
  StreamSubscription<void>? _wakeSubscription;

  /// Called when a takeover rule starts ringing.
  VoidCallback? onAlarmTriggered;

  /// Called when a ringing takeover alarm stops for any reason (dismiss,
  /// snooze, charger connected).
  VoidCallback? onAlarmEnded;

  /// Called when the user toggles compact vs expanded cockpit mode.
  ValueChanged<bool>? onWindowModeChanged;

  /// Called right after the macOS updater script spawns so the running app
  /// exits and lets the detached updater finish swapping the bundle.
  VoidCallback? onQuitForUpdate;

  BatteryInfo _batteryInfo = const BatteryInfo(
    percentage: 100,
    isCharging: true,
    source: PowerSource.ac,
  );

  List<ThresholdRule> _thresholdRules = [];
  double _volume = 1.0;
  String _defaultSound = 'siren';
  String? _customSoundPath;
  int _snoozeMinutes = 5;
  int _repeatCount = 3;
  ThemeMode _themeMode = ThemeMode.light;

  // Gene - Dec, 26, 2026: Batterie 2.0 state for Quiet Hours, menu bar style, audio warning, login item, and window mode
  QuietHoursConfig _quietHours = const QuietHoursConfig();
  MenuBarDisplayMode _menuBarDisplayMode = MenuBarDisplayMode.percentage;
  bool _criticalMuteOverride = false;
  bool _expandedWindowMode = false;
  SystemAudioState _systemAudioState = const SystemAudioState();
  LaunchAtLoginState _launchAtLoginState = const LaunchAtLoginState();
  String _appVersion = UpdateService.currentAppVersion;

  Timer? _snoozeExpiryTimer;
  Timer? _snoozeTickTimer;
  Timer? _pauseExpiryTimer;
  Timer? _audioCheckTimer;

  bool _isTesting = false;

  // Gene - Oct 24, 2026: Added state variables for application updates.
  UpdateInfo? _updateInfo;
  UpdateStatus _updateStatus = UpdateStatus.idle;
  double _downloadProgress = 0.0;
  String? _updateErrorMessage;
  bool _autoUpdateEnabled = true;
  bool _isUpdateBannerDismissed = false;
  Timer? _updateInitialTimer;
  Timer? _updateCheckTimer;
  // Gene - Nov, 24, 2026: Cancellable timer for resetting manual up-to-date banner feedback.
  Timer? _upToDateResetTimer;

  // Gene - Dec, 26, 2026: inject optional Batterie 2.0 services while keeping v1 constructor parameters intact
  // BatteryAlarmController({
  //   BatteryService? batteryService,
  //   AlarmService? alarmService,
  //   SettingsService? settingsService,
  //   UpdateService? updateService,
  //   // ignore: prefer_initializing_formals
  // })  : _batteryService = batteryService,
  //       _alarmService = alarmService ?? AlarmService(),
  //       _settingsService = settingsService ?? SettingsService(),
  //       _updateService = updateService ?? UpdateService();
  BatteryAlarmController({
    BatteryService? batteryService,
    AlarmService? alarmService,
    SettingsService? settingsService,
    UpdateService? updateService,
    NativePlatformService? nativePlatform,
    AlarmEngine? alarmEngine,
    PowerHistoryService? historyService,
    AutomationService? automationService,
    // ignore: prefer_initializing_formals
  })  : _batteryService = batteryService,
        _nativePlatform = nativePlatform ?? NativePlatformService(),
        _alarmService = alarmService ??
            AlarmService(nativePlatform: nativePlatform ?? NativePlatformService()),
        _settingsService = settingsService ?? SettingsService(),
        _updateService = updateService ??
            UpdateService(nativePlatform: nativePlatform ?? NativePlatformService()),
        _alarmEngine = alarmEngine ?? AlarmEngine(),
        _historyService = historyService ?? PowerHistoryService(),
        _automationService = automationService ?? AutomationService();

  BatteryInfo get batteryInfo => _batteryInfo;
  AlarmState get alarmState => _alarmEngine.state;
  List<ThresholdRule> get thresholdRules => List.unmodifiable(_thresholdRules);
  double get volume => _volume;
  String get defaultSound => _defaultSound;
  String? get customSoundPath => _customSoundPath;
  int get snoozeMinutes => _snoozeMinutes;
  int get repeatCount => _repeatCount;
  bool get isTesting => _isTesting;
  ThemeMode get themeMode => _themeMode;

  // Gene - Dec, 26, 2026: getters for Batterie 2.0 telemetry, insights, Quiet Hours, Meeting Mode, and system state
  QuietHoursConfig get quietHours => _quietHours;
  PauseState get pauseState => _alarmEngine.pauseState;
  bool get isPaused => _alarmEngine.isPausedNow();
  MenuBarDisplayMode get menuBarDisplayMode => _menuBarDisplayMode;
  bool get criticalMuteOverride => _criticalMuteOverride;
  bool get expandedWindowMode => _expandedWindowMode;
  SystemAudioState get systemAudioState => _systemAudioState;
  LaunchAtLoginState get launchAtLoginState => _launchAtLoginState;
  String get appVersion => _appVersion;
  bool get isStoreBuild => _updateService.isStoreBuild;
  List<PowerSample> get powerSamples => _historyService.samples;
  List<AlarmLogEntry> get activityEvents => _historyService.events;
  SessionInsights get sessionInsights => _historyService.computeSessionInsights();
  Duration? get snoozeRemaining => alarmState.remainingSnooze(DateTime.now());

  String? get nextTriggerSummary {
    if (!_batteryInfo.hasBattery) return null;
    if (_batteryInfo.isDischarging) {
      final lowRules = _thresholdRules
          .where((r) =>
              r.isEnabled &&
              r.type == ThresholdType.lowBattery &&
              r.percentage < _batteryInfo.percentage)
          .toList()
        ..sort((a, b) => b.percentage.compareTo(a.percentage));
      if (lowRules.isEmpty) return null;
      final next = lowRules.first;
      return 'Next alert: ${next.label} at ${next.percentage}%';
    }
    final highRules = _thresholdRules
        .where((r) =>
            r.isEnabled &&
            r.type == ThresholdType.highBattery &&
            r.percentage > _batteryInfo.percentage)
        .toList()
      ..sort((a, b) => a.percentage.compareTo(b.percentage));
    if (highRules.isEmpty) return null;
    final next = highRules.first;
    return 'Next charge alert: ${next.label} at ${next.percentage}%';
  }

  // Gene - Oct 24, 2026: Getters for update state.
  UpdateInfo? get updateInfo => _updateInfo;
  UpdateStatus get updateStatus => _updateStatus;
  double get downloadProgress => _downloadProgress;
  String? get updateErrorMessage => _updateErrorMessage;
  bool get autoUpdateEnabled => _autoUpdateEnabled;
  bool get isUpdateBannerDismissed => _isUpdateBannerDismissed;
  bool get hasUpdateAvailable =>
      _updateInfo != null && !_isUpdateBannerDismissed;
  // Gene - Nov, 24, 2026: Unified visibility getter for UpdateBanner across all active banner states.
  bool get showUpdateBanner =>
      hasUpdateAvailable ||
      _updateStatus == UpdateStatus.downloading ||
      _updateStatus == UpdateStatus.installing ||
      _updateStatus == UpdateStatus.error ||
      _updateStatus == UpdateStatus.upToDate;

  // Gene - Oct 24, 2026: Extended init with optional scheduleUpdateChecks parameter. Preserved previous init signature below.
  // Future<void> init() async {
  Future<void> init({bool scheduleUpdateChecks = true}) async {
    _thresholdRules = await _settingsService.loadThresholds();
    _volume = await _settingsService.loadVolume();
    _defaultSound = await _settingsService.loadDefaultSound();
    _customSoundPath = await _settingsService.loadCustomSoundPath();

    if (_customSoundPath != null && _customSoundPath!.isNotEmpty) {
      final safePath = await SettingsService.copyCustomSoundFile(_customSoundPath!);
      if (safePath != _customSoundPath) {
        _customSoundPath = safePath;
        await _settingsService.saveCustomSoundPath(safePath);
      }
    }
    bool thresholdsUpdated = false;
    for (int i = 0; i < _thresholdRules.length; i++) {
      final rule = _thresholdRules[i];
      if (rule.customSoundPath != null && rule.customSoundPath!.isNotEmpty) {
        final safePath = await SettingsService.copyCustomSoundFile(rule.customSoundPath!);
        if (safePath != rule.customSoundPath) {
          _thresholdRules[i] = rule.copyWith(customSoundPath: safePath);
          thresholdsUpdated = true;
        }
      }
    }
    if (thresholdsUpdated) {
      await _settingsService.saveThresholds(_thresholdRules);
    }

    _snoozeMinutes = await _settingsService.loadSnoozeMinutes();
    _repeatCount = await _settingsService.loadRepeatCount();
    _themeMode = await _settingsService.loadThemeMode();
    _autoUpdateEnabled = await _settingsService.loadAutoUpdateEnabled();
    // Gene - Dec, 26, 2026: load Batterie 2.0 preferences, power history, and native desktop metadata
    _quietHours = await _settingsService.loadQuietHours();
    _menuBarDisplayMode = await _settingsService.loadMenuBarDisplayMode();
    _criticalMuteOverride = await _settingsService.loadCriticalMuteOverride();
    _expandedWindowMode = await _settingsService.loadExpandedWindowMode();

    await _historyService.load();

    final isTestEnv = Platform.environment.containsKey('FLUTTER_TEST');
    if (!isTestEnv) {
      _appVersion = await _updateService.resolveCurrentVersion();
      _launchAtLoginState = await _nativePlatform.getLaunchAtLogin();
      _systemAudioState = await _nativePlatform.getSystemAudioState();
      _audioCheckTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        refreshSystemAudioState();
      });
    }

    if (scheduleUpdateChecks && !isTestEnv) {
      _updateInitialTimer = Timer(const Duration(seconds: 3), () {
        checkForUpdates();
      });
      _updateCheckTimer = Timer.periodic(const Duration(hours: 6), (_) {
        checkForUpdates();
      });
    }

    if (_batteryService != null) {
      _batteryInfo = _batteryService.currentInfo;
      _batterySubscription = _batteryService.onBatteryChanged.listen((info) {
        evaluateBattery(info);
      });
      _wakeSubscription = _batteryService.onSystemWake.listen((_) {
        refreshSystemAudioState();
        evaluateBattery(_batteryInfo);
      });
      evaluateBattery(_batteryInfo);
    }
    notifyListeners();
  }

  Future<void> refreshSystemAudioState() async {
    final next = await _nativePlatform.getSystemAudioState();
    if (next.supported != _systemAudioState.supported ||
        next.isMuted != _systemAudioState.isMuted ||
        (next.volume - _systemAudioState.volume).abs() > 0.02) {
      _systemAudioState = next;
      notifyListeners();
    }
  }

  // Gene - Dec, 26, 2026: delegate evaluation to AlarmEngine, log history/events, and run per-rule automation hooks
  void evaluateBattery(BatteryInfo info) {
    final wasRinging = _alarmEngine.state.isRinging;
    _batteryInfo = info;
    _historyService.recordSample(info);

    final evaluation = _alarmEngine.evaluate(
      info: info,
      rules: _thresholdRules,
      quietHours: _quietHours,
    );

    if (evaluation.pauseCleared) {
      _pauseExpiryTimer?.cancel();
      _pauseExpiryTimer = null;
    }

    if (evaluation.pausedSkippedRule != null) {
      _historyService.recordEvent(
        type: AlarmLogType.pausedSkipped,
        ruleLabel: evaluation.pausedSkippedRule!.label,
        percentage: info.percentage,
        detail: 'Suppressed while Meeting Mode pause was active',
      );
    }

    switch (evaluation.action) {
      case AlarmAction.stop:
        _cancelSnoozeTimers();
        _alarmService.stopAlarm();
        if (evaluation.autoDisarmedRule != null) {
          _automationService.resetEpisode(evaluation.autoDisarmedRule!.id);
          _historyService.recordEvent(
            type: AlarmLogType.autoDisarmed,
            ruleLabel: evaluation.autoDisarmedRule!.label,
            percentage: info.percentage,
            detail: _autoDisarmDetail(evaluation.autoDisarmedRule!, info),
          );
        }
        if (wasRinging) {
          onAlarmEnded?.call();
        }
        break;

      case AlarmAction.startTakeover:
        _cancelSnoozeTimers();
        final rule = evaluation.triggeredRule!;
        _startAudioForRule(rule, isTakeover: true);
        _postOsNotification(rule, info, critical: true);
        _runAutomation(rule, info);
        _historyService.recordEvent(
          type: AlarmLogType.triggered,
          ruleLabel: rule.label,
          percentage: info.percentage,
          detail: 'Full alarm at ${rule.formattedThreshold}',
        );
        onAlarmTriggered?.call();
        break;

      case AlarmAction.startGentle:
        _cancelSnoozeTimers();
        final rule = evaluation.triggeredRule!;
        _startAudioForRule(rule, isTakeover: false);
        _postOsNotification(rule, info, critical: false);
        _runAutomation(rule, info);
        _historyService.recordEvent(
          type: AlarmLogType.gentleAlert,
          ruleLabel: rule.label,
          percentage: info.percentage,
          detail: 'Gentle alert at ${rule.formattedThreshold}',
        );
        if (wasRinging) {
          onAlarmEnded?.call();
        }
        break;

      case AlarmAction.startVisualOnly:
        _cancelSnoozeTimers();
        final rule = evaluation.triggeredRule!;
        _alarmService.stopAlarm();
        _postOsNotification(rule, info, critical: false);
        _runAutomation(rule, info);
        _historyService.recordEvent(
          type: AlarmLogType.gentleAlert,
          ruleLabel: rule.label,
          percentage: info.percentage,
          detail: 'Visual alert at ${rule.formattedThreshold}',
        );
        if (wasRinging) {
          onAlarmEnded?.call();
        }
        break;

      case AlarmAction.none:
        break;
    }

    notifyListeners();
  }

  String _autoDisarmDetail(ThresholdRule rule, BatteryInfo info) {
    if (!info.hasBattery) return 'No battery detected';
    switch (rule.type) {
      case ThresholdType.lowBattery:
        return 'Charger connected';
      case ThresholdType.highBattery:
        return 'Charger unplugged';
      case ThresholdType.highTemperature:
        return 'Temperature cooled down';
    }
  }

  void _startAudioForRule(ThresholdRule rule, {required bool isTakeover}) {
    final sound = rule.soundType.isNotEmpty ? rule.soundType : _defaultSound;
    final customPath =
        sound == 'custom' ? (rule.customSoundPath ?? _customSoundPath) : null;
    final effectiveRepeat = isTakeover ? _repeatCount : 1;

    _alarmService.startAlarm(
      soundType: sound,
      customPath: customPath,
      volume: _volume,
      repeatCount: effectiveRepeat,
      escalateVolume: rule.escalateVolume,
      overrideSystemMute: isTakeover && _criticalMuteOverride,
      onComplete: () {
        if (_alarmEngine.state.isRinging) {
          dismiss();
        }
      },
    );
  }

  void _postOsNotification(
    ThresholdRule rule,
    BatteryInfo info, {
    required bool critical,
  }) {
    final title = switch (rule.type) {
      ThresholdType.lowBattery => '${rule.label} (${info.percentage}%)',
      ThresholdType.highBattery => '${rule.label} (${info.percentage}%)',
      ThresholdType.highTemperature =>
        '${rule.label} (${info.temperatureCelsius?.toStringAsFixed(1) ?? rule.percentage}°C)',
    };
    final body = switch (rule.type) {
      ThresholdType.lowBattery =>
        'Battery dropped to ${info.percentage}%. Plug in your charger.',
      ThresholdType.highBattery =>
        'Battery reached ${info.percentage}%. Unplug to protect battery longevity.',
      ThresholdType.highTemperature =>
        'Battery temperature reached ${info.temperatureCelsius?.toStringAsFixed(1) ?? rule.percentage}°C.',
    };
    _nativePlatform.showNativeNotification(
      id: 'batterie_${rule.id}',
      title: title,
      body: body,
      critical: critical,
    );
  }

  void _runAutomation(ThresholdRule rule, BatteryInfo info) {
    if (!rule.hasAutomation) return;
    _automationService
        .executeForRule(
          rule: rule,
          info: info,
          allowShellCommands: !isStoreBuild,
        )
        .then((res) {
      if (res == null) return;
      _historyService.recordEvent(
        type: res.ok ? AlarmLogType.automationOk : AlarmLogType.automationError,
        ruleLabel: rule.label,
        percentage: info.percentage,
        detail: res.summary,
      );
      notifyListeners();
    });
  }

  void snooze({int? minutes}) {
    if (!_alarmEngine.state.isActive) return;

    final wasRinging = _alarmEngine.state.isRinging;
    final rule = _alarmEngine.state.triggeredRule;
    final durationMinutes = minutes ?? _snoozeMinutes;

    _alarmService.stopAlarm();
    _alarmEngine.snooze(durationMinutes);
    _startSnoozeTimers(Duration(minutes: durationMinutes));

    if (rule != null) {
      _historyService.recordEvent(
        type: AlarmLogType.snoozed,
        ruleLabel: rule.label,
        percentage: _batteryInfo.percentage,
        detail: 'Snoozed for $durationMinutes min',
      );
    }

    if (wasRinging) onAlarmEnded?.call();
    notifyListeners();
  }

  void _startSnoozeTimers(Duration duration) {
    _cancelSnoozeTimers();
    _snoozeExpiryTimer = Timer(duration, () {
      _cancelSnoozeTimers();
      evaluateBattery(_batteryInfo);
    });
    _snoozeTickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_alarmEngine.state.isSnoozed) {
        _cancelSnoozeTimers();
        return;
      }
      notifyListeners();
    });
  }

  void _cancelSnoozeTimers() {
    _snoozeExpiryTimer?.cancel();
    _snoozeExpiryTimer = null;
    _snoozeTickTimer?.cancel();
    _snoozeTickTimer = null;
  }

  void dismiss() {
    final wasRinging = _alarmEngine.state.isRinging;
    final rule = _alarmEngine.state.triggeredRule;
    _cancelSnoozeTimers();
    _alarmService.stopAlarm();
    _alarmEngine.dismiss();
    if (rule != null) {
      _automationService.resetEpisode(rule.id);
      _historyService.recordEvent(
        type: AlarmLogType.dismissed,
        ruleLabel: rule.label,
        percentage: _batteryInfo.percentage,
        detail: 'Dismissed at ${_batteryInfo.percentage}%',
      );
    }
    if (wasRinging) onAlarmEnded?.call();
    notifyListeners();
  }

  // Gene - Dec, 26, 2026: Meeting Mode pause/resume controls
  void pauseFor(Duration duration) {
    final wasRinging = _alarmEngine.state.isRinging;
    _pauseExpiryTimer?.cancel();
    _alarmService.stopAlarm();
    _cancelSnoozeTimers();
    final until = DateTime.now().add(duration);
    _alarmEngine.setPauseState(PauseState(pausedUntil: until));
    if (wasRinging) {
      _alarmEngine.dismiss();
      onAlarmEnded?.call();
    }
    _pauseExpiryTimer = Timer(duration, () {
      _pauseExpiryTimer = null;
      evaluateBattery(_batteryInfo);
    });
    notifyListeners();
  }

  void pauseUntilUnplugged() {
    final wasRinging = _alarmEngine.state.isRinging;
    _pauseExpiryTimer?.cancel();
    _pauseExpiryTimer = null;
    _alarmService.stopAlarm();
    _cancelSnoozeTimers();
    _alarmEngine.setPauseState(const PauseState(pauseUntilUnplugged: true));
    if (wasRinging) {
      _alarmEngine.dismiss();
      onAlarmEnded?.call();
    }
    notifyListeners();
  }

  void resumeMonitoring() {
    _pauseExpiryTimer?.cancel();
    _pauseExpiryTimer = null;
    _alarmEngine.clearPause();
    evaluateBattery(_batteryInfo);
    notifyListeners();
  }

  /// Plays [soundType] (or [customPath]) briefly so the user can audition a
  /// sound while editing a threshold.
  Future<void> previewSound({
    required String soundType,
    String? customPath,
    Duration duration = const Duration(seconds: 2),
  }) async {
    if (alarmState.isRinging) return;
    await _alarmService.testAlarm(
      soundType: soundType,
      customPath: soundType == 'custom' ? customPath : null,
      volume: _volume,
      duration: duration,
    );
  }

  Future<void> testAlarm({Duration duration = const Duration(seconds: 3)}) async {
    _isTesting = true;
    notifyListeners();

    await _alarmService.testAlarm(
      soundType: _defaultSound,
      customPath: _defaultSound == 'custom' ? _customSoundPath : null,
      volume: _volume,
      duration: duration,
      onComplete: () {
        _isTesting = false;
        notifyListeners();
      },
    );
  }

  Future<void> addThreshold(
    int percentage,
    String label, {
    String? soundType,
    String? customSoundPath,
    ThresholdType type = ThresholdType.lowBattery,
    AlarmUrgency? urgency,
    bool escalateVolume = false,
    String? webhookUrl,
    String? shellCommand,
  }) async {
    final sound = soundType ?? _defaultSound;
    final clampedVal = switch (type) {
      ThresholdType.lowBattery => percentage.clamp(1, 99),
      ThresholdType.highBattery => percentage.clamp(50, 100),
      ThresholdType.highTemperature => percentage.clamp(30, 65),
    };
    final defaultUrgency =
        type == ThresholdType.highBattery ? AlarmUrgency.gentle : AlarmUrgency.takeover;
    final unit = type == ThresholdType.highTemperature ? '°C' : '%';
    final newRule = ThresholdRule(
      id: 'rule_${DateTime.now().millisecondsSinceEpoch}_${_thresholdRules.length}',
      percentage: clampedVal,
      label: label.trim().isEmpty ? '$clampedVal$unit Alert' : label.trim(),
      isEnabled: true,
      soundType: sound,
      customSoundPath:
          sound == 'custom' ? (customSoundPath ?? _customSoundPath) : null,
      type: type,
      urgency: urgency ?? defaultUrgency,
      escalateVolume: escalateVolume,
      webhookUrl: (webhookUrl?.trim().isEmpty ?? true) ? null : webhookUrl!.trim(),
      shellCommand:
          (shellCommand?.trim().isEmpty ?? true) ? null : shellCommand!.trim(),
    );
    _thresholdRules.add(newRule);
    _sortThresholds();
    await _settingsService.saveThresholds(_thresholdRules);
    evaluateBattery(_batteryInfo);
    notifyListeners();
  }

  Future<void> updateThreshold(ThresholdRule rule) async {
    final index = _thresholdRules.indexWhere((r) => r.id == rule.id);
    if (index != -1) {
      _thresholdRules[index] = rule;
      _sortThresholds();
      await _settingsService.saveThresholds(_thresholdRules);
      evaluateBattery(_batteryInfo);
      notifyListeners();
    }
  }

  Future<void> removeThreshold(String id) async {
    _thresholdRules.removeWhere((r) => r.id == id);
    _automationService.resetEpisode(id);
    await _settingsService.saveThresholds(_thresholdRules);
    evaluateBattery(_batteryInfo);
    notifyListeners();
  }

  Future<void> applyProfile(RuleProfile profile) async {
    _thresholdRules = List.from(profile.rules);
    _sortThresholds();
    _automationService.resetAllEpisodes();
    await _settingsService.saveThresholds(_thresholdRules);
    evaluateBattery(_batteryInfo);
    notifyListeners();
  }

  void _sortThresholds() {
    _thresholdRules.sort((a, b) {
      final typeCmp = a.type.index.compareTo(b.type.index);
      if (typeCmp != 0) return typeCmp;
      return b.percentage.compareTo(a.percentage);
    });
  }

  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0);
    await _settingsService.saveVolume(_volume);
    await _alarmService.setVolume(_volume);
    notifyListeners();
  }

  Future<void> setDefaultSound(String sound) async {
    _defaultSound = sound;
    await _settingsService.saveDefaultSound(sound);
    notifyListeners();
  }

  Future<void> setCustomSoundPath(String? path) async {
    String? safePath = path;
    if (path != null && path.isNotEmpty) {
      safePath = await SettingsService.copyCustomSoundFile(path);
    }
    _customSoundPath = safePath;
    await _settingsService.saveCustomSoundPath(safePath);
    notifyListeners();
  }

  Future<void> setSnoozeMinutes(int minutes) async {
    _snoozeMinutes = minutes;
    await _settingsService.saveSnoozeMinutes(minutes);
    notifyListeners();
  }

  Future<void> setRepeatCount(int count) async {
    _repeatCount = count;
    await _settingsService.saveRepeatCount(count);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    await _settingsService.saveThemeMode(mode);
    notifyListeners();
  }

  Future<void> toggleThemeMode({Brightness? currentBrightness}) async {
    final effectiveBrightness = currentBrightness ??
        (_themeMode == ThemeMode.dark ? Brightness.dark : Brightness.light);
    final nextMode = effectiveBrightness == Brightness.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    await setThemeMode(nextMode);
  }

  Future<void> setQuietHours(QuietHoursConfig config) async {
    _quietHours = config;
    await _settingsService.saveQuietHours(config);
    evaluateBattery(_batteryInfo);
    notifyListeners();
  }

  Future<void> setMenuBarDisplayMode(MenuBarDisplayMode mode) async {
    if (_menuBarDisplayMode == mode) return;
    _menuBarDisplayMode = mode;
    await _settingsService.saveMenuBarDisplayMode(mode);
    notifyListeners();
  }

  Future<void> setCriticalMuteOverride(bool enabled) async {
    if (_criticalMuteOverride == enabled) return;
    _criticalMuteOverride = enabled;
    await _settingsService.saveCriticalMuteOverride(enabled);
    notifyListeners();
  }

  Future<void> setExpandedWindowMode(bool expanded) async {
    if (_expandedWindowMode == expanded) return;
    _expandedWindowMode = expanded;
    await _settingsService.saveExpandedWindowMode(expanded);
    onWindowModeChanged?.call(expanded);
    notifyListeners();
  }

  Future<void> setLaunchAtLogin(bool enabled) async {
    _launchAtLoginState = await _nativePlatform.setLaunchAtLogin(enabled);
    notifyListeners();
  }

  String exportSettingsJson() {
    return SettingsService.exportSettingsJson(
      thresholds: _thresholdRules,
      volume: _volume,
      defaultSound: _defaultSound,
      snoozeMinutes: _snoozeMinutes,
      repeatCount: _repeatCount,
      themeMode: _themeMode,
      quietHours: _quietHours,
      menuBarDisplayMode: _menuBarDisplayMode,
      criticalMuteOverride: _criticalMuteOverride,
    );
  }

  Future<void> importSettingsJson(String rawJson) async {
    final imported = SettingsService.parseImportedSettings(rawJson);
    _thresholdRules = List.from(imported.thresholds);
    _sortThresholds();
    _volume = imported.volume;
    _defaultSound = imported.defaultSound;
    _snoozeMinutes = imported.snoozeMinutes;
    _repeatCount = imported.repeatCount;
    _themeMode = imported.themeMode;
    _quietHours = imported.quietHours;
    _menuBarDisplayMode = imported.menuBarDisplayMode;
    _criticalMuteOverride = imported.criticalMuteOverride;

    await _settingsService.saveThresholds(_thresholdRules);
    await _settingsService.saveVolume(_volume);
    await _settingsService.saveDefaultSound(_defaultSound);
    await _settingsService.saveSnoozeMinutes(_snoozeMinutes);
    await _settingsService.saveRepeatCount(_repeatCount);
    await _settingsService.saveThemeMode(_themeMode);
    await _settingsService.saveQuietHours(_quietHours);
    await _settingsService.saveMenuBarDisplayMode(_menuBarDisplayMode);
    await _settingsService.saveCriticalMuteOverride(_criticalMuteOverride);

    evaluateBattery(_batteryInfo);
    notifyListeners();
  }

  Future<void> clearActivityLog() async {
    await _historyService.clearEvents();
    notifyListeners();
  }

  Future<void> clearPowerHistory() async {
    await _historyService.clearAll();
    notifyListeners();
  }

  Future<void> flushHistory() async {
    await _historyService.flush();
  }

  @visibleForTesting
  void setSimulatedSnoozeExpired() {
    _alarmEngine.simulateSnoozeExpired();
  }

  Future<void> checkForUpdates({bool manual = false}) async {
    if (_updateStatus == UpdateStatus.downloading ||
        _updateStatus == UpdateStatus.installing) {
      return;
    }

    _upToDateResetTimer?.cancel();
    _upToDateResetTimer = null;

    _updateStatus = UpdateStatus.checking;
    _updateErrorMessage = null;
    notifyListeners();

    try {
      final update = await _updateService.checkForUpdates(throwOnError: manual);
      if (update != null) {
        _updateInfo = update;
        _updateStatus = UpdateStatus.available;
        _isUpdateBannerDismissed = false;
        notifyListeners();

        // Never self-update Microsoft Store MSIX builds; Store handles updates.
        if (_autoUpdateEnabled && !update.isStoreBuild && !alarmState.isRinging) {
          await installUpdate();
        }
      } else if (manual) {
        _updateStatus = UpdateStatus.upToDate;
        _isUpdateBannerDismissed = false;
        notifyListeners();

        // Reset status to idle after brief up-to-date feedback
        _upToDateResetTimer = Timer(const Duration(seconds: 4), () {
          if (_updateStatus == UpdateStatus.upToDate) {
            _updateStatus = UpdateStatus.idle;
            notifyListeners();
          }
        });
      } else {
        // Background checks stay quiet when already up to date.
        _updateStatus = UpdateStatus.idle;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Update check error: $e');
      if (manual) {
        _updateStatus = UpdateStatus.error;
        _updateErrorMessage =
            'Unable to check for updates. Please check your connection and try again.';
        _isUpdateBannerDismissed = false;
      } else {
        _updateStatus = UpdateStatus.idle;
      }
      notifyListeners();
    }
  }

  Future<void> installUpdate() async {
    final update = _updateInfo;
    if (update == null) return;
    if (_updateStatus == UpdateStatus.downloading ||
        _updateStatus == UpdateStatus.installing) {
      return;
    }

    // Do not interrupt while an alarm is ringing
    if (alarmState.isRinging) {
      debugPrint('Update paused: alarm is actively ringing.');
      return;
    }

    if (update.isStoreBuild) {
      final opened = await _updateService.openMicrosoftStoreUpdates();
      if (!opened) {
        _updateStatus = UpdateStatus.error;
        _updateErrorMessage =
            'Could not open Microsoft Store. Please check for updates in the Microsoft Store app.';
        notifyListeners();
      }
      return;
    }

    _updateStatus = UpdateStatus.downloading;
    _downloadProgress = 0.0;
    _updateErrorMessage = null;
    notifyListeners();

    try {
      final downloadedFile = await _updateService.downloadReleaseAsset(
        update,
        onProgress: (progress) {
          _downloadProgress = progress;
          notifyListeners();
        },
      );

      _updateStatus = UpdateStatus.installing;
      notifyListeners();

      final success = await _updateService.installUpdate(downloadedFile);
      if (!success) {
        _updateStatus = UpdateStatus.error;
        _updateErrorMessage = 'Failed to apply update.';
        notifyListeners();
      } else {
        // Gene - Dec, 26, 2026: exit running macOS process once detached swap script starts so update finishes cleanly
        await _historyService.flush();
        if (!downloadedFile.path.toLowerCase().endsWith('.dmg')) {
          onQuitForUpdate?.call();
        }
      }
    } catch (e) {
      _updateStatus = UpdateStatus.error;
      _updateErrorMessage = 'Download failed: $e';
      notifyListeners();
    }
  }

  // Gene - Nov, 24, 2026: Retry update check when check failed (_updateInfo == null), otherwise install/open Store.
  Future<void> retryOrInstallUpdate() async {
    if (_updateStatus == UpdateStatus.error && _updateInfo == null) {
      await checkForUpdates(manual: true);
      return;
    }
    await installUpdate();
  }

  void dismissUpdateBanner() {
    _upToDateResetTimer?.cancel();
    _upToDateResetTimer = null;
    _isUpdateBannerDismissed = true;
    if (_updateStatus == UpdateStatus.upToDate ||
        _updateStatus == UpdateStatus.error) {
      _updateStatus = UpdateStatus.idle;
      _updateErrorMessage = null;
    }
    notifyListeners();
  }

  Future<void> setAutoUpdateEnabled(bool enabled) async {
    if (_autoUpdateEnabled == enabled) return;
    _autoUpdateEnabled = enabled;
    await _settingsService.saveAutoUpdateEnabled(enabled);
    notifyListeners();

    if (enabled &&
        _updateInfo != null &&
        !_updateInfo!.isStoreBuild &&
        !alarmState.isRinging) {
      await installUpdate();
    }
  }

  @override
  void dispose() {
    _updateInitialTimer?.cancel();
    _updateCheckTimer?.cancel();
    _upToDateResetTimer?.cancel();
    _cancelSnoozeTimers();
    _pauseExpiryTimer?.cancel();
    _audioCheckTimer?.cancel();
    _batterySubscription?.cancel();
    _wakeSubscription?.cancel();
    _historyService.dispose();
    _alarmService.dispose();
    super.dispose();
  }
}
