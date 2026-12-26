// Gene - Dec, 26, 2026: Quiet Hours schedule, Meeting Mode pause state, and macOS menu bar format options

enum QuietHoursBehavior {
  visualOnly,
  allowCriticalOnly,
}

class QuietHoursConfig {
  final bool enabled;
  final int startMinutes;
  final int endMinutes;
  final QuietHoursBehavior behavior;

  const QuietHoursConfig({
    this.enabled = false,
    this.startMinutes = 22 * 60,
    this.endMinutes = 7 * 60,
    this.behavior = QuietHoursBehavior.visualOnly,
  });

  bool isActiveAt(DateTime time) {
    if (!enabled) return false;
    final mins = time.hour * 60 + time.minute;
    if (startMinutes == endMinutes) return true;
    if (startMinutes < endMinutes) {
      return mins >= startMinutes && mins < endMinutes;
    }
    // Overnight range like 22:00 to 07:00
    return mins >= startMinutes || mins < endMinutes;
  }

  static String formatMinutes(int minutesFromMidnight) {
    final normalized = minutesFromMidnight % (24 * 60);
    final h = normalized ~/ 60;
    final m = normalized % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  String get formattedWindow =>
      '${formatMinutes(startMinutes)} - ${formatMinutes(endMinutes)}';

  Map<String, dynamic> toJson() {
    return {
      'enabled': enabled,
      'startMinutes': startMinutes,
      'endMinutes': endMinutes,
      'behavior': behavior.name,
    };
  }

  factory QuietHoursConfig.fromJson(Map<String, dynamic> json) {
    final rawBehavior = json['behavior'] as String?;
    return QuietHoursConfig(
      enabled: json['enabled'] as bool? ?? false,
      startMinutes: (json['startMinutes'] as num?)?.toInt() ?? 22 * 60,
      endMinutes: (json['endMinutes'] as num?)?.toInt() ?? 7 * 60,
      behavior: rawBehavior == 'allowCriticalOnly'
          ? QuietHoursBehavior.allowCriticalOnly
          : QuietHoursBehavior.visualOnly,
    );
  }

  QuietHoursConfig copyWith({
    bool? enabled,
    int? startMinutes,
    int? endMinutes,
    QuietHoursBehavior? behavior,
  }) {
    return QuietHoursConfig(
      enabled: enabled ?? this.enabled,
      startMinutes: startMinutes ?? this.startMinutes,
      endMinutes: endMinutes ?? this.endMinutes,
      behavior: behavior ?? this.behavior,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is QuietHoursConfig &&
        other.enabled == enabled &&
        other.startMinutes == startMinutes &&
        other.endMinutes == endMinutes &&
        other.behavior == behavior;
  }

  @override
  int get hashCode =>
      Object.hash(enabled, startMinutes, endMinutes, behavior);
}

class PauseState {
  final DateTime? pausedUntil;
  final bool pauseUntilUnplugged;

  const PauseState({
    this.pausedUntil,
    this.pauseUntilUnplugged = false,
  });

  static const PauseState none = PauseState();

  bool isPausedAt(DateTime now) {
    if (pauseUntilUnplugged) return true;
    if (pausedUntil != null && now.isBefore(pausedUntil!)) return true;
    return false;
  }

  Duration? remainingAt(DateTime now) {
    if (pausedUntil == null) return null;
    final diff = pausedUntil!.difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }

  String labelAt(DateTime now) {
    if (pauseUntilUnplugged) return 'Paused until unplugged';
    final rem = remainingAt(now);
    if (rem == null || rem == Duration.zero) return '';
    if (rem.inHours >= 1) {
      final mins = rem.inMinutes % 60;
      return 'Paused ${rem.inHours}h ${mins}m';
    }
    return 'Paused ${rem.inMinutes.clamp(1, 59)}m';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PauseState &&
        other.pausedUntil == pausedUntil &&
        other.pauseUntilUnplugged == pauseUntilUnplugged;
  }

  @override
  int get hashCode => Object.hash(pausedUntil, pauseUntilUnplugged);
}

enum MenuBarDisplayMode {
  iconOnly,
  percentage,
  percentageAndTime,
  percentageAndWatts;

  String get label {
    switch (this) {
      case MenuBarDisplayMode.iconOnly:
        return 'Icon only';
      case MenuBarDisplayMode.percentage:
        return 'Percentage (83%)';
      case MenuBarDisplayMode.percentageAndTime:
        return 'Percent + Time (83% · 4:12)';
      case MenuBarDisplayMode.percentageAndWatts:
        return 'Percent + Watts (83% · -12W)';
    }
  }

  static MenuBarDisplayMode fromName(String? raw) {
    for (final mode in MenuBarDisplayMode.values) {
      if (mode.name == raw) return mode;
    }
    return MenuBarDisplayMode.percentage;
  }
}
