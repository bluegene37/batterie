// Gene - Dec, 26, 2026: pure-Dart alarm state machine with bidirectional rules, thermal alerts, per-rule hysteresis, critical-override snooze, and Quiet Hours

import '../models/alarm_state.dart';
import '../models/battery_info.dart';
import '../models/quiet_hours_config.dart';
import '../models/threshold_rule.dart';

enum AlarmAction {
  none,
  startTakeover,
  startGentle,
  startVisualOnly,
  stop,
}

class AlarmEvaluation {
  final AlarmAction action;
  final AlarmState nextState;
  final ThresholdRule? triggeredRule;
  final ThresholdRule? autoDisarmedRule;
  final ThresholdRule? pausedSkippedRule;
  final bool pauseCleared;

  const AlarmEvaluation({
    required this.action,
    required this.nextState,
    this.triggeredRule,
    this.autoDisarmedRule,
    this.pausedSkippedRule,
    this.pauseCleared = false,
  });
}

class AlarmEngine {
  static const int hysteresisBuffer = 2;

  final DateTime Function() _clock;
  final Set<String> _dismissedRuleIds = {};
  final Set<String> _pauseLoggedRuleIds = {};
  AlarmState _state = AlarmState.idle();
  PauseState _pauseState = PauseState.none;

  AlarmEngine({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  AlarmState get state => _state;
  PauseState get pauseState => _pauseState;
  Set<String> get dismissedRuleIds => Set.unmodifiable(_dismissedRuleIds);

  bool isPausedNow() => _pauseState.isPausedAt(_clock());

  void setPauseState(PauseState pauseState) {
    _pauseState = pauseState;
    if (!pauseState.isPausedAt(_clock())) {
      _pauseLoggedRuleIds.clear();
    }
  }

  void clearPause() {
    _pauseState = PauseState.none;
    _pauseLoggedRuleIds.clear();
  }

  AlarmEvaluation evaluate({
    required BatteryInfo info,
    required List<ThresholdRule> rules,
    required QuietHoursConfig quietHours,
  }) {
    final now = _clock();

    // Desktop / AC machine without an internal battery never rings battery rules.
    if (!info.hasBattery) {
      _dismissedRuleIds.clear();
      if (_state.status != AlarmStatus.idle) {
        final previous = _state.triggeredRule;
        _state = AlarmState.idle();
        return AlarmEvaluation(
          action: AlarmAction.stop,
          nextState: _state,
          autoDisarmedRule: previous,
        );
      }
      return AlarmEvaluation(action: AlarmAction.none, nextState: _state);
    }

    // Clear "pause until unplugged" as soon as battery starts discharging.
    bool pauseCleared = false;
    if (_pauseState.pauseUntilUnplugged && info.isDischarging) {
      _pauseState = PauseState.none;
      _pauseLoggedRuleIds.clear();
      pauseCleared = true;
    } else if (_pauseState.pausedUntil != null &&
        !now.isBefore(_pauseState.pausedUntil!)) {
      _pauseState = PauseState.none;
      _pauseLoggedRuleIds.clear();
      pauseCleared = true;
    }

    // Clear dismissed rules that have recovered past hysteresis or power flipped.
    _updateHysteresis(info, rules);

    // Check auto-disarm for currently active or snoozed rule.
    if (_state.status != AlarmStatus.idle) {
      final activeRule = _state.triggeredRule;
      final stillExists = activeRule != null &&
          rules.any((r) => r.id == activeRule.id && r.isEnabled);
      if (activeRule == null ||
          !stillExists ||
          _shouldAutoDisarm(activeRule, info)) {
        final disarmed = activeRule;
        _state = AlarmState.idle();
        return AlarmEvaluation(
          action: AlarmAction.stop,
          nextState: _state,
          autoDisarmedRule: disarmed,
          pauseCleared: pauseCleared,
        );
      }
    }

    // Meeting Mode / temporary pause suppresses new alarms and silences active ones.
    if (_pauseState.isPausedAt(now)) {
      if (_state.isActive) {
        _state = AlarmState.idle();
        return AlarmEvaluation(
          action: AlarmAction.stop,
          nextState: _state,
          pauseCleared: pauseCleared,
        );
      }
      final candidate = _findBestMatchingRule(info, rules);
      ThresholdRule? skipped;
      if (candidate != null && _pauseLoggedRuleIds.add(candidate.id)) {
        skipped = candidate;
      }
      return AlarmEvaluation(
        action: AlarmAction.none,
        nextState: _state,
        pausedSkippedRule: skipped,
        pauseCleared: pauseCleared,
      );
    }

    final candidate = _findBestMatchingRule(info, rules);

    // Snoozed state: expire on time OR break through for a strictly more critical rule.
    if (_state.isSnoozed) {
      final snoozeUntil = _state.snoozeUntil;
      if (snoozeUntil != null && !now.isBefore(snoozeUntil)) {
        _state = AlarmState.idle();
      } else if (candidate != null &&
          _isStrictlyMoreCritical(candidate, _state.triggeredRule)) {
        return _triggerRule(candidate, quietHours, now, pauseCleared: pauseCleared);
      } else {
        return AlarmEvaluation(
          action: AlarmAction.none,
          nextState: _state,
          pauseCleared: pauseCleared,
        );
      }
    }

    // Already ringing or showing a gentle alert: only escalate if a more critical rule matched.
    if (_state.isActive) {
      if (candidate != null &&
          candidate.id != _state.triggeredRule?.id &&
          _isStrictlyMoreCritical(candidate, _state.triggeredRule)) {
        return _triggerRule(candidate, quietHours, now, pauseCleared: pauseCleared);
      }
      return AlarmEvaluation(
        action: AlarmAction.none,
        nextState: _state,
        pauseCleared: pauseCleared,
      );
    }

    if (candidate == null) {
      return AlarmEvaluation(
        action: AlarmAction.none,
        nextState: _state,
        pauseCleared: pauseCleared,
      );
    }

    return _triggerRule(candidate, quietHours, now, pauseCleared: pauseCleared);
  }

  AlarmState snooze(int minutes) {
    if (!_state.isActive) return _state;
    final until = _clock().add(Duration(minutes: minutes));
    _state = _state.toSnoozed(until);
    return _state;
  }

  AlarmState dismiss() {
    if (_state.triggeredRule != null) {
      _dismissedRuleIds.add(_state.triggeredRule!.id);
    }
    _state = AlarmState.idle();
    return _state;
  }

  void simulateSnoozeExpired() {
    if (_state.isSnoozed) {
      _state = _state.toSnoozed(_clock().subtract(const Duration(seconds: 1)));
    }
  }

  void resetAll() {
    _dismissedRuleIds.clear();
    _pauseLoggedRuleIds.clear();
    _state = AlarmState.idle();
    _pauseState = PauseState.none;
  }

  void _updateHysteresis(BatteryInfo info, List<ThresholdRule> rules) {
    final ruleById = {for (final r in rules) r.id: r};
    final toRemove = <String>[];

    for (final id in _dismissedRuleIds) {
      final rule = ruleById[id];
      if (rule == null) {
        toRemove.add(id);
        continue;
      }
      switch (rule.type) {
        case ThresholdType.lowBattery:
          if (info.isOnAcPower ||
              info.percentage >= rule.percentage + hysteresisBuffer) {
            toRemove.add(id);
          }
          break;
        case ThresholdType.highBattery:
          if (info.isDischarging ||
              info.percentage <= rule.percentage - hysteresisBuffer) {
            toRemove.add(id);
          }
          break;
        case ThresholdType.highTemperature:
          final temp = info.temperatureCelsius;
          if (temp != null && temp <= rule.percentage - hysteresisBuffer) {
            toRemove.add(id);
          }
          break;
      }
    }

    _dismissedRuleIds.removeAll(toRemove);
  }

  bool _shouldAutoDisarm(ThresholdRule rule, BatteryInfo info) {
    switch (rule.type) {
      case ThresholdType.lowBattery:
        return info.isOnAcPower;
      case ThresholdType.highBattery:
        return info.isDischarging;
      case ThresholdType.highTemperature:
        final temp = info.temperatureCelsius;
        return temp != null && temp <= rule.percentage - hysteresisBuffer;
    }
  }

  ThresholdRule? _findBestMatchingRule(
    BatteryInfo info,
    List<ThresholdRule> rules,
  ) {
    ThresholdRule? bestLow;
    ThresholdRule? bestHigh;
    ThresholdRule? bestTemp;

    for (final rule in rules) {
      if (!rule.isEnabled || _dismissedRuleIds.contains(rule.id)) continue;

      switch (rule.type) {
        case ThresholdType.lowBattery:
          if (info.isDischarging && info.percentage <= rule.percentage) {
            if (bestLow == null || rule.percentage < bestLow.percentage) {
              bestLow = rule;
            }
          }
          break;
        case ThresholdType.highBattery:
          if (info.isOnAcPower && info.percentage >= rule.percentage) {
            if (bestHigh == null || rule.percentage > bestHigh.percentage) {
              bestHigh = rule;
            }
          }
          break;
        case ThresholdType.highTemperature:
          final temp = info.temperatureCelsius;
          if (temp != null && temp >= rule.percentage) {
            if (bestTemp == null || rule.percentage > bestTemp.percentage) {
              bestTemp = rule;
            }
          }
          break;
      }
    }

    // Low-battery takeover wins over thermal; thermal wins over gentle/high rules.
    if (bestLow != null && bestLow.urgency == AlarmUrgency.takeover) {
      return bestLow;
    }
    if (bestTemp != null) {
      return bestTemp;
    }
    return bestLow ?? bestHigh;
  }

  bool _isStrictlyMoreCritical(ThresholdRule candidate, ThresholdRule? current) {
    if (current == null) return true;
    if (candidate.id == current.id) return false;

    // A low-battery takeover beats anything except an even lower low-battery rule.
    if (candidate.type == ThresholdType.lowBattery &&
        current.type == ThresholdType.lowBattery) {
      return candidate.percentage < current.percentage;
    }
    if (candidate.type == ThresholdType.highBattery &&
        current.type == ThresholdType.highBattery) {
      return candidate.percentage > current.percentage;
    }
    if (candidate.type == ThresholdType.highTemperature &&
        current.type == ThresholdType.highTemperature) {
      return candidate.percentage > current.percentage;
    }
    if (candidate.type == ThresholdType.lowBattery &&
        candidate.urgency == AlarmUrgency.takeover) {
      return true;
    }
    if (candidate.type == ThresholdType.highTemperature &&
        current.type != ThresholdType.lowBattery) {
      return true;
    }
    return false;
  }

  AlarmEvaluation _triggerRule(
    ThresholdRule rule,
    QuietHoursConfig quietHours,
    DateTime now, {
    required bool pauseCleared,
  }) {
    var effectiveUrgency = rule.urgency;

    if (quietHours.isActiveAt(now)) {
      switch (quietHours.behavior) {
        case QuietHoursBehavior.visualOnly:
          effectiveUrgency = AlarmUrgency.visualOnly;
          break;
        case QuietHoursBehavior.allowCriticalOnly:
          final isCriticalEmergency =
              rule.type == ThresholdType.lowBattery && rule.percentage <= 10;
          if (!isCriticalEmergency) {
            effectiveUrgency = AlarmUrgency.visualOnly;
          }
          break;
      }
    }

    switch (effectiveUrgency) {
      case AlarmUrgency.takeover:
        _state = AlarmState.ringing(rule, effectiveUrgency: effectiveUrgency);
        return AlarmEvaluation(
          action: AlarmAction.startTakeover,
          nextState: _state,
          triggeredRule: rule,
          pauseCleared: pauseCleared,
        );
      case AlarmUrgency.gentle:
        _state = AlarmState.gentle(rule, effectiveUrgency: effectiveUrgency);
        return AlarmEvaluation(
          action: AlarmAction.startGentle,
          nextState: _state,
          triggeredRule: rule,
          pauseCleared: pauseCleared,
        );
      case AlarmUrgency.visualOnly:
        _state = AlarmState.gentle(rule, effectiveUrgency: effectiveUrgency);
        return AlarmEvaluation(
          action: AlarmAction.startVisualOnly,
          nextState: _state,
          triggeredRule: rule,
          pauseCleared: pauseCleared,
        );
    }
  }
}
