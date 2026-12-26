import 'package:flutter/material.dart';
import '../../models/alarm_state.dart';
import '../../models/battery_info.dart';
// Gene - Dec, 26, 2026: show live MM:SS snooze countdown, gentle/visual alerts, Meeting Mode pause banner, and system mute safeguard warning
import '../../models/quiet_hours_config.dart';
import '../../models/threshold_rule.dart';
import '../../services/native_platform_service.dart';
import '../../theme/app_theme.dart';

class ActiveAlarmBanner extends StatelessWidget {
  final AlarmState alarmState;
  final BatteryInfo batteryInfo;
  final int snoozeMinutes;
  final Duration? snoozeRemaining;
  final PauseState pauseState;
  final SystemAudioState systemAudioState;
  final bool criticalMuteOverride;
  final VoidCallback onSnooze;
  final VoidCallback onDismiss;
  final VoidCallback? onResumeMonitoring;

  const ActiveAlarmBanner({
    super.key,
    required this.alarmState,
    required this.batteryInfo,
    required this.snoozeMinutes,
    required this.onSnooze,
    required this.onDismiss,
    this.snoozeRemaining,
    this.pauseState = PauseState.none,
    this.systemAudioState = const SystemAudioState(),
    this.criticalMuteOverride = false,
    this.onResumeMonitoring,
  });

  String _formatCountdown(Duration d) {
    final totalSecs = d.inSeconds.clamp(0, 35999);
    final mins = totalSecs ~/ 60;
    final secs = totalSecs % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = BatteryStatusColors.of(context);
    final now = DateTime.now();
    final isPaused = pauseState.isPausedAt(now);
    final showMuteWarning =
        systemAudioState.isTooQuietForAlarm && !criticalMuteOverride;

    final children = <Widget>[];

    if (isPaused) {
      children.add(
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: colors.chargeLimit.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(color: colors.chargeLimit.withValues(alpha: 0.40)),
          ),
          child: Row(
            children: [
              Icon(Icons.pause_circle_rounded, color: colors.chargeLimit, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Meeting Mode · ${pauseState.labelAt(now)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              if (onResumeMonitoring != null)
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: onResumeMonitoring,
                  child: const Text('Resume'),
                ),
            ],
          ),
        ),
      );
    }

    if (showMuteWarning) {
      children.add(
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: colors.warning.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(color: colors.warning.withValues(alpha: 0.40)),
          ),
          child: Row(
            children: [
              Icon(Icons.volume_off_rounded, color: colors.warning, size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  systemAudioState.isMuted
                      ? 'System sound is muted. Enable mute override in Settings if you want critical alarms to break through.'
                      : 'System volume is very low (${(systemAudioState.volume * 100).round()}%).',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (alarmState.status != AlarmStatus.idle) {
      final isRinging = alarmState.status == AlarmStatus.ringing;
      final isGentle = alarmState.status == AlarmStatus.gentleAlert;
      final rule = alarmState.triggeredRule;

      final bannerColor = isRinging
          ? scheme.error
          : (isGentle && rule?.type == ThresholdType.highBattery
              ? colors.charging
              : colors.warning);
      final onBanner = Colors.white;

      final countdownText = (alarmState.isSnoozed && snoozeRemaining != null)
          ? ' · ${_formatCountdown(snoozeRemaining!)} left'
          : '';

      final title = isRinging
          ? 'BATTERY ALARM TRIGGERED!'
          : (isGentle
              ? '${rule?.label ?? "Battery Alert"} (${batteryInfo.percentage}%)'
              : 'Alarm Snoozed (${snoozeMinutes}m)');

      final message = isRinging
          ? 'Battery dropped to ${batteryInfo.percentage}% (${rule?.label ?? "Critical"}). Connect charger now to stop alarm.'
          : (isGentle
              ? (rule?.type == ThresholdType.highBattery
                  ? 'Charge reached ${batteryInfo.percentage}%. Unplug your charger to protect battery health.'
                  : 'Battery is at ${batteryInfo.percentage}% (${rule?.label ?? "Alert"}).')
              : 'Alarm will re-ring in $snoozeMinutes minutes$countdownText if charger stays disconnected.');

      final radius = BorderRadius.circular(AppTheme.cardRadius);

      children.add(
        AnimatedContainer(
          duration: AppMotion.standardDuration,
          curve: AppMotion.standardCurve,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: bannerColor,
            borderRadius: radius,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.22),
              width: 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      isRinging
                          ? Icons.warning_amber_rounded
                          : (isGentle
                              ? Icons.notifications_active_rounded
                              : Icons.snooze_rounded),
                      color: onBanner,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      header: true,
                      liveRegion: true,
                      child: Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: onBanner,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                message,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: onBanner,
                  height: 1.3,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (isRinging || isGentle) ...[
                    FilledButton.icon(
                      onPressed: onSnooze,
                      style: FilledButton.styleFrom(
                        backgroundColor: onBanner,
                        foregroundColor: bannerColor,
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.snooze, size: 14),
                      label: Text('Snooze (${snoozeMinutes}m)'),
                    ),
                    const SizedBox(width: 8),
                  ],
                  OutlinedButton.icon(
                    onPressed: onDismiss,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: onBanner,
                      side: BorderSide(color: onBanner, width: 1.2),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.check, size: 14),
                    label: const Text('Dismiss'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (children.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}
