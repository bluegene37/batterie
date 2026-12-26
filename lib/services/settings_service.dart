import 'dart:convert';
// Gene - Oct, 07, 2026: Added dart:io, flutter/foundation, and path_provider for persisting custom sound files inside sandbox
// import 'package:flutter/material.dart' show ThemeMode;
// import 'package:shared_preferences/shared_preferences.dart';
// import '../models/threshold_rule.dart';
// Gene - Oct 16, 2026: Commented out unnecessary dart:typed_data import as Uint8List is exported by package:flutter/foundation.dart
// import 'dart:typed_data';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Gene - Dec, 26, 2026: persist Quiet Hours, menu bar mode, mute override, window mode, and safe JSON import/export
import '../models/quiet_hours_config.dart';
import '../models/threshold_rule.dart';

class ImportedSettings {
  final List<ThresholdRule> thresholds;
  final double volume;
  final String defaultSound;
  final int snoozeMinutes;
  final int repeatCount;
  final ThemeMode themeMode;
  final QuietHoursConfig quietHours;
  final MenuBarDisplayMode menuBarDisplayMode;
  final bool criticalMuteOverride;

  const ImportedSettings({
    required this.thresholds,
    required this.volume,
    required this.defaultSound,
    required this.snoozeMinutes,
    required this.repeatCount,
    required this.themeMode,
    required this.quietHours,
    required this.menuBarDisplayMode,
    required this.criticalMuteOverride,
  });
}

class SettingsService {
  static const String _keyThresholds = 'threshold_rules';
  static const String _keyVolume = 'alarm_volume';
  static const String _keyDefaultSound = 'alarm_default_sound';
  static const String _keySnoozeMinutes = 'alarm_snooze_minutes';
  static const String _keyRepeatCount = 'alarm_repeat_count';
  static const String _keyCustomSoundPath = 'alarm_custom_sound_path';
  static const String _keyThemeMode = 'app_theme_mode';
  // Gene - Oct 24, 2026: Added persistence key for auto-update enabled toggle.
  static const String _keyAutoUpdate = 'app_auto_update_enabled';
  // Gene - Dec, 26, 2026: added keys for Batterie 2.0 preferences
  static const String _keyQuietHours = 'app_quiet_hours';
  static const String _keyMenuBarMode = 'app_menu_bar_mode';
  static const String _keyCriticalMuteOverride = 'alarm_critical_mute_override';
  static const String _keyExpandedWindow = 'app_expanded_window_mode';

  static const List<ThresholdRule> defaultThresholds = [
    ThresholdRule(
      id: 'default-warning',
      percentage: 20,
      label: 'Warning',
      isEnabled: true,
      soundType: 'siren',
    ),
    ThresholdRule(
      id: 'default-critical',
      percentage: 10,
      label: 'Critical Alert',
      isEnabled: true,
      soundType: 'siren',
    ),
  ];

  Future<List<ThresholdRule>> loadThresholds() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = prefs.getStringList(_keyThresholds);
    if (jsonList == null || jsonList.isEmpty) {
      return List.from(defaultThresholds);
    }

    try {
      return jsonList.map((item) {
        final decoded = jsonDecode(item) as Map<String, dynamic>;
        return ThresholdRule.fromJson(decoded);
      }).toList();
    } catch (_) {
      return List.from(defaultThresholds);
    }
  }

  Future<void> saveThresholds(List<ThresholdRule> rules) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = rules.map((r) => jsonEncode(r.toJson())).toList();
    await prefs.setStringList(_keyThresholds, jsonList);
  }

  Future<double> loadVolume() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_keyVolume) ?? 1.0;
  }

  Future<void> saveVolume(double volume) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyVolume, volume.clamp(0.0, 1.0));
  }

  Future<String> loadDefaultSound() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyDefaultSound) ?? 'siren';
  }

  Future<void> saveDefaultSound(String sound) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDefaultSound, sound);
  }

  Future<String?> loadCustomSoundPath() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(_keyCustomSoundPath);
    return (path == null || path.isEmpty) ? null : path;
  }

  Future<void> saveCustomSoundPath(String? path) async {
    final prefs = await SharedPreferences.getInstance();
    if (path == null || path.isEmpty) {
      await prefs.remove(_keyCustomSoundPath);
    } else {
      await prefs.setString(_keyCustomSoundPath, path);
    }
  }

  // Gene - Oct 16, 2026: Enhanced copyCustomSoundFile to check if already inside custom_sounds, fallback to existing container copies, and added copyCustomSoundBytes. Preserved previous copyCustomSoundFile below.
  // // Gene - Oct, 07, 2026: Copies user-selected audio file into application support directory inside the App Sandbox container so it can be reliably played by AVPlayer across sessions
  // static Future<String> copyCustomSoundFile(String sourcePath) async {
  //   try {
  //     final sourceFile = File(sourcePath);
  //     if (!sourceFile.existsSync()) return sourcePath;
  //     final dir = await getApplicationSupportDirectory();
  //     final soundDir = Directory('${dir.path}/custom_sounds');
  //     if (!soundDir.existsSync()) {
  //       await soundDir.create(recursive: true);
  //     }
  //     final fileName = sourcePath.split(RegExp(r'[\\/]')).last;
  //     final destFile = File('${soundDir.path}/$fileName');
  //     if (sourceFile.path == destFile.path) {
  //       return destFile.path;
  //     }
  //     final bytes = await sourceFile.readAsBytes();
  //     await destFile.writeAsBytes(bytes);
  //     return destFile.path;
  //   } catch (e) {
  //     debugPrint('Could not copy custom sound file to app storage: $e');
  //     return sourcePath;
  //   }
  // }
  static Future<String> copyCustomSoundBytes(String fileName, Uint8List bytes) async {
    try {
      final dir = await getApplicationSupportDirectory();
      final soundDir = Directory('${dir.path}/custom_sounds');
      if (!soundDir.existsSync()) {
        await soundDir.create(recursive: true);
      }
      final cleanName = fileName.split(RegExp(r'[\\/]')).last;
      final destFile = File('${soundDir.path}/$cleanName');
      await destFile.writeAsBytes(bytes);
      return destFile.path;
    } catch (e) {
      debugPrint('Could not save custom sound bytes to app storage: $e');
      return fileName;
    }
  }

  // Gene - Oct 16, 2026: Check if container copy already exists before reading external file to avoid sandbox permission errors. Preserved previous logic below.
  // static Future<String> copyCustomSoundFile(String sourcePath) async {
  //   try {
  //     final dir = await getApplicationSupportDirectory();
  //     final soundDir = Directory('${dir.path}/custom_sounds');
  //     final fileName = sourcePath.split(RegExp(r'[\\/]')).last;
  //     final destFile = File('${soundDir.path}/$fileName');
  //
  //     // If already stored inside container, return directly
  //     if (sourcePath == destFile.path || sourcePath.contains('/custom_sounds/')) {
  //       return destFile.path;
  //     }
  //
  //     final sourceFile = File(sourcePath);
  //     if (!sourceFile.existsSync()) {
  //       // If external file path is no longer accessible but already copied in container, use container copy
  //       if (destFile.existsSync()) {
  //         return destFile.path;
  //       }
  //       return sourcePath;
  //     }
  static Future<String> copyCustomSoundFile(String sourcePath) async {
    try {
      final dir = await getApplicationSupportDirectory();
      final soundDir = Directory('${dir.path}/custom_sounds');
      final fileName = sourcePath.split(RegExp(r'[\\/]')).last;
      final destFile = File('${soundDir.path}/$fileName');

      // If already stored inside container or copy already exists, return directly without touching external storage
      if (sourcePath == destFile.path || sourcePath.contains('/custom_sounds/') || destFile.existsSync()) {
        return destFile.path;
      }

      final sourceFile = File(sourcePath);
      if (!sourceFile.existsSync()) {
        return sourcePath;
      }

      if (!soundDir.existsSync()) {
        await soundDir.create(recursive: true);
      }

      final bytes = await sourceFile.readAsBytes();
      await destFile.writeAsBytes(bytes);
      return destFile.path;
    } catch (e) {
      debugPrint('Could not copy custom sound file to app storage: $e');
      // If reading external file failed due to sandbox permissions, check if a container copy exists
      try {
        final dir = await getApplicationSupportDirectory();
        final fileName = sourcePath.split(RegExp(r'[\\/]')).last;
        final destFile = File('${dir.path}/custom_sounds/$fileName');
        if (destFile.existsSync()) {
          return destFile.path;
        }
      } catch (_) {}
      return sourcePath;
    }
  }

  Future<int> loadSnoozeMinutes() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keySnoozeMinutes) ?? 5;
  }

  Future<void> saveSnoozeMinutes(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keySnoozeMinutes, minutes);
  }

  Future<int> loadRepeatCount() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyRepeatCount) ?? 3;
  }

  Future<void> saveRepeatCount(int count) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyRepeatCount, count);
  }

  Future<ThemeMode> loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final modeStr = prefs.getString(_keyThemeMode);
    switch (modeStr) {
      case 'dark':
        return ThemeMode.dark;
      case 'system':
        return ThemeMode.system;
      case 'light':
      default:
        return ThemeMode.light;
    }
  }

  Future<void> saveThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyThemeMode, mode.name);
  }

  // Gene - Oct 24, 2026: Added methods to load and save auto-update preferences.
  Future<bool> loadAutoUpdateEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyAutoUpdate) ?? true;
  }

  Future<void> saveAutoUpdateEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoUpdate, enabled);
  }

  // Gene - Dec, 26, 2026: Quiet Hours, menu bar display mode, mute override, and window mode persistence
  Future<QuietHoursConfig> loadQuietHours() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyQuietHours);
    if (raw == null || raw.isEmpty) return const QuietHoursConfig();
    try {
      return QuietHoursConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const QuietHoursConfig();
    }
  }

  Future<void> saveQuietHours(QuietHoursConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyQuietHours, jsonEncode(config.toJson()));
  }

  Future<MenuBarDisplayMode> loadMenuBarDisplayMode() async {
    final prefs = await SharedPreferences.getInstance();
    return MenuBarDisplayMode.fromName(prefs.getString(_keyMenuBarMode));
  }

  Future<void> saveMenuBarDisplayMode(MenuBarDisplayMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyMenuBarMode, mode.name);
  }

  Future<bool> loadCriticalMuteOverride() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyCriticalMuteOverride) ?? false;
  }

  Future<void> saveCriticalMuteOverride(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyCriticalMuteOverride, enabled);
  }

  Future<bool> loadExpandedWindowMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyExpandedWindow) ?? false;
  }

  Future<void> saveExpandedWindowMode(bool expanded) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyExpandedWindow, expanded);
  }

  /// Exports settings as share-safe JSON, omitting webhooks, shell commands, and local custom file paths.
  static String exportSettingsJson({
    required List<ThresholdRule> thresholds,
    required double volume,
    required String defaultSound,
    required int snoozeMinutes,
    required int repeatCount,
    required ThemeMode themeMode,
    required QuietHoursConfig quietHours,
    required MenuBarDisplayMode menuBarDisplayMode,
    required bool criticalMuteOverride,
  }) {
    final safeRules = thresholds.map((r) {
      final map = r.toJson(includeAutomation: false);
      // Omit machine-local custom sound paths so exported files stay clean and portable.
      map['customSoundPath'] = null;
      return map;
    }).toList();

    return const JsonEncoder.withIndent('  ').convert({
      'app': 'batterie',
      'schemaVersion': 2,
      'thresholds': safeRules,
      'volume': volume.clamp(0.0, 1.0),
      'defaultSound': defaultSound,
      'snoozeMinutes': snoozeMinutes,
      'repeatCount': repeatCount,
      'themeMode': themeMode.name,
      'quietHours': quietHours.toJson(),
      'menuBarDisplayMode': menuBarDisplayMode.name,
      'criticalMuteOverride': criticalMuteOverride,
    });
  }

  static ImportedSettings parseImportedSettings(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Settings file must contain a JSON object');
    }

    final rawRules = decoded['thresholds'];
    final rules = <ThresholdRule>[];
    if (rawRules is List) {
      for (final item in rawRules) {
        if (item is Map<String, dynamic>) {
          final parsed = ThresholdRule.fromJson(item);
          // Strip automation fields on import too so untrusted configs cannot run commands silently.
          rules.add(parsed.copyWith(
            clearWebhookUrl: true,
            clearShellCommand: true,
          ));
        }
      }
    }

    final themeRaw = decoded['themeMode'] as String?;
    final themeMode = switch (themeRaw) {
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    };

    final quietRaw = decoded['quietHours'];
    final quietHours = quietRaw is Map<String, dynamic>
        ? QuietHoursConfig.fromJson(quietRaw)
        : const QuietHoursConfig();

    return ImportedSettings(
      thresholds: rules.isEmpty ? List.from(defaultThresholds) : rules,
      volume: ((decoded['volume'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 1.0),
      defaultSound: decoded['defaultSound'] as String? ?? 'siren',
      snoozeMinutes: ((decoded['snoozeMinutes'] as num?)?.toInt() ?? 5).clamp(1, 60),
      repeatCount: ((decoded['repeatCount'] as num?)?.toInt() ?? 3).clamp(0, 20),
      themeMode: themeMode,
      quietHours: quietHours,
      menuBarDisplayMode:
          MenuBarDisplayMode.fromName(decoded['menuBarDisplayMode'] as String?),
      criticalMuteOverride: decoded['criticalMuteOverride'] as bool? ?? false,
    );
  }
}
