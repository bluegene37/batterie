// Gene - Dec, 26, 2026: compact 4-tile hardware telemetry strip for health, cycles, temp, and electrical power

import 'package:flutter/material.dart';
import '../../models/battery_info.dart';
import '../../theme/app_theme.dart';
import 'paper_surface.dart';

class TelemetryStrip extends StatelessWidget {
  final BatteryInfo info;

  const TelemetryStrip({super.key, required this.info});

  @override
  Widget build(BuildContext context) {
    if (!info.hasBattery) return const SizedBox.shrink();

    final colors = BatteryStatusColors.of(context);
    final theme = Theme.of(context);

    final healthValue = info.healthPercent != null
        ? '${info.healthPercent!.round()}%'
        : 'N/A';
    final healthSub = switch (info.condition) {
      BatteryCondition.normal => 'Normal',
      BatteryCondition.fair => 'Fair',
      BatteryCondition.service => 'Service',
      BatteryCondition.unknown => 'Health',
    };
    final healthColor = switch (info.condition) {
      BatteryCondition.normal => colors.charging,
      BatteryCondition.fair => colors.warning,
      BatteryCondition.service => colors.critical,
      BatteryCondition.unknown => theme.colorScheme.onSurfaceVariant,
    };

    final cycleValue = info.cycleCount != null ? '${info.cycleCount}' : 'N/A';

    final tempValue = info.temperatureCelsius != null
        ? '${info.temperatureCelsius!.toStringAsFixed(1)}°C'
        : null;
    final tempColor = (info.temperatureCelsius != null &&
            info.temperatureCelsius! >= 40.0)
        ? colors.thermal
        : theme.colorScheme.onSurface;

    // Show live wattage/adapter in tile 3 when pack temperature sensor is unavailable on the OS.
    final bool showTemp = tempValue != null || info.formattedWatts == null;
    final thirdLabel = showTemp ? 'TEMP' : 'POWER';
    final thirdValue = showTemp ? (tempValue ?? 'N/A') : info.formattedWatts!;
    final thirdSub = showTemp
        ? 'Pack'
        : (info.adapterWatts != null && info.isOnAcPower
            ? '${info.adapterWatts}W AC'
            : (info.isCharging ? 'Charge' : 'Draw'));
    final thirdColor = showTemp
        ? tempColor
        : (info.isCharging ? colors.charging : theme.colorScheme.onSurface);

    final elecValue = info.voltageVolts != null
        ? '${info.voltageVolts!.toStringAsFixed(1)}V'
        : (info.formattedWatts ?? 'N/A');
    final elecSub = info.amperageAmps != null
        ? '${info.amperageAmps!.abs().toStringAsFixed(2)}A'
        : 'Power';

    return Row(
      children: [
        Expanded(
          child: _MetricTile(
            label: 'HEALTH',
            value: healthValue,
            subtitle: healthSub,
            valueColor: healthColor,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _MetricTile(
            label: 'CYCLES',
            value: cycleValue,
            subtitle: 'Count',
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _MetricTile(
            label: thirdLabel,
            value: thirdValue,
            subtitle: thirdSub,
            valueColor: thirdColor,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _MetricTile(
            label: 'ELEC',
            value: elecValue,
            subtitle: elecSub,
          ),
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final String subtitle;
  final Color? valueColor;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.subtitle,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PaperSurface(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 9.5,
              letterSpacing: 0.9,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: theme.textTheme.titleSmall?.copyWith(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: valueColor ?? theme.colorScheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 10,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
