// Gene - Dec, 26, 2026: built-in rule profiles for quick setup (Balanced, Longevity 20-80%, Travel)

import 'threshold_rule.dart';

class RuleProfile {
  final String id;
  final String name;
  final String summary;
  final List<ThresholdRule> rules;

  const RuleProfile({
    required this.id,
    required this.name,
    required this.summary,
    required this.rules,
  });

  static const List<RuleProfile> builtIn = [
    RuleProfile(
      id: 'balanced',
      name: 'Balanced Guardian',
      summary: '20% gentle warning and 10% full alarm takeover',
      rules: [
        ThresholdRule(
          id: 'profile-balanced-20',
          percentage: 20,
          label: 'Warning',
          isEnabled: true,
          soundType: 'bell',
          type: ThresholdType.lowBattery,
          urgency: AlarmUrgency.gentle,
        ),
        ThresholdRule(
          id: 'profile-balanced-10',
          percentage: 10,
          label: 'Critical Alert',
          isEnabled: true,
          soundType: 'siren',
          type: ThresholdType.lowBattery,
          urgency: AlarmUrgency.takeover,
        ),
      ],
    ),
    RuleProfile(
      id: 'longevity',
      name: 'Battery Longevity (20-80%)',
      summary: 'Keeps cells in the 20-80% sweet spot with unplug alerts',
      rules: [
        ThresholdRule(
          id: 'profile-longevity-80',
          percentage: 80,
          label: 'Unplug Charger',
          isEnabled: true,
          soundType: 'chime',
          type: ThresholdType.highBattery,
          urgency: AlarmUrgency.gentle,
        ),
        ThresholdRule(
          id: 'profile-longevity-25',
          percentage: 25,
          label: 'Low Heads-Up',
          isEnabled: true,
          soundType: 'sonar',
          type: ThresholdType.lowBattery,
          urgency: AlarmUrgency.gentle,
        ),
        ThresholdRule(
          id: 'profile-longevity-15',
          percentage: 15,
          label: 'Plug In Now',
          isEnabled: true,
          soundType: 'siren',
          type: ThresholdType.lowBattery,
          urgency: AlarmUrgency.takeover,
          escalateVolume: true,
        ),
      ],
    ),
    RuleProfile(
      id: 'travel',
      name: 'Travel / Max Runtime',
      summary: 'Early 30% heads-up, 15% warning, and 5% klaxon emergency',
      rules: [
        ThresholdRule(
          id: 'profile-travel-30',
          percentage: 30,
          label: 'Battery Notice',
          isEnabled: true,
          soundType: 'sonar',
          type: ThresholdType.lowBattery,
          urgency: AlarmUrgency.gentle,
        ),
        ThresholdRule(
          id: 'profile-travel-15',
          percentage: 15,
          label: 'Low Warning',
          isEnabled: true,
          soundType: 'digital',
          type: ThresholdType.lowBattery,
          urgency: AlarmUrgency.takeover,
          escalateVolume: true,
        ),
        ThresholdRule(
          id: 'profile-travel-5',
          percentage: 5,
          label: 'Emergency Shutdown Risk',
          isEnabled: true,
          soundType: 'klaxon',
          type: ThresholdType.lowBattery,
          urgency: AlarmUrgency.takeover,
        ),
      ],
    ),
  ];
}
