// Gene - Dec, 26, 2026: 24h telemetry sample, activity log entry, and session insights models

class PowerSample {
  final int timestampMs;
  final int percentage;
  final double? powerWatts;
  final bool isCharging;
  final double? temperatureCelsius;

  const PowerSample({
    required this.timestampMs,
    required this.percentage,
    this.powerWatts,
    required this.isCharging,
    this.temperatureCelsius,
  });

  DateTime get timestamp => DateTime.fromMillisecondsSinceEpoch(timestampMs);

  Map<String, dynamic> toJson() {
    return {
      't': timestampMs,
      'p': percentage,
      if (powerWatts != null) 'w': double.parse(powerWatts!.toStringAsFixed(2)),
      'c': isCharging,
      if (temperatureCelsius != null)
        'temp': double.parse(temperatureCelsius!.toStringAsFixed(1)),
    };
  }

  factory PowerSample.fromJson(Map<String, dynamic> json) {
    return PowerSample(
      timestampMs: (json['t'] as num).toInt(),
      percentage: (json['p'] as num).toInt().clamp(0, 100),
      powerWatts: (json['w'] as num?)?.toDouble(),
      isCharging: json['c'] as bool? ?? false,
      temperatureCelsius: (json['temp'] as num?)?.toDouble(),
    );
  }
}

enum AlarmLogType {
  triggered,
  gentleAlert,
  snoozed,
  dismissed,
  autoDisarmed,
  pausedSkipped,
  automationOk,
  automationError;

  static AlarmLogType fromName(String? raw) {
    for (final v in AlarmLogType.values) {
      if (v.name == raw) return v;
    }
    return AlarmLogType.triggered;
  }
}

class AlarmLogEntry {
  final int timestampMs;
  final AlarmLogType type;
  final String ruleLabel;
  final int percentage;
  final String detail;

  const AlarmLogEntry({
    required this.timestampMs,
    required this.type,
    required this.ruleLabel,
    required this.percentage,
    required this.detail,
  });

  DateTime get timestamp => DateTime.fromMillisecondsSinceEpoch(timestampMs);

  Map<String, dynamic> toJson() {
    return {
      't': timestampMs,
      'type': type.name,
      'ruleLabel': ruleLabel,
      'percentage': percentage,
      'detail': detail,
    };
  }

  factory AlarmLogEntry.fromJson(Map<String, dynamic> json) {
    return AlarmLogEntry(
      timestampMs: (json['t'] as num).toInt(),
      type: AlarmLogType.fromName(json['type'] as String?),
      ruleLabel: json['ruleLabel'] as String? ?? 'Alert',
      percentage: (json['percentage'] as num?)?.toInt() ?? 0,
      detail: json['detail'] as String? ?? '',
    );
  }
}

class SessionInsights {
  final double? drainRatePercentPerHour;
  final double? averageWatts;
  final Duration? estimatedFullRuntime;
  final Duration? sessionDuration;
  final bool isChargingSession;
  final int totalTriggers24h;

  const SessionInsights({
    this.drainRatePercentPerHour,
    this.averageWatts,
    this.estimatedFullRuntime,
    this.sessionDuration,
    this.isChargingSession = false,
    this.totalTriggers24h = 0,
  });

  static const SessionInsights empty = SessionInsights();
}
