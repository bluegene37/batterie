import 'package:flutter/material.dart';
import '../../models/battery_info.dart';
// Gene - Dec, 26, 2026: plot enabled low/high threshold tick markers on the hero battery gauge and show live wattage/adapter/desktop states
import '../../models/threshold_rule.dart';
import '../../theme/app_theme.dart';
import 'paper_surface.dart';

class BatteryGauge extends StatelessWidget {
  final BatteryInfo info;
  final List<ThresholdRule> rules;
  final String? nextTriggerSummary;

  const BatteryGauge({
    super.key,
    required this.info,
    this.rules = const [],
    this.nextTriggerSummary,
  });

  Color _statusColor(BatteryStatusColors colors) {
    if (!info.hasBattery) return colors.chargeLimit;
    if (info.isCharging) return colors.charging;
    if (info.percentage > 35) return colors.charging;
    if (info.percentage > 20) return colors.warning;
    return colors.critical;
  }

  String? get _timeRemainingText {
    final tr = info.timeRemaining;
    if (tr == null || tr.isEmpty || tr == '0:00') return null;
    final lower = tr.toLowerCase();
    if (lower.contains('remaining') ||
        lower.contains('left') ||
        lower.contains('until') ||
        lower.contains('full')) {
      return tr;
    }
    return info.isDischarging ? '$tr remaining' : '$tr until full';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = BatteryStatusColors.of(context);
    final statusColor = _statusColor(colors);
    final fraction = (info.percentage / 100.0).clamp(0.0, 1.0);
    final remainingText = _timeRemainingText;
    final wattsText = info.formattedWatts;

    if (!info.hasBattery) {
      return PaperSurface(
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                border: Border.all(color: statusColor.withValues(alpha: 0.35)),
              ),
              child: Icon(Icons.power_rounded, color: statusColor, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'DESKTOP · AC POWER',
                    style: theme.textTheme.labelSmall?.copyWith(
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'No internal battery detected',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Monitoring stays idle until a battery is available.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return PaperSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                  border: Border.all(
                    color: statusColor.withValues(alpha: 0.30),
                    width: 1.0,
                  ),
                ),
                child: Icon(
                  info.isCharging
                      ? Icons.battery_charging_full_rounded
                      : (info.percentage <= 20
                          ? Icons.battery_alert_rounded
                          : Icons.battery_std_rounded),
                  color: statusColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'CURRENT BATTERY',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              letterSpacing: 1.2,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (info.isBatterySaver == true) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: colors.warning.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'LOW POWER',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: colors.warning,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      info.isDischarging
                          ? 'Discharging'
                          : (info.isCharging
                              ? (info.isFullyCharged ? 'Charged' : 'Charging')
                              : 'On AC Power'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (remainingText != null) ...[
                      const SizedBox(height: 1),
                      Text(
                        remainingText,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.30),
                        width: 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (info.isCharging) ...[
                          Icon(Icons.bolt_rounded, color: statusColor, size: 15),
                          const SizedBox(width: 2),
                        ],
                        Text(
                          '${info.percentage}%',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: statusColor,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (wattsText != null || info.adapterWatts != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      [
                        ?wattsText,
                        if (info.adapterWatts != null && info.isOnAcPower)
                          '${info.adapterWatts}W AC',
                      ].join(' · '),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10.5,
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Precision gauge bar with plotted low/high threshold tick markers
          SizedBox(
            height: 16,
            width: double.infinity,
            child: CustomPaint(
              painter: _PrecisionBatteryBarPainter(
                fraction: fraction,
                fillColor: statusColor,
                trackColor: theme.colorScheme.surfaceContainerHighest,
                borderColor: theme.colorScheme.outline,
                rules: rules,
                lowTickColor: colors.warning,
                criticalTickColor: colors.critical,
                highTickColor: colors.chargeLimit,
              ),
            ),
          ),
          if (nextTriggerSummary != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.radar_rounded,
                  size: 13,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    nextTriggerSummary!,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _PrecisionBatteryBarPainter extends CustomPainter {
  final double fraction;
  final Color fillColor;
  final Color trackColor;
  final Color borderColor;
  final List<ThresholdRule> rules;
  final Color lowTickColor;
  final Color criticalTickColor;
  final Color highTickColor;

  _PrecisionBatteryBarPainter({
    required this.fraction,
    required this.fillColor,
    required this.trackColor,
    required this.borderColor,
    required this.rules,
    required this.lowTickColor,
    required this.criticalTickColor,
    required this.highTickColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const barHeight = 9.0;
    final top = (size.height - barHeight) / 2.0;
    final trackRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, top, size.width, barHeight),
      const Radius.circular(5),
    );

    canvas.drawRRect(trackRect, Paint()..color = trackColor);

    final fillWidth = (size.width * fraction).clamp(0.0, size.width);
    if (fillWidth > 1.0) {
      final fillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, top, fillWidth, barHeight),
        const Radius.circular(5),
      );
      canvas.drawRRect(
        fillRect,
        Paint()
          ..shader = LinearGradient(
            colors: [
              fillColor.withValues(alpha: 0.82),
              fillColor,
            ],
          ).createShader(Rect.fromLTWH(0, top, fillWidth, barHeight)),
      );
    }

    canvas.drawRRect(
      trackRect,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );

    // Draw threshold markers along the bar so proximity to triggers is immediate
    for (final rule in rules) {
      if (!rule.isEnabled || rule.type == ThresholdType.highTemperature) {
        continue;
      }
      final x = (size.width * (rule.percentage / 100.0)).clamp(2.0, size.width - 2.0);
      final tickColor = rule.type == ThresholdType.highBattery
          ? highTickColor
          : (rule.percentage <= 10 ? criticalTickColor : lowTickColor);

      canvas.drawLine(
        Offset(x, 1.0),
        Offset(x, size.height - 1.0),
        Paint()
          ..color = tickColor
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PrecisionBatteryBarPainter old) {
    return old.fraction != fraction ||
        old.fillColor != fillColor ||
        old.trackColor != trackColor ||
        old.rules != rules;
  }
}
