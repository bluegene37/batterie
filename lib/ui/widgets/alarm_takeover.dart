import 'package:flutter/material.dart';
import '../../models/alarm_state.dart';
import '../../models/battery_info.dart';
// Gene - Dec, 26, 2026: adapt takeover palette and guidance for low battery, charge limit, and thermal rules, plus quick snooze chips
import '../../models/threshold_rule.dart';
import '../../theme/app_theme.dart';

class AlarmTakeover extends StatefulWidget {
  final AlarmState alarmState;
  final BatteryInfo batteryInfo;
  final int snoozeMinutes;
  final VoidCallback onSnooze;
  final ValueChanged<int>? onSnoozeForMinutes;
  final VoidCallback onDismiss;

  const AlarmTakeover({
    super.key,
    required this.alarmState,
    required this.batteryInfo,
    required this.snoozeMinutes,
    required this.onSnooze,
    required this.onDismiss,
    this.onSnoozeForMinutes,
  });

  @override
  State<AlarmTakeover> createState() => _AlarmTakeoverState();
}

class _AlarmTakeoverState extends State<AlarmTakeover>
    with SingleTickerProviderStateMixin {
  static const double _actionHeight = 46;

  late final AnimationController _pulse;
  late final Animation<double> _pulseCurve;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: AppMotion.pulseDuration,
    );
    _pulseCurve = CurvedAnimation(parent: _pulse, curve: AppMotion.pulseCurve);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _pulse.stop();
      _pulse.value = 1.0;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme;
    final rule = widget.alarmState.triggeredRule;
    final ruleType = rule?.type ?? ThresholdType.lowBattery;
    final ruleLabel = rule?.label ?? 'Critical';
    final ruleThreshold = rule?.formattedThreshold ?? '0%';
    final radius = BorderRadius.circular(AppTheme.cardRadius);
    final actionShape = RoundedRectangleBorder(borderRadius: radius);

    final (Color groundDeep, Color groundBright) = switch (ruleType) {
      ThresholdType.lowBattery => (scheme.errorContainer, scheme.error),
      ThresholdType.highTemperature => (
          AppColors.thermalAlarmDeep,
          AppColors.thermalAlarm,
        ),
      ThresholdType.highBattery => (
          AppColors.chargeAlarmDeep,
          AppColors.chargeAlarm,
        ),
    };

    final headline = switch (ruleType) {
      ThresholdType.lowBattery => 'BATTERY ALARM TRIGGERED!',
      ThresholdType.highTemperature => 'THERMAL WARNING!',
      ThresholdType.highBattery => 'CHARGE LIMIT REACHED!',
    };

    final heroMetric = ruleType == ThresholdType.highTemperature
        ? '${widget.batteryInfo.temperatureCelsius?.toStringAsFixed(1) ?? rule?.percentage ?? 0}°C'
        : '${widget.batteryInfo.percentage}%';

    final guidance = switch (ruleType) {
      ThresholdType.lowBattery => 'Plug in the charger to stop the alarm.',
      ThresholdType.highTemperature =>
        'Pause heavy workloads or unplug fast charging to cool down.',
      ThresholdType.highBattery =>
        'Unplug the charger to preserve long-term battery health.',
    };

    final dismissNote = switch (ruleType) {
      ThresholdType.lowBattery =>
        'Dismiss stays quiet until the battery recovers above $ruleThreshold.',
      ThresholdType.highTemperature =>
        'Dismiss stays quiet until the battery cools below $ruleThreshold.',
      ThresholdType.highBattery =>
        'Dismiss stays quiet until the battery drops below $ruleThreshold or unplugs.',
    };

    final wattsText = widget.batteryInfo.formattedWatts;

    return AnimatedBuilder(
      animation: _pulseCurve,
      builder: (context, child) {
        return DecoratedBox(
          decoration: BoxDecoration(
            color: Color.lerp(groundDeep, groundBright, _pulseCurve.value),
          ),
          child: child,
        );
      },
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      ruleType == ThresholdType.highTemperature
                          ? Icons.thermostat_rounded
                          : (ruleType == ThresholdType.highBattery
                              ? Icons.battery_charging_full_rounded
                              : Icons.warning_amber_rounded),
                      color: scheme.onError,
                      size: 56,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    header: true,
                    liveRegion: true,
                    child: Text(
                      headline,
                      textAlign: TextAlign.center,
                      style: text.headlineSmall?.copyWith(color: scheme.onError),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    heroMetric,
                    style: text.displayLarge?.copyWith(color: scheme.onError),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    wattsText != null ? '$ruleLabel · $wattsText' : ruleLabel,
                    textAlign: TextAlign.center,
                    style: text.titleMedium?.copyWith(color: scheme.onError),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: scheme.onError.withValues(alpha: 0.16),
                      borderRadius: radius,
                      border: Border.all(
                        color: scheme.onError.withValues(alpha: 0.35),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ExcludeSemantics(
                          child: Icon(
                            Icons.power_rounded,
                            color: scheme.onError,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            guidance,
                            style: text.bodyMedium?.copyWith(color: scheme.onError),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: double.infinity,
                      minHeight: _actionHeight,
                    ),
                    child: FilledButton.icon(
                      onPressed: widget.onSnooze,
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.onError,
                        foregroundColor: groundDeep,
                        shape: actionShape,
                        elevation: 3,
                        shadowColor: Colors.black.withValues(alpha: 0.3),
                      ),
                      icon: const Icon(Icons.snooze, size: 18),
                      label: Text('Snooze (${widget.snoozeMinutes}m)'),
                    ),
                  ),
                  if (widget.onSnoozeForMinutes != null) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final mins in [2, 10, 15])
                          if (mins != widget.snoozeMinutes)
                            ActionChip(
                              backgroundColor: scheme.onError.withValues(alpha: 0.16),
                              side: BorderSide(
                                color: scheme.onError.withValues(alpha: 0.45),
                              ),
                              label: Text(
                                '+${mins}m',
                                style: TextStyle(
                                  color: scheme.onError,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11.5,
                                ),
                              ),
                              onPressed: () => widget.onSnoozeForMinutes!(mins),
                            ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: double.infinity,
                      minHeight: _actionHeight,
                    ),
                    child: OutlinedButton.icon(
                      onPressed: widget.onDismiss,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.onError,
                        side: BorderSide(color: scheme.onError, width: 1.4),
                        shape: actionShape,
                      ),
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('Dismiss'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    dismissNote,
                    textAlign: TextAlign.center,
                    style: text.bodySmall?.copyWith(color: scheme.onError),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
