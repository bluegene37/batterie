import 'dart:io';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import '../controllers/battery_alarm_controller.dart';
import '../services/tray_window_service.dart';
import '../theme/app_theme.dart';
import 'widgets/active_alarm_banner.dart';
import 'widgets/alarm_takeover.dart';
import 'widgets/battery_gauge.dart';
// Gene - Dec, 26, 2026: adaptive dual-mode cockpit layout with 4 compact tabs, 2-column wide dashboard, telemetry strip, 24h chart, and Meeting Mode
import 'widgets/insights_panel.dart';
import 'widgets/power_history_chart.dart';
import 'widgets/settings_panel.dart';
import 'widgets/telemetry_strip.dart';
import 'widgets/threshold_list.dart';
import 'widgets/update_banner.dart';

enum _CompactTab { monitor, alarms, insights, settings }

enum _WideRightTab { alarms, insights, settings }

class DashboardScreen extends StatefulWidget {
  final BatteryAlarmController controller;
  final VoidCallback onMinimizeToTray;
  final TrayWindowService? trayService;

  const DashboardScreen({
    super.key,
    required this.controller,
    required this.onMinimizeToTray,
    this.trayService,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  _CompactTab _compactTab = _CompactTab.monitor;
  _WideRightTab _wideRightTab = _WideRightTab.alarms;

  Widget _buildStatusPill(BuildContext context) {
    final theme = Theme.of(context);
    final colors = BatteryStatusColors.of(context);
    final c = widget.controller;

    final String label;
    final Color dotColor;
    if (!c.batteryInfo.hasBattery) {
      label = 'Desktop AC';
      dotColor = colors.chargeLimit;
    } else if (c.isPaused) {
      label = 'Paused';
      dotColor = colors.chargeLimit;
    } else if (c.batteryInfo.isCharging) {
      label = c.batteryInfo.isFullyCharged ? 'Charged' : 'Charging';
      dotColor = colors.charging;
    } else {
      label = 'Monitoring';
      dotColor = colors.charging;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: dotColor.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: dotColor.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: dotColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBanners() {
    final c = widget.controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ActiveAlarmBanner(
          alarmState: c.alarmState,
          batteryInfo: c.batteryInfo,
          snoozeMinutes: c.snoozeMinutes,
          snoozeRemaining: c.snoozeRemaining,
          pauseState: c.pauseState,
          systemAudioState: c.systemAudioState,
          criticalMuteOverride: c.criticalMuteOverride,
          onSnooze: () => c.snooze(),
          onDismiss: () => c.dismiss(),
          onResumeMonitoring: () => c.resumeMonitoring(),
        ),
        if (c.showUpdateBanner)
          UpdateBanner(
            updateInfo: c.updateInfo,
            status: c.updateStatus,
            progress: c.downloadProgress,
            errorMessage: c.updateErrorMessage,
            onUpdate: () => c.retryOrInstallUpdate(),
            onDismiss: () => c.dismissUpdateBanner(),
          ),
      ],
    );
  }

  Widget _buildThresholds() {
    final c = widget.controller;
    return ThresholdList(
      rules: c.thresholdRules,
      defaultSound: c.defaultSound,
      defaultCustomSoundPath: c.customSoundPath,
      allowShellCommands: !c.isStoreBuild,
      onAdd: (percentage, label, sound, customPath) => c.addThreshold(
        percentage,
        label,
        soundType: sound,
        customSoundPath: customPath,
      ),
      onAddRule: (rule) => c.addThreshold(
        rule.percentage,
        rule.label,
        soundType: rule.soundType,
        customSoundPath: rule.customSoundPath,
        type: rule.type,
        urgency: rule.urgency,
        escalateVolume: rule.escalateVolume,
        webhookUrl: rule.webhookUrl,
        shellCommand: rule.shellCommand,
      ),
      onApplyProfile: c.applyProfile,
      onUpdate: c.updateThreshold,
      onDelete: c.removeThreshold,
      onPreview: (sound, customPath) => c.previewSound(
        soundType: sound,
        customPath: customPath,
      ),
    );
  }

  Widget _buildInsights() {
    final c = widget.controller;
    return InsightsPanel(
      samples: c.powerSamples,
      rules: c.thresholdRules,
      events: c.activityEvents,
      insights: c.sessionInsights,
      onClearEvents: () => c.clearActivityLog(),
    );
  }

  Widget _buildFooter(BuildContext context) {
    final theme = Theme.of(context);
    final c = widget.controller;
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ExcludeSemantics(
            child: Icon(
              Icons.shield_outlined,
              size: 13,
              color: theme.colorScheme.primary.withValues(alpha: 0.70),
            ),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              Platform.isWindows
                  ? 'Lives in system tray • Closing window keeps monitoring active • v${c.appVersion}'
                  : 'Lives in menu bar • Closing window keeps monitoring active • v${c.appVersion}',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 10.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactBody(BuildContext context) {
    final c = widget.controller;
    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: _TabPillBar<_CompactTab>(
            selected: _compactTab,
            onSelected: (tab) => setState(() => _compactTab = tab),
            items: const [
              (_CompactTab.monitor, 'Monitor', Icons.speed_rounded),
              (_CompactTab.alarms, 'Alarms', Icons.notifications_active_outlined),
              (_CompactTab.insights, 'Insights', Icons.show_chart_rounded),
              (_CompactTab.settings, 'Settings', Icons.tune_rounded),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildBanners(),
                switch (_compactTab) {
                  _CompactTab.monitor => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        BatteryGauge(
                          info: c.batteryInfo,
                          rules: c.thresholdRules,
                          nextTriggerSummary: c.nextTriggerSummary,
                        ),
                        if (c.batteryInfo.hasBattery) ...[
                          const SizedBox(height: 10),
                          TelemetryStrip(info: c.batteryInfo),
                          const SizedBox(height: 10),
                          PowerHistoryChart(
                            samples: c.powerSamples,
                            rules: c.thresholdRules,
                            isSparkline: true,
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: c.isTesting ? null : c.testAlarm,
                                icon: Icon(
                                  c.isTesting
                                      ? Icons.hourglass_top
                                      : Icons.play_arrow_rounded,
                                  size: 15,
                                ),
                                label: Text(
                                  c.isTesting ? 'Playing…' : 'Test Alarm',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => c.isPaused
                                    ? c.resumeMonitoring()
                                    : c.pauseFor(const Duration(hours: 1)),
                                icon: Icon(
                                  c.isPaused
                                      ? Icons.play_circle_outline_rounded
                                      : Icons.pause_circle_outline_rounded,
                                  size: 15,
                                  color: theme.colorScheme.primary,
                                ),
                                label: Text(c.isPaused ? 'Resume' : 'Pause 1h'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  _CompactTab.alarms => _buildThresholds(),
                  _CompactTab.insights => _buildInsights(),
                  _CompactTab.settings => SettingsPanel(controller: c),
                },
                _buildFooter(context),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildExpandedCockpit(BuildContext context) {
    final c = widget.controller;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
      child: Column(
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left live telemetry instrument column
                SizedBox(
                  width: 336,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        BatteryGauge(
                          info: c.batteryInfo,
                          rules: c.thresholdRules,
                          nextTriggerSummary: c.nextTriggerSummary,
                        ),
                        if (c.batteryInfo.hasBattery) ...[
                          const SizedBox(height: 10),
                          TelemetryStrip(info: c.batteryInfo),
                          const SizedBox(height: 10),
                          PowerHistoryChart(
                            samples: c.powerSamples,
                            rules: c.thresholdRules,
                            isSparkline: true,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                // Right control column
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _TabPillBar<_WideRightTab>(
                        selected: _wideRightTab,
                        onSelected: (tab) => setState(() => _wideRightTab = tab),
                        items: const [
                          (
                            _WideRightTab.alarms,
                            'Alarms',
                            Icons.notifications_active_outlined,
                          ),
                          (
                            _WideRightTab.insights,
                            'Insights',
                            Icons.show_chart_rounded,
                          ),
                          (
                            _WideRightTab.settings,
                            'Settings',
                            Icons.tune_rounded,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildBanners(),
                              switch (_wideRightTab) {
                                _WideRightTab.alarms => _buildThresholds(),
                                _WideRightTab.insights => _buildInsights(),
                                _WideRightTab.settings =>
                                  SettingsPanel(controller: c),
                              },
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _buildFooter(context),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final isMacOS = AppTheme.isMacOS;
        final isDark = theme.brightness == Brightness.dark;
        final c = widget.controller;

        return Scaffold(
          appBar: AppBar(
            // Gene - Dec, 26, 2026: use zero middleSpacing plus explicit left padding so macOS traffic-light clearance doesn't mirror onto the right side
            centerTitle: false,
            toolbarHeight: isMacOS ? 42 : 46,
            // titleSpacing: isMacOS ? 70 : 12,
            titleSpacing: 0,
            flexibleSpace: isMacOS
                ? const DragToMoveArea(child: SizedBox.expand())
                : null,
            title: Padding(
              padding: EdgeInsets.only(left: isMacOS ? 70 : 12, right: 8),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.asset(
                      'assets/icons/app_logo.png',
                      width: 21,
                      height: 21,
                      semanticLabel: 'Batterie logo',
                      errorBuilder: (context, error, stackTrace) => Icon(
                        Icons.battery_charging_full_rounded,
                        size: 19,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    flex: 2,
                    fit: FlexFit.loose,
                    child: Text(
                      'Batterie',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    flex: 3,
                    fit: FlexFit.loose,
                    child: _buildStatusPill(context),
                  ),
                ],
              ),
            ),
            actions: [
              PopupMenuButton<String>(
                tooltip: c.isPaused ? 'Meeting Mode active' : 'Meeting Mode (Pause Alarms)',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 160),
                onSelected: (choice) {
                  switch (choice) {
                    case '30m':
                      c.pauseFor(const Duration(minutes: 30));
                      break;
                    case '1h':
                      c.pauseFor(const Duration(hours: 1));
                      break;
                    case '2h':
                      c.pauseFor(const Duration(hours: 2));
                      break;
                    case 'unplug':
                      c.pauseUntilUnplugged();
                      break;
                    case 'resume':
                      c.resumeMonitoring();
                      break;
                  }
                },
                itemBuilder: (_) => [
                  if (c.isPaused)
                    const PopupMenuItem(
                      value: 'resume',
                      child: Text('Resume Alarms Now'),
                    ),
                  const PopupMenuItem(value: '30m', child: Text('Pause for 30 minutes')),
                  const PopupMenuItem(value: '1h', child: Text('Pause for 1 hour')),
                  const PopupMenuItem(value: '2h', child: Text('Pause for 2 hours')),
                  const PopupMenuItem(value: 'unplug', child: Text('Pause until unplugged')),
                ],
                child: SizedBox(
                  width: 30,
                  height: 30,
                  child: Icon(
                    c.isPaused
                        ? Icons.notifications_paused_rounded
                        : Icons.notifications_none_rounded,
                    size: 17,
                    color: c.isPaused ? theme.colorScheme.primary : null,
                  ),
                ),
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                splashRadius: 15,
                tooltip: c.expandedWindowMode
                    ? 'Switch to compact popover'
                    : 'Expand to 2-column cockpit',
                icon: Icon(
                  c.expandedWindowMode
                      ? Icons.close_fullscreen_rounded
                      : Icons.open_in_full_rounded,
                  size: 15.5,
                ),
                onPressed: () {
                  c.setExpandedWindowMode(!c.expandedWindowMode);
                },
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                splashRadius: 15,
                tooltip: isDark ? 'Switch to light mode' : 'Switch to dark mode',
                icon: Icon(
                  isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                  size: 16.5,
                ),
                onPressed: () {
                  c.toggleThemeMode(currentBrightness: theme.brightness);
                },
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                splashRadius: 15,
                tooltip: 'Minimize to Menu Bar / Tray',
                icon: const Icon(Icons.arrow_downward_rounded, size: 17),
                onPressed: widget.onMinimizeToTray,
              ),
              const SizedBox(width: 6),
            ],
          ),
          body: c.alarmState.isRinging
              ? AlarmTakeover(
                  alarmState: c.alarmState,
                  batteryInfo: c.batteryInfo,
                  snoozeMinutes: c.snoozeMinutes,
                  onSnooze: () => c.snooze(),
                  onSnoozeForMinutes: (m) => c.snooze(minutes: m),
                  onDismiss: () => c.dismiss(),
                )
              : SafeArea(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth >= 720) {
                        return _buildExpandedCockpit(context);
                      }
                      return _buildCompactBody(context);
                    },
                  ),
                ),
        );
      },
    );
  }
}

class _TabPillBar<T> extends StatelessWidget {
  final T selected;
  final ValueChanged<T> onSelected;
  final List<(T, String, IconData)> items;

  const _TabPillBar({
    required this.selected,
    required this.onSelected,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final trackColor =
        isDark ? AppColors.darkRecess : theme.colorScheme.surfaceContainerHighest;
    final activePillColor =
        isDark ? const Color(0xFF232B3A) : theme.colorScheme.surface;

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: theme.colorScheme.outline),
      ),
      child: Row(
        children: [
          for (final (value, label, icon) in items)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onSelected(value),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                  decoration: BoxDecoration(
                    color: selected == value ? activePillColor : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: selected == value && isDark
                        ? Border.all(color: Colors.white.withValues(alpha: 0.12))
                        : null,
                    boxShadow: selected == value
                        ? NeumorphicTheme.softShadows(context, distance: 1, blur: 4)
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icon,
                        size: 13.5,
                        color: selected == value
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 11.5,
                            fontWeight: selected == value
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: selected == value
                                ? theme.colorScheme.onSurface
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
