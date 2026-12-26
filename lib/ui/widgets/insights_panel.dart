// Gene - Dec, 26, 2026: Insights panel showing interactive 24h power chart, session drain metrics, and alarm/automation log

import 'package:flutter/material.dart';
import '../../models/power_history.dart';
import '../../models/threshold_rule.dart';
import '../../theme/app_theme.dart';
import 'paper_surface.dart';
import 'power_history_chart.dart';

class InsightsPanel extends StatelessWidget {
  final List<PowerSample> samples;
  final List<ThresholdRule> rules;
  final List<AlarmLogEntry> events;
  final SessionInsights insights;
  final VoidCallback onClearEvents;

  const InsightsPanel({
    super.key,
    required this.samples,
    required this.rules,
    required this.events,
    required this.insights,
    required this.onClearEvents,
  });

  String _formatDuration(Duration? d) {
    if (d == null) return 'N/A';
    final h = d.inHours;
    final m = d.inMinutes % 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }

  String _formatTimestamp(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = BatteryStatusColors.of(context);

    final drainStr = insights.drainRatePercentPerHour != null
        ? '${insights.drainRatePercentPerHour!.toStringAsFixed(1)}%/hr'
        : 'N/A';
    final avgWattsStr = insights.averageWatts != null
        ? '${insights.averageWatts!.toStringAsFixed(1)} W'
        : 'N/A';
    final runtimeStr = _formatDuration(insights.estimatedFullRuntime);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PowerHistoryChart(
          samples: samples,
          rules: rules,
          events: events,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _InsightStatCard(
                label: 'DRAIN RATE',
                value: drainStr,
                subtitle: insights.isChargingSession ? 'On AC' : 'Session avg',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _InsightStatCard(
                label: 'AVG POWER',
                value: avgWattsStr,
                subtitle: 'Live flow',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _InsightStatCard(
                label: 'EST. FULL',
                value: runtimeStr,
                subtitle: '100% -> 0%',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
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
                        Icons.history_rounded,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Recent Activity (${events.length})',
                        style: theme.textTheme.titleSmall,
                      ),
                    ],
                  ),
                  if (events.isNotEmpty)
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      onPressed: onClearEvents,
                      child: const Text('Clear'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (events.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Center(
                    child: Text(
                      'No alarm or automation events recorded yet.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: events.length > 20 ? 20 : events.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 8,
                    color: theme.dividerTheme.color,
                  ),
                  itemBuilder: (context, index) {
                    final e = events[index];
                    final iconData = switch (e.type) {
                      AlarmLogType.triggered => Icons.warning_amber_rounded,
                      AlarmLogType.gentleAlert => Icons.notifications_active_outlined,
                      AlarmLogType.snoozed => Icons.snooze_rounded,
                      AlarmLogType.dismissed => Icons.check_circle_outline_rounded,
                      AlarmLogType.autoDisarmed => Icons.power_rounded,
                      AlarmLogType.pausedSkipped => Icons.pause_circle_outline_rounded,
                      AlarmLogType.automationOk => Icons.bolt_rounded,
                      AlarmLogType.automationError => Icons.error_outline_rounded,
                    };
                    final tint = switch (e.type) {
                      AlarmLogType.triggered => colors.critical,
                      AlarmLogType.gentleAlert => colors.warning,
                      AlarmLogType.autoDisarmed || AlarmLogType.automationOk => colors.charging,
                      AlarmLogType.automationError => colors.critical,
                      _ => theme.colorScheme.onSurfaceVariant,
                    };

                    return Row(
                      children: [
                        Icon(iconData, size: 15, color: tint),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${e.ruleLabel} · ${e.percentage}%',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                e.detail,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 11,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatTimestamp(e.timestamp),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InsightStatCard extends StatelessWidget {
  final String label;
  final String value;
  final String subtitle;

  const _InsightStatCard({
    required this.label,
    required this.value,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PaperSurface(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 9.5,
              letterSpacing: 0.9,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            subtitle,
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
