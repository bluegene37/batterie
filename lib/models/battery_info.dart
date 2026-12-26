enum PowerSource {
  battery,
  ac,
  unknown,
}

// Gene - Dec, 26, 2026: add battery health condition enum and extended hardware telemetry fields
enum BatteryCondition {
  normal,
  fair,
  service,
  unknown,
}

// Gene - Dec, 26, 2026: extend BatteryInfo with desktop detection, power wattage, health, cycles, temp, and OS power saver flags
// class BatteryInfo {
//   final int percentage;
//   final bool isCharging;
//   final PowerSource source;
//   final String? timeRemaining;
//
//   const BatteryInfo({
//     required this.percentage,
//     required this.isCharging,
//     this.source = PowerSource.battery,
//     this.timeRemaining,
//   });
//
//   bool get isDischarging => !isCharging && source != PowerSource.ac;
//
//   String get statusText {
//     final state = isCharging ? 'Charging' : 'Discharging';
//     final remaining = (timeRemaining != null && timeRemaining!.isNotEmpty)
//         ? ' ($timeRemaining remaining)'
//         : '';
//     return '$state ($percentage%)$remaining';
//   }
//
//   BatteryInfo copyWith({
//     int? percentage,
//     bool? isCharging,
//     PowerSource? source,
//     String? timeRemaining,
//   }) {
//     return BatteryInfo(
//       percentage: percentage ?? this.percentage,
//       isCharging: isCharging ?? this.isCharging,
//       source: source ?? this.source,
//       timeRemaining: timeRemaining ?? this.timeRemaining,
//     );
//   }
//
//   @override
//   bool operator ==(Object other) {
//     if (identical(this, other)) return true;
//     return other is BatteryInfo &&
//         other.percentage == percentage &&
//         other.isCharging == isCharging &&
//         other.source == source;
//   }
//
//   @override
//   int get hashCode => Object.hash(percentage, isCharging, source);
// }
class BatteryInfo {
  final int percentage;
  final bool isCharging;
  final PowerSource source;
  final String? timeRemaining;
  final bool hasBattery;
  final bool isFullyCharged;
  final int? timeRemainingMinutes;
  final int? timeToFullMinutes;
  final double? powerWatts;
  final double? voltageVolts;
  final double? amperageAmps;
  final int? adapterWatts;
  final double? healthPercent;
  final int? cycleCount;
  final double? temperatureCelsius;
  final BatteryCondition condition;
  final bool? isBatterySaver;

  const BatteryInfo({
    required this.percentage,
    required this.isCharging,
    this.source = PowerSource.battery,
    this.timeRemaining,
    this.hasBattery = true,
    this.isFullyCharged = false,
    this.timeRemainingMinutes,
    this.timeToFullMinutes,
    this.powerWatts,
    this.voltageVolts,
    this.amperageAmps,
    this.adapterWatts,
    this.healthPercent,
    this.cycleCount,
    this.temperatureCelsius,
    this.condition = BatteryCondition.unknown,
    this.isBatterySaver,
  });

  bool get isDischarging => hasBattery && !isCharging && source != PowerSource.ac;

  bool get isOnAcPower => !hasBattery || isCharging || source == PowerSource.ac;

  String? get formattedWatts {
    final w = powerWatts;
    if (w == null) return null;
    if (w.abs() < 0.05) return '0.0 W';
    final sign = w > 0 ? '+' : '-';
    return '$sign${w.abs().toStringAsFixed(1)} W';
  }

  String get statusText {
    if (!hasBattery) {
      return 'AC Power (No battery)';
    }
    final state = isCharging
        ? (isFullyCharged || percentage >= 100 ? 'Charged' : 'Charging')
        : 'Discharging';
    final remaining = (timeRemaining != null && timeRemaining!.isNotEmpty)
        ? ' ($timeRemaining remaining)'
        : '';
    return '$state ($percentage%)$remaining';
  }

  static String? formatMinutes(int? minutes) {
    if (minutes == null || minutes <= 0 || minutes > 60 * 99) return null;
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return '$h:${m.toString().padLeft(2, '0')}';
  }

  static BatteryCondition parseCondition(String? raw, {double? healthPercent}) {
    switch (raw?.toLowerCase()) {
      case 'normal':
      case 'good':
        return BatteryCondition.normal;
      case 'fair':
        return BatteryCondition.fair;
      case 'service':
      case 'poor':
      case 'check battery':
      case 'replace soon':
      case 'replace now':
        return BatteryCondition.service;
    }
    if (healthPercent != null) {
      if (healthPercent >= 80) return BatteryCondition.normal;
      if (healthPercent >= 65) return BatteryCondition.fair;
      return BatteryCondition.service;
    }
    return BatteryCondition.unknown;
  }

  factory BatteryInfo.fromNativeMap(Map<Object?, Object?> map) {
    final hasBattery = map['hasBattery'] as bool? ?? true;
    final percentage = ((map['percentage'] as num?)?.round() ?? 100).clamp(0, 100);
    final isOnAc = map['isOnAc'] as bool? ?? false;
    final isFullyCharged = map['isFullyCharged'] as bool? ?? false;
    final isCharging = (map['isCharging'] as bool? ?? false) || (isOnAc && isFullyCharged);
    final timeRemMin = (map['timeRemainingMinutes'] as num?)?.round();
    final timeFullMin = (map['timeToFullMinutes'] as num?)?.round();
    final rawTimeRemaining = map['timeRemaining'] as String?;
    final formattedTime = (rawTimeRemaining != null && rawTimeRemaining.isNotEmpty)
        ? rawTimeRemaining
        : formatMinutes(isOnAc ? timeFullMin : timeRemMin);

    final health = (map['healthPercent'] as num?)?.toDouble();
    final clampedHealth = health?.clamp(0.0, 100.0);

    return BatteryInfo(
      hasBattery: hasBattery,
      percentage: hasBattery ? percentage : 100,
      isCharging: hasBattery ? isCharging : true,
      isFullyCharged: isFullyCharged,
      source: !hasBattery
          ? PowerSource.ac
          : (isOnAc ? PowerSource.ac : PowerSource.battery),
      timeRemaining: formattedTime,
      timeRemainingMinutes: timeRemMin,
      timeToFullMinutes: timeFullMin,
      powerWatts: (map['powerWatts'] as num?)?.toDouble(),
      voltageVolts: (map['voltageVolts'] as num?)?.toDouble(),
      amperageAmps: (map['amperageAmps'] as num?)?.toDouble(),
      adapterWatts: (map['adapterWatts'] as num?)?.round(),
      healthPercent: clampedHealth,
      cycleCount: (map['cycleCount'] as num?)?.round(),
      temperatureCelsius: (map['temperatureCelsius'] as num?)?.toDouble(),
      condition: parseCondition(
        map['condition'] as String?,
        healthPercent: clampedHealth,
      ),
      isBatterySaver: map['isBatterySaver'] as bool?,
    );
  }

  BatteryInfo copyWith({
    int? percentage,
    bool? isCharging,
    PowerSource? source,
    String? timeRemaining,
    bool? hasBattery,
    bool? isFullyCharged,
    int? timeRemainingMinutes,
    int? timeToFullMinutes,
    double? powerWatts,
    double? voltageVolts,
    double? amperageAmps,
    int? adapterWatts,
    double? healthPercent,
    int? cycleCount,
    double? temperatureCelsius,
    BatteryCondition? condition,
    bool? isBatterySaver,
  }) {
    return BatteryInfo(
      percentage: percentage ?? this.percentage,
      isCharging: isCharging ?? this.isCharging,
      source: source ?? this.source,
      timeRemaining: timeRemaining ?? this.timeRemaining,
      hasBattery: hasBattery ?? this.hasBattery,
      isFullyCharged: isFullyCharged ?? this.isFullyCharged,
      timeRemainingMinutes: timeRemainingMinutes ?? this.timeRemainingMinutes,
      timeToFullMinutes: timeToFullMinutes ?? this.timeToFullMinutes,
      powerWatts: powerWatts ?? this.powerWatts,
      voltageVolts: voltageVolts ?? this.voltageVolts,
      amperageAmps: amperageAmps ?? this.amperageAmps,
      adapterWatts: adapterWatts ?? this.adapterWatts,
      healthPercent: healthPercent ?? this.healthPercent,
      cycleCount: cycleCount ?? this.cycleCount,
      temperatureCelsius: temperatureCelsius ?? this.temperatureCelsius,
      condition: condition ?? this.condition,
      isBatterySaver: isBatterySaver ?? this.isBatterySaver,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BatteryInfo &&
        other.percentage == percentage &&
        other.isCharging == isCharging &&
        other.source == source &&
        other.hasBattery == hasBattery &&
        other.isFullyCharged == isFullyCharged &&
        other.timeRemaining == timeRemaining &&
        other.powerWatts == powerWatts &&
        other.healthPercent == healthPercent &&
        other.cycleCount == cycleCount &&
        other.temperatureCelsius == temperatureCelsius &&
        other.condition == condition &&
        other.isBatterySaver == isBatterySaver;
  }

  @override
  int get hashCode => Object.hash(
        percentage,
        isCharging,
        source,
        hasBattery,
        isFullyCharged,
        timeRemaining,
        powerWatts,
        healthPercent,
        cycleCount,
        temperatureCelsius,
        condition,
        isBatterySaver,
      );
}
