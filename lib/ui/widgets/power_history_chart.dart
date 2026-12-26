// Gene - Dec, 26, 2026: interactive custom-painted 24h battery and wattage history chart with charging bands, threshold lines, and hover tooltip

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../models/power_history.dart';
import '../../models/threshold_rule.dart';
import '../../theme/app_theme.dart';
import 'paper_surface.dart';

enum ChartMetricMode {
  percentage,
  watts,
}

class PowerHistoryChart extends StatefulWidget {
  final List<PowerSample> samples;
  final List<ThresholdRule> rules;
  final List<AlarmLogEntry> events;
  final bool isSparkline;

  const PowerHistoryChart({
    super.key,
    required this.samples,
    this.rules = const [],
    this.events = const [],
    this.isSparkline = false,
  });

  @override
  State<PowerHistoryChart> createState() => _PowerHistoryChartState();
}

class _PowerHistoryChartState extends State<PowerHistoryChart> {
  ChartMetricMode _mode = ChartMetricMode.percentage;
  int? _hoverIndex;

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  void _updateHover(Offset localPos, double width) {
    if (widget.samples.isEmpty || width <= 0) return;
    final t = (localPos.dx / width).clamp(0.0, 1.0);
    final idx = (t * (widget.samples.length - 1)).round();
    if (_hoverIndex != idx) {
      setState(() => _hoverIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = BatteryStatusColors.of(context);
    final hasWatts = widget.samples.any((s) => s.powerWatts != null);
    final activeMode =
        (_mode == ChartMetricMode.watts && !hasWatts) ? ChartMetricMode.percentage : _mode;
    final hovered = (_hoverIndex != null &&
            _hoverIndex! >= 0 &&
            _hoverIndex! < widget.samples.length)
        ? widget.samples[_hoverIndex!]
        : null;

    final chartHeight = widget.isSparkline ? 92.0 : 156.0;

    return PaperSurface(
      padding: EdgeInsets.symmetric(
        horizontal: widget.isSparkline ? 12 : 14,
        vertical: widget.isSparkline ? 10 : 12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.show_chart_rounded,
                size: 15,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  hovered != null
                      ? '${_formatTime(hovered.timestamp)} · ${hovered.percentage}%${hovered.powerWatts != null ? " · ${hovered.powerWatts!.toStringAsFixed(1)}W" : ""}'
                      : (widget.isSparkline ? '24h Power Trend' : '24-Hour Battery & Power'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: widget.isSparkline ? 12 : 13,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (!widget.isSparkline && hasWatts) ...[
                _ModeChip(
                  label: '%',
                  selected: activeMode == ChartMetricMode.percentage,
                  onTap: () => setState(() => _mode = ChartMetricMode.percentage),
                ),
                const SizedBox(width: 4),
                _ModeChip(
                  label: 'Watts',
                  selected: activeMode == ChartMetricMode.watts,
                  onTap: () => setState(() => _mode = ChartMetricMode.watts),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (widget.samples.length < 2)
            SizedBox(
              height: chartHeight,
              child: Center(
                child: Text(
                  'Collecting power samples… trend builds over the next few minutes.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                return MouseRegion(
                  onHover: (e) => _updateHover(e.localPosition, constraints.maxWidth),
                  onExit: (_) => setState(() => _hoverIndex = null),
                  child: GestureDetector(
                    onTapDown: (d) =>
                        _updateHover(d.localPosition, constraints.maxWidth),
                    child: SizedBox(
                      height: chartHeight,
                      width: constraints.maxWidth,
                      child: CustomPaint(
                        painter: _PowerChartPainter(
                          samples: widget.samples,
                          rules: widget.rules,
                          mode: activeMode,
                          hoverIndex: _hoverIndex,
                          lineColor: activeMode == ChartMetricMode.watts
                              ? colors.chargeLimit
                              : theme.colorScheme.primary,
                          chargingBandColor: colors.charging.withValues(alpha: 0.10),
                          gridColor: theme.colorScheme.outline,
                          lowRuleColor: colors.warning.withValues(alpha: 0.65),
                          highRuleColor: colors.chargeLimit.withValues(alpha: 0.65),
                          labelStyle: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 9.5,
                                color: theme.colorScheme.onSurfaceVariant,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ) ??
                              const TextStyle(fontSize: 9.5),
                          showAxisLabels: !widget.isSparkline,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: selected
              ? theme.colorScheme.primary.withValues(alpha: 0.16)
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected
                ? theme.colorScheme.primary.withValues(alpha: 0.45)
                : theme.colorScheme.outline,
          ),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _PowerChartPainter extends CustomPainter {
  final List<PowerSample> samples;
  final List<ThresholdRule> rules;
  final ChartMetricMode mode;
  final int? hoverIndex;
  final Color lineColor;
  final Color chargingBandColor;
  final Color gridColor;
  final Color lowRuleColor;
  final Color highRuleColor;
  final TextStyle labelStyle;
  final bool showAxisLabels;

  _PowerChartPainter({
    required this.samples,
    required this.rules,
    required this.mode,
    required this.hoverIndex,
    required this.lineColor,
    required this.chargingBandColor,
    required this.gridColor,
    required this.lowRuleColor,
    required this.highRuleColor,
    required this.labelStyle,
    required this.showAxisLabels,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final leftPad = showAxisLabels ? 30.0 : 4.0;
    const topPad = 8.0;
    const rightPad = 6.0;
    final bottomPad = showAxisLabels ? 18.0 : 4.0;

    final plotRect = Rect.fromLTWH(
      leftPad,
      topPad,
      math.max(10, size.width - leftPad - rightPad),
      math.max(10, size.height - topPad - bottomPad),
    );

    double minY = 0;
    double maxY = 100;
    if (mode == ChartMetricMode.watts) {
      final wVals = samples.map((s) => s.powerWatts ?? 0.0).toList();
      final maxAbs = wVals.fold<double>(15.0, (m, v) => math.max(m, v.abs()));
      final ceilMax = ((maxAbs / 10).ceil() * 10).toDouble();
      minY = -ceilMax;
      maxY = ceilMax;
    }

    double xForIndex(int i) {
      if (samples.length <= 1) return plotRect.left;
      return plotRect.left + (i / (samples.length - 1)) * plotRect.width;
    }

    double yForValue(double v) {
      final clamped = v.clamp(minY, maxY);
      final t = (clamped - minY) / (maxY - minY);
      return plotRect.bottom - t * plotRect.height;
    }

    // Horizontal grid lines
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.65)
      ..strokeWidth = 0.7;
    final yTicks = mode == ChartMetricMode.percentage
        ? [0.0, 50.0, 100.0]
        : [minY, 0.0, maxY];

    for (final tick in yTicks) {
      final y = yForValue(tick);
      canvas.drawLine(Offset(plotRect.left, y), Offset(plotRect.right, y), gridPaint);
      if (showAxisLabels) {
        final label = mode == ChartMetricMode.percentage
            ? '${tick.round()}%'
            : '${tick.round()}W';
        final tp = TextPainter(
          text: TextSpan(text: label, style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(0, y - tp.height / 2));
      }
    }

    // Shaded charging bands
    final bandPaint = Paint()..color = chargingBandColor;
    int? bandStart;
    for (int i = 0; i < samples.length; i++) {
      if (samples[i].isCharging && bandStart == null) {
        bandStart = i;
      } else if (!samples[i].isCharging && bandStart != null) {
        canvas.drawRect(
          Rect.fromLTRB(
            xForIndex(bandStart),
            plotRect.top,
            xForIndex(i),
            plotRect.bottom,
          ),
          bandPaint,
        );
        bandStart = null;
      }
    }
    if (bandStart != null) {
      canvas.drawRect(
        Rect.fromLTRB(
          xForIndex(bandStart),
          plotRect.top,
          plotRect.right,
          plotRect.bottom,
        ),
        bandPaint,
      );
    }

    // Threshold reference lines in % mode
    if (mode == ChartMetricMode.percentage) {
      for (final rule in rules) {
        if (!rule.isEnabled || rule.type == ThresholdType.highTemperature) {
          continue;
        }
        final y = yForValue(rule.percentage.toDouble());
        final dashPaint = Paint()
          ..color = rule.type == ThresholdType.highBattery
              ? highRuleColor
              : lowRuleColor
          ..strokeWidth = 1.0;
        double x = plotRect.left;
        while (x < plotRect.right) {
          canvas.drawLine(
            Offset(x, y),
            Offset(math.min(x + 4, plotRect.right), y),
            dashPaint,
          );
          x += 8;
        }
      }
    }

    // Main trend path + gradient fill
    final linePath = Path();
    final areaPath = Path();
    for (int i = 0; i < samples.length; i++) {
      final val = mode == ChartMetricMode.percentage
          ? samples[i].percentage.toDouble()
          : (samples[i].powerWatts ?? 0.0);
      final pt = Offset(xForIndex(i), yForValue(val));
      if (i == 0) {
        linePath.moveTo(pt.dx, pt.dy);
        areaPath.moveTo(pt.dx, plotRect.bottom);
        areaPath.lineTo(pt.dx, pt.dy);
      } else {
        linePath.lineTo(pt.dx, pt.dy);
        areaPath.lineTo(pt.dx, pt.dy);
      }
    }
    areaPath.lineTo(xForIndex(samples.length - 1), plotRect.bottom);
    areaPath.close();

    canvas.drawPath(
      areaPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lineColor.withValues(alpha: 0.24),
            lineColor.withValues(alpha: 0.0),
          ],
        ).createShader(plotRect),
    );

    canvas.drawPath(
      linePath,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Hover crosshair + dot
    if (hoverIndex != null &&
        hoverIndex! >= 0 &&
        hoverIndex! < samples.length) {
      final i = hoverIndex!;
      final val = mode == ChartMetricMode.percentage
          ? samples[i].percentage.toDouble()
          : (samples[i].powerWatts ?? 0.0);
      final pt = Offset(xForIndex(i), yForValue(val));

      canvas.drawLine(
        Offset(pt.dx, plotRect.top),
        Offset(pt.dx, plotRect.bottom),
        Paint()
          ..color = lineColor.withValues(alpha: 0.45)
          ..strokeWidth = 1.0,
      );
      canvas.drawCircle(pt, 4.0, Paint()..color = lineColor);
      canvas.drawCircle(
        pt,
        2.0,
        Paint()..color = Colors.white,
      );
    }

    // Time labels along bottom axis
    if (showAxisLabels && samples.length >= 2) {
      String fmt(DateTime dt) =>
          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
      final firstTp = TextPainter(
        text: TextSpan(text: fmt(samples.first.timestamp), style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      firstTp.paint(canvas, Offset(plotRect.left, plotRect.bottom + 4));

      final lastTp = TextPainter(
        text: TextSpan(text: fmt(samples.last.timestamp), style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      lastTp.paint(
        canvas,
        Offset(plotRect.right - lastTp.width, plotRect.bottom + 4),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PowerChartPainter old) {
    return old.samples != samples ||
        old.mode != mode ||
        old.hoverIndex != hoverIndex ||
        old.rules != rules ||
        old.lineColor != lineColor;
  }
}
