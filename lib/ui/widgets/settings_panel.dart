// Gene - Dec, 26, 2026: Settings panel housing AudioSettingsCard, Quiet Hours schedule, macOS menu bar format, Launch at Login, Theme mode, and zero-secrets backup

import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../controllers/battery_alarm_controller.dart';
import '../../models/quiet_hours_config.dart';
import '../../models/update_info.dart';
import '../../theme/app_theme.dart';
import 'audio_settings_card.dart';
import 'paper_surface.dart';

class SettingsPanel extends StatelessWidget {
  final BatteryAlarmController controller;

  const SettingsPanel({super.key, required this.controller});

  Future<void> _pickTime(
    BuildContext context, {
    required int currentMinutes,
    required ValueChanged<int> onPicked,
  }) async {
    final initial = TimeOfDay(
      hour: (currentMinutes ~/ 60) % 24,
      minute: currentMinutes % 60,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      onPicked(picked.hour * 60 + picked.minute);
    }
  }

  Future<void> _exportSettings(BuildContext context) async {
    try {
      final bytes = Uint8List.fromList(utf8.encode(controller.exportSettingsJson()));
      final savedUri = await FilePicker.saveFile(
        dialogTitle: 'Export Batterie Settings',
        fileName: 'batterie-settings.json',
        bytes: bytes,
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (savedUri == null) return;
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('Settings exported (webhooks & shell commands omitted for safety).'),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    }
  }

  Future<void> _importSettings(BuildContext context) async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final jsonStr = utf8.decode(bytes);
      await controller.importSettingsJson(jsonStr);
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Settings imported.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('Import failed: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qh = controller.quietHours;
    final loginState = controller.launchAtLoginState;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AudioSettingsCard(
          selectedSound: controller.defaultSound,
          customSoundPath: controller.customSoundPath,
          volume: controller.volume,
          snoozeMinutes: controller.snoozeMinutes,
          repeatCount: controller.repeatCount,
          isTesting: controller.isTesting,
          onSoundChanged: controller.setDefaultSound,
          onCustomPathChanged: controller.setCustomSoundPath,
          onVolumeChanged: controller.setVolume,
          onSnoozeChanged: controller.setSnoozeMinutes,
          onRepeatCountChanged: controller.setRepeatCount,
          onTestAlarm: controller.testAlarm,
          autoUpdateEnabled: controller.autoUpdateEnabled,
          onAutoUpdateChanged: controller.setAutoUpdateEnabled,
          onCheckForUpdates: () => controller.checkForUpdates(manual: true),
          isCheckingUpdates: controller.updateStatus == UpdateStatus.checking,
          criticalMuteOverride: controller.criticalMuteOverride,
          onCriticalMuteOverrideChanged: controller.setCriticalMuteOverride,
          isStoreBuild: controller.isStoreBuild,
        ),
        const SizedBox(height: 10),
        // Quiet Hours Card
        PaperSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.bedtime_outlined,
                        size: 17,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text('Quiet Hours', style: theme.textTheme.titleSmall),
                    ],
                  ),
                  Transform.scale(
                    scale: 0.78,
                    alignment: Alignment.centerRight,
                    child: Switch(
                      value: qh.enabled,
                      onChanged: (v) =>
                          controller.setQuietHours(qh.copyWith(enabled: v)),
                    ),
                  ),
                ],
              ),
              if (qh.enabled) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickTime(
                          context,
                          currentMinutes: qh.startMinutes,
                          onPicked: (m) => controller
                              .setQuietHours(qh.copyWith(startMinutes: m)),
                        ),
                        child: Text(
                          'Start: ${QuietHoursConfig.formatMinutes(qh.startMinutes)}',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickTime(
                          context,
                          currentMinutes: qh.endMinutes,
                          onPicked: (m) => controller
                              .setQuietHours(qh.copyWith(endMinutes: m)),
                        ),
                        child: Text(
                          'End: ${QuietHoursConfig.formatMinutes(qh.endMinutes)}',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SegmentedButton<QuietHoursBehavior>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: QuietHoursBehavior.visualOnly,
                      label: Text('Visual only', style: TextStyle(fontSize: 11)),
                    ),
                    ButtonSegment(
                      value: QuietHoursBehavior.allowCriticalOnly,
                      label: Text('Allow <= 10% critical', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                  selected: {qh.behavior},
                  onSelectionChanged: (set) => controller.setQuietHours(
                    qh.copyWith(behavior: set.first),
                  ),
                ),
              ] else
                Text(
                  'Automatically quiet non-critical alarms during scheduled hours (${qh.formattedWindow}).',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // System & Menu Bar Card
        PaperSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.desktop_mac_rounded,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text('Desktop & System', style: theme.textTheme.titleSmall),
                ],
              ),
              const SizedBox(height: 10),
              if (AppTheme.isMacOS) ...[
                Text(
                  'Menu Bar Display',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                DropdownButtonFormField<MenuBarDisplayMode>(
                  initialValue: controller.menuBarDisplayMode,
                  isDense: true,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                  items: [
                    for (final mode in MenuBarDisplayMode.values)
                      DropdownMenuItem(
                        value: mode,
                        child: Text(mode.label, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (mode) {
                    if (mode != null) controller.setMenuBarDisplayMode(mode);
                  },
                ),
                const SizedBox(height: 10),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Launch at Login',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (loginState.managedByStore)
                          Text(
                            'Manage startup in Windows Settings > Apps > Startup',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 10.5,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Transform.scale(
                    scale: 0.78,
                    alignment: Alignment.centerRight,
                    child: Switch(
                      value: loginState.enabled,
                      onChanged: loginState.supported
                          ? (v) => controller.setLaunchAtLogin(v)
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Appearance',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 5),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text('Light', style: TextStyle(fontSize: 11)),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text('Dark', style: TextStyle(fontSize: 11)),
                    ),
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('System', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                  selected: {controller.themeMode},
                  onSelectionChanged: (s) => controller.setThemeMode(s.first),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _exportSettings(context),
                      icon: const Icon(Icons.upload_file_rounded, size: 14),
                      label: const Text('Export JSON'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _importSettings(context),
                      icon: const Icon(Icons.download_rounded, size: 14),
                      label: const Text('Import JSON'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
