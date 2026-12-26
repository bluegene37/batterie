import 'threshold_rule.dart';

// Gene - Dec, 26, 2026: add gentleAlert status and effectiveUrgency so gentle/visual rules don't hijack the full window
// enum AlarmStatus {
//   idle,
//   ringing,
//   snoozed,
// }
//
// class AlarmState {
//   final AlarmStatus status;
//   final ThresholdRule? triggeredRule;
//   final DateTime? snoozeUntil;
//
//   const AlarmState({
//     required this.status,
//     this.triggeredRule,
//     this.snoozeUntil,
//   });
//
//   factory AlarmState.idle() {
//     return const AlarmState(status: AlarmStatus.idle);
//   }
//
//   factory AlarmState.ringing(ThresholdRule rule) {
//     return AlarmState(
//       status: AlarmStatus.ringing,
//       triggeredRule: rule,
//     );
//   }
//
//   AlarmState toSnoozed(DateTime until) {
//     return AlarmState(
//       status: AlarmStatus.snoozed,
//       triggeredRule: triggeredRule,
//       snoozeUntil: until,
//     );
//   }
//
//   bool get isRinging => status == AlarmStatus.ringing;
//   bool get isSnoozed => status == AlarmStatus.snoozed;
//
//   @override
//   bool operator ==(Object other) {
//     if (identical(this, other)) return true;
//     return other is AlarmState &&
//         other.status == status &&
//         other.triggeredRule == triggeredRule &&
//         other.snoozeUntil == snoozeUntil;
//   }
//
//   @override
//   int get hashCode => Object.hash(status, triggeredRule, snoozeUntil);
// }
enum AlarmStatus {
  idle,
  ringing,
  gentleAlert,
  snoozed,
}

class AlarmState {
  final AlarmStatus status;
  final ThresholdRule? triggeredRule;
  final DateTime? snoozeUntil;
  final AlarmUrgency? effectiveUrgency;

  const AlarmState({
    required this.status,
    this.triggeredRule,
    this.snoozeUntil,
    this.effectiveUrgency,
  });

  factory AlarmState.idle() {
    return const AlarmState(status: AlarmStatus.idle);
  }

  factory AlarmState.ringing(
    ThresholdRule rule, {
    AlarmUrgency? effectiveUrgency,
  }) {
    return AlarmState(
      status: AlarmStatus.ringing,
      triggeredRule: rule,
      effectiveUrgency: effectiveUrgency ?? rule.urgency,
    );
  }

  factory AlarmState.gentle(
    ThresholdRule rule, {
    AlarmUrgency? effectiveUrgency,
  }) {
    return AlarmState(
      status: AlarmStatus.gentleAlert,
      triggeredRule: rule,
      effectiveUrgency: effectiveUrgency ?? rule.urgency,
    );
  }

  AlarmState toSnoozed(DateTime until) {
    return AlarmState(
      status: AlarmStatus.snoozed,
      triggeredRule: triggeredRule,
      snoozeUntil: until,
      effectiveUrgency: effectiveUrgency,
    );
  }

  bool get isRinging => status == AlarmStatus.ringing;
  bool get isGentleAlert => status == AlarmStatus.gentleAlert;
  bool get isSnoozed => status == AlarmStatus.snoozed;
  bool get isActive => isRinging || isGentleAlert;

  Duration? remainingSnooze(DateTime now) {
    if (!isSnoozed || snoozeUntil == null) return null;
    final diff = snoozeUntil!.difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AlarmState &&
        other.status == status &&
        other.triggeredRule == triggeredRule &&
        other.snoozeUntil == snoozeUntil &&
        other.effectiveUrgency == effectiveUrgency;
  }

  @override
  int get hashCode =>
      Object.hash(status, triggeredRule, snoozeUntil, effectiveUrgency);
}
