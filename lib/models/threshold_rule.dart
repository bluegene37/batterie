// Gene - Dec, 26, 2026: support low battery, high charge limit, and thermal rules with urgency and automation hooks
enum ThresholdType {
  lowBattery,
  highBattery,
  highTemperature,
}

enum AlarmUrgency {
  takeover,
  gentle,
  visualOnly,
}

// Gene - Dec, 26, 2026: extend ThresholdRule with type, urgency, volume ramp, and optional webhook/shell hooks while keeping v1 JSON compatible
// class ThresholdRule {
//   final String id;
//   final int percentage;
//   final String label;
//   final bool isEnabled;
//   final String soundType;
//   final String? customSoundPath;
//
//   const ThresholdRule({
//     required this.id,
//     required this.percentage,
//     required this.label,
//     this.isEnabled = true,
//     this.soundType = 'siren',
//     this.customSoundPath,
//   });
//
//   Map<String, dynamic> toJson() {
//     return {
//       'id': id,
//       'percentage': percentage,
//       'label': label,
//       'isEnabled': isEnabled,
//       'soundType': soundType,
//       'customSoundPath': customSoundPath,
//     };
//   }
//
//   factory ThresholdRule.fromJson(Map<String, dynamic> json) {
//     return ThresholdRule(
//       id: json['id'] as String,
//       percentage: (json['percentage'] as num).toInt(),
//       label: json['label'] as String? ?? 'Threshold',
//       isEnabled: json['isEnabled'] as bool? ?? true,
//       soundType: json['soundType'] as String? ?? 'siren',
//       customSoundPath: json['customSoundPath'] as String?,
//     );
//   }
//
//   ThresholdRule copyWith({
//     String? id,
//     int? percentage,
//     String? label,
//     bool? isEnabled,
//     String? soundType,
//     String? customSoundPath,
//   }) {
//     return ThresholdRule(
//       id: id ?? this.id,
//       percentage: percentage ?? this.percentage,
//       label: label ?? this.label,
//       isEnabled: isEnabled ?? this.isEnabled,
//       soundType: soundType ?? this.soundType,
//       customSoundPath: customSoundPath ?? this.customSoundPath,
//     );
//   }
//
//   @override
//   bool operator ==(Object other) {
//     if (identical(this, other)) return true;
//     return other is ThresholdRule &&
//         other.id == id &&
//         other.percentage == percentage &&
//         other.label == label &&
//         other.isEnabled == isEnabled &&
//         other.soundType == soundType &&
//         other.customSoundPath == customSoundPath;
//   }
//
//   @override
//   int get hashCode =>
//       Object.hash(id, percentage, label, isEnabled, soundType, customSoundPath);
// }
class ThresholdRule {
  final String id;
  final int percentage;
  final String label;
  final bool isEnabled;
  final String soundType;
  final String? customSoundPath;
  final ThresholdType type;
  final AlarmUrgency urgency;
  final bool escalateVolume;
  final String? webhookUrl;
  final String? shellCommand;

  const ThresholdRule({
    required this.id,
    required this.percentage,
    required this.label,
    this.isEnabled = true,
    this.soundType = 'siren',
    this.customSoundPath,
    this.type = ThresholdType.lowBattery,
    this.urgency = AlarmUrgency.takeover,
    this.escalateVolume = false,
    this.webhookUrl,
    this.shellCommand,
  });

  /// Numeric threshold value (% for battery rules, °C for thermal rules).
  int get thresholdValue => percentage;

  String get formattedThreshold =>
      type == ThresholdType.highTemperature ? '$percentage°C' : '$percentage%';

  bool get hasAutomation =>
      (webhookUrl != null && webhookUrl!.trim().isNotEmpty) ||
      (shellCommand != null && shellCommand!.trim().isNotEmpty);

  static ThresholdType _parseType(String? raw) {
    switch (raw) {
      case 'highBattery':
        return ThresholdType.highBattery;
      case 'highTemperature':
        return ThresholdType.highTemperature;
      case 'lowBattery':
      default:
        return ThresholdType.lowBattery;
    }
  }

  static AlarmUrgency _parseUrgency(String? raw, ThresholdType type) {
    switch (raw) {
      case 'takeover':
        return AlarmUrgency.takeover;
      case 'gentle':
        return AlarmUrgency.gentle;
      case 'visualOnly':
        return AlarmUrgency.visualOnly;
      default:
        return type == ThresholdType.highBattery
            ? AlarmUrgency.gentle
            : AlarmUrgency.takeover;
    }
  }

  Map<String, dynamic> toJson({bool includeAutomation = true}) {
    return {
      'id': id,
      'percentage': percentage,
      'label': label,
      'isEnabled': isEnabled,
      'soundType': soundType,
      'customSoundPath': customSoundPath,
      'type': type.name,
      'urgency': urgency.name,
      'escalateVolume': escalateVolume,
      if (includeAutomation) 'webhookUrl': webhookUrl,
      if (includeAutomation) 'shellCommand': shellCommand,
    };
  }

  factory ThresholdRule.fromJson(Map<String, dynamic> json) {
    final type = _parseType(json['type'] as String?);
    return ThresholdRule(
      id: json['id'] as String,
      percentage: (json['percentage'] as num).toInt(),
      label: json['label'] as String? ?? 'Threshold',
      isEnabled: json['isEnabled'] as bool? ?? true,
      soundType: json['soundType'] as String? ?? 'siren',
      customSoundPath: json['customSoundPath'] as String?,
      type: type,
      urgency: _parseUrgency(json['urgency'] as String?, type),
      escalateVolume: json['escalateVolume'] as bool? ?? false,
      webhookUrl: json['webhookUrl'] as String?,
      shellCommand: json['shellCommand'] as String?,
    );
  }

  ThresholdRule copyWith({
    String? id,
    int? percentage,
    String? label,
    bool? isEnabled,
    String? soundType,
    String? customSoundPath,
    bool clearCustomSoundPath = false,
    ThresholdType? type,
    AlarmUrgency? urgency,
    bool? escalateVolume,
    String? webhookUrl,
    bool clearWebhookUrl = false,
    String? shellCommand,
    bool clearShellCommand = false,
  }) {
    return ThresholdRule(
      id: id ?? this.id,
      percentage: percentage ?? this.percentage,
      label: label ?? this.label,
      isEnabled: isEnabled ?? this.isEnabled,
      soundType: soundType ?? this.soundType,
      customSoundPath:
          clearCustomSoundPath ? null : (customSoundPath ?? this.customSoundPath),
      type: type ?? this.type,
      urgency: urgency ?? this.urgency,
      escalateVolume: escalateVolume ?? this.escalateVolume,
      webhookUrl: clearWebhookUrl ? null : (webhookUrl ?? this.webhookUrl),
      shellCommand:
          clearShellCommand ? null : (shellCommand ?? this.shellCommand),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ThresholdRule &&
        other.id == id &&
        other.percentage == percentage &&
        other.label == label &&
        other.isEnabled == isEnabled &&
        other.soundType == soundType &&
        other.customSoundPath == customSoundPath &&
        other.type == type &&
        other.urgency == urgency &&
        other.escalateVolume == escalateVolume &&
        other.webhookUrl == webhookUrl &&
        other.shellCommand == shellCommand;
  }

  @override
  int get hashCode => Object.hash(
        id,
        percentage,
        label,
        isEnabled,
        soundType,
        customSoundPath,
        type,
        urgency,
        escalateVolume,
        webhookUrl,
        shellCommand,
      );
}
