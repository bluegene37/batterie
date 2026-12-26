import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
// Gene - Dec, 26, 2026: support low/high/thermal rule types, urgency, profiles, volume ramp, and optional webhook/shell automation
import '../../models/rule_presets.dart';
import '../../models/threshold_rule.dart';
import '../../services/alarm_service.dart';
import '../../services/settings_service.dart';
import '../../theme/app_theme.dart';
import 'paper_surface.dart';

typedef ThresholdAddCallback = void Function(
  int percentage,
  String label,
  String soundType,
  String? customSoundPath,
);

typedef ThresholdAddFullCallback = void Function(ThresholdRule rule);
typedef SoundPreviewCallback = void Function(String soundType, String? customPath);

class ThresholdList extends StatelessWidget {
  final List<ThresholdRule> rules;
  final String defaultSound;
  final String? defaultCustomSoundPath;
  final ThresholdAddCallback onAdd;
  final ThresholdAddFullCallback? onAddRule;
  final ValueChanged<RuleProfile>? onApplyProfile;
  final Function(ThresholdRule rule) onUpdate;
  final Function(String id) onDelete;
  final SoundPreviewCallback onPreview;
  final bool allowShellCommands;

  const ThresholdList({
    super.key,
    required this.rules,
    required this.onAdd,
    required this.onUpdate,
    required this.onDelete,
    required this.onPreview,
    this.onAddRule,
    this.onApplyProfile,
    this.defaultSound = 'siren',
    this.defaultCustomSoundPath,
    this.allowShellCommands = true,
  });

  void _showAddDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => _ThresholdEditorDialog(
        title: 'Add Battery Alarm Threshold',
        confirmLabel: 'Add Threshold',
        initialPercentage: 15,
        initialLabel: 'Low Alert',
        initialSound: defaultSound,
        initialCustomPath: defaultCustomSoundPath,
        initialType: ThresholdType.lowBattery,
        initialUrgency: AlarmUrgency.takeover,
        initialEscalate: false,
        allowShellCommands: allowShellCommands,
        onPreview: onPreview,
        onConfirm: (rule) {
          if (onAddRule != null) {
            onAddRule!(rule);
          } else {
            onAdd(rule.percentage, rule.label, rule.soundType, rule.customSoundPath);
          }
        },
      ),
    );
  }

  void _showEditDialog(BuildContext context, ThresholdRule rule) {
    showDialog(
      context: context,
      builder: (ctx) => _ThresholdEditorDialog(
        title: 'Edit Threshold',
        confirmLabel: 'Save',
        initialId: rule.id,
        initialPercentage: rule.percentage,
        initialLabel: rule.label,
        initialSound: rule.soundType,
        initialCustomPath: rule.customSoundPath,
        initialType: rule.type,
        initialUrgency: rule.urgency,
        initialEscalate: rule.escalateVolume,
        initialWebhookUrl: rule.webhookUrl,
        initialShellCommand: rule.shellCommand,
        initialEnabled: rule.isEnabled,
        allowShellCommands: allowShellCommands,
        onPreview: onPreview,
        onConfirm: (updated) {
          onUpdate(updated);
        },
      ),
    );
  }

  Color _badgeColorForRule(ThresholdRule rule, BatteryStatusColors status, ThemeData theme) {
    if (!rule.isEnabled) return theme.colorScheme.onSurfaceVariant;
    switch (rule.type) {
      case ThresholdType.lowBattery:
        return rule.percentage <= 10 ? status.critical : status.warning;
      case ThresholdType.highBattery:
        return status.chargeLimit;
      case ThresholdType.highTemperature:
        return status.thermal;
    }
  }

  String _typeChipText(ThresholdRule rule) {
    switch (rule.type) {
      case ThresholdType.lowBattery:
        return 'Low';
      case ThresholdType.highBattery:
        return 'Charge';
      case ThresholdType.highTemperature:
        return 'Thermal';
    }
  }

  String _urgencyLabel(AlarmUrgency urgency) {
    switch (urgency) {
      case AlarmUrgency.takeover:
        return 'Takeover';
      case AlarmUrgency.gentle:
        return 'Gentle';
      case AlarmUrgency.visualOnly:
        return 'Visual';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = BatteryStatusColors.of(context);

    return PaperSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.notifications_active_outlined,
                      color: theme.colorScheme.primary,
                      size: 17,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Alarm Thresholds',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onApplyProfile != null) ...[
                      PopupMenuButton<RuleProfile>(
                        tooltip: 'Apply preset profile',
                        onSelected: onApplyProfile,
                        itemBuilder: (ctx) => [
                          for (final profile in RuleProfile.builtIn)
                            PopupMenuItem(
                              value: profile,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    profile.name,
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    profile.summary,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                            border: Border.all(color: theme.colorScheme.outline),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.tune_rounded,
                                size: 13,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Presets',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    FilledButton.icon(
                      onPressed: () => _showAddDialog(context),
                      icon: const Icon(Icons.add, size: 14),
                      label: const Text('Add Threshold'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Low battery, charge-limit unplug, and thermal rules with per-rule sounds and optional automation.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          if (rules.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16.0),
              child: Center(
                child: Text(
                  'No thresholds set. Click "Add Threshold" above.',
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
              itemCount: rules.length,
              separatorBuilder: (context, index) => Divider(
                height: 10,
                color: theme.dividerTheme.color,
              ),
              itemBuilder: (context, index) {
                final rule = rules[index];
                final badgeColor = _badgeColorForRule(rule, status, theme);

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3.0),
                  child: Row(
                    children: [
                      Container(
                        constraints: const BoxConstraints(minWidth: 46, minHeight: 28),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: rule.isEnabled ? 0.13 : 0.06),
                          borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                          border: Border.all(
                            color: badgeColor.withValues(alpha: rule.isEnabled ? 0.38 : 0.18),
                            width: 1.0,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          rule.formattedThreshold,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: badgeColor,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 5,
                              runSpacing: 2,
                              children: [
                                Text(
                                  rule.label,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: rule.isEnabled
                                        ? null
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                _RuleTag(
                                  text: _typeChipText(rule),
                                  color: badgeColor,
                                ),
                                if (rule.urgency != AlarmUrgency.takeover)
                                  _RuleTag(
                                    text: _urgencyLabel(rule.urgency),
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                if (rule.hasAutomation)
                                  Icon(
                                    Icons.bolt_rounded,
                                    size: 13,
                                    color: theme.colorScheme.primary,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 1),
                            Text(
                              'Alarm: ${AlarmService.describeSound(rule.soundType, rule.customSoundPath)}',
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 15),
                        tooltip: 'Edit threshold',
                        visualDensity: VisualDensity.compact,
                        splashRadius: 14,
                        onPressed: () => _showEditDialog(context, rule),
                      ),
                      Transform.scale(
                        scale: 0.78,
                        child: MergeSemantics(
                          child: Semantics(
                            label: 'Enable ${rule.label} threshold',
                            child: Switch(
                              value: rule.isEnabled,
                              onChanged: (val) {
                                onUpdate(rule.copyWith(isEnabled: val));
                              },
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 15),
                        tooltip: 'Delete threshold',
                        visualDensity: VisualDensity.compact,
                        splashRadius: 14,
                        onPressed: () => onDelete(rule.id),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _RuleTag extends StatelessWidget {
  final String text;
  final Color color;

  const _RuleTag({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _ThresholdEditorDialog extends StatefulWidget {
  final String title;
  final String confirmLabel;
  final String? initialId;
  final int initialPercentage;
  final String initialLabel;
  final String initialSound;
  final String? initialCustomPath;
  final ThresholdType initialType;
  final AlarmUrgency initialUrgency;
  final bool initialEscalate;
  final String? initialWebhookUrl;
  final String? initialShellCommand;
  final bool initialEnabled;
  final bool allowShellCommands;
  final SoundPreviewCallback onPreview;
  final ValueChanged<ThresholdRule> onConfirm;

  const _ThresholdEditorDialog({
    required this.title,
    required this.confirmLabel,
    this.initialId,
    required this.initialPercentage,
    required this.initialLabel,
    required this.initialSound,
    required this.initialCustomPath,
    required this.initialType,
    required this.initialUrgency,
    required this.initialEscalate,
    this.initialWebhookUrl,
    this.initialShellCommand,
    this.initialEnabled = true,
    required this.allowShellCommands,
    required this.onPreview,
    required this.onConfirm,
  });

  @override
  State<_ThresholdEditorDialog> createState() => _ThresholdEditorDialogState();
}

class _ThresholdEditorDialogState extends State<_ThresholdEditorDialog> {
  late int _value;
  late String _sound;
  String? _customPath;
  late ThresholdType _type;
  late AlarmUrgency _urgency;
  late bool _escalateVolume;
  late final TextEditingController _labelController;
  late final TextEditingController _webhookController;
  late final TextEditingController _shellController;
  int _pickerResetCount = 0;
  bool _showAutomation = false;

  int get _minValue => switch (_type) {
        ThresholdType.lowBattery => 1,
        ThresholdType.highBattery => 50,
        ThresholdType.highTemperature => 30,
      };

  int get _maxValue => switch (_type) {
        ThresholdType.lowBattery => 99,
        ThresholdType.highBattery => 100,
        ThresholdType.highTemperature => 65,
      };

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
    _value = widget.initialPercentage.clamp(_minValue, _maxValue);
    _sound = AlarmService.normalizeSoundType(widget.initialSound);
    _customPath = widget.initialCustomPath;
    _urgency = widget.initialUrgency;
    _escalateVolume = widget.initialEscalate;
    _labelController = TextEditingController(text: widget.initialLabel);
    _webhookController = TextEditingController(text: widget.initialWebhookUrl ?? '');
    _shellController = TextEditingController(text: widget.initialShellCommand ?? '');
    _showAutomation = (widget.initialWebhookUrl?.isNotEmpty ?? false) ||
        (widget.initialShellCommand?.isNotEmpty ?? false);
  }

  @override
  void dispose() {
    _labelController.dispose();
    _webhookController.dispose();
    _shellController.dispose();
    super.dispose();
  }

  void _step(int delta) {
    setState(() => _value = (_value + delta).clamp(_minValue, _maxValue));
  }

  void _switchType(ThresholdType next) {
    if (next == _type) return;
    setState(() {
      _type = next;
      switch (next) {
        case ThresholdType.lowBattery:
          _value = _value.clamp(1, 99);
          if (_value > 50) _value = 15;
          _urgency = AlarmUrgency.takeover;
          break;
        case ThresholdType.highBattery:
          _value = 80;
          _urgency = AlarmUrgency.gentle;
          if (_sound == 'siren') _sound = 'chime';
          if (_labelController.text == 'Low Alert') {
            _labelController.text = 'Unplug Charger';
          }
          break;
        case ThresholdType.highTemperature:
          _value = 42;
          _urgency = AlarmUrgency.takeover;
          if (_labelController.text == 'Low Alert') {
            _labelController.text = 'High Battery Temp';
          }
          break;
      }
      _pickerResetCount++;
    });
  }

  Future<void> _pickCustomAudio() async {
    final previousSound = _sound;
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['mp3', 'wav', 'm4a', 'aac', 'aif', 'aiff'],
      );
      if (!mounted) return;
      if (file != null) {
        String safePath;
        try {
          final bytes = await file.readAsBytes();
          safePath = await SettingsService.copyCustomSoundBytes(file.name, bytes);
        } catch (_) {
          if (file.path != null) {
            safePath = await SettingsService.copyCustomSoundFile(file.path!);
          } else {
            safePath = file.name;
          }
        }
        if (!mounted) return;
        setState(() {
          _sound = 'custom';
          _customPath = safePath;
          _pickerResetCount++;
        });
      } else if (_customPath == null) {
        setState(() {
          _sound = previousSound;
          _pickerResetCount++;
        });
      } else {
        setState(() {
          _sound = 'custom';
          _pickerResetCount++;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sound = previousSound;
        _pickerResetCount++;
      });
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('Could not open file picker: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final customPathForSound = _sound == 'custom' ? _customPath : null;
    final unit = _type == ThresholdType.highTemperature ? '°C' : '%';
    final triggerPrompt = switch (_type) {
      ThresholdType.lowBattery => 'Trigger when draining <=:',
      ThresholdType.highBattery => 'Trigger when charging >=:',
      ThresholdType.highTemperature => 'Trigger when temp >=:',
    };

    return AlertDialog(
      title: Text(
        widget.title,
        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<ThresholdType>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: ThresholdType.lowBattery,
                    label: Text('Low %', style: TextStyle(fontSize: 11)),
                  ),
                  ButtonSegment(
                    value: ThresholdType.highBattery,
                    label: Text('Charge %', style: TextStyle(fontSize: 11)),
                  ),
                  ButtonSegment(
                    value: ThresholdType.highTemperature,
                    label: Text('Temp °C', style: TextStyle(fontSize: 11)),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (set) => _switchType(set.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _labelController,
                decoration: const InputDecoration(
                  labelText: 'Label',
                  hintText: 'e.g. Warning, Unplug at 80%',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      triggerPrompt,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                      border: Border.all(
                        color: theme.colorScheme.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      '$_value$unit',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Decrease percentage',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.remove, size: 16),
                    onPressed: _value > _minValue ? () => _step(-1) : null,
                  ),
                  Expanded(
                    child: Slider(
                      value: _value.toDouble(),
                      min: _minValue.toDouble(),
                      max: _maxValue.toDouble(),
                      divisions: _maxValue - _minValue,
                      label: '$_value$unit',
                      onChanged: (val) => setState(() => _value = val.round()),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Increase percentage',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.add, size: 16),
                    onPressed: _value < _maxValue ? () => _step(1) : null,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Alert Mode',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              SegmentedButton<AlarmUrgency>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: AlarmUrgency.takeover,
                    label: Text('Takeover', style: TextStyle(fontSize: 11)),
                  ),
                  ButtonSegment(
                    value: AlarmUrgency.gentle,
                    label: Text('Gentle', style: TextStyle(fontSize: 11)),
                  ),
                  ButtonSegment(
                    value: AlarmUrgency.visualOnly,
                    label: Text('Visual', style: TextStyle(fontSize: 11)),
                  ),
                ],
                selected: {_urgency},
                onSelectionChanged: (s) => setState(() => _urgency = s.first),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('dialog_sound_${_sound}_${_customPath ?? ""}_$_pickerResetCount'),
                initialValue: _sound,
                isDense: true,
                isExpanded: true,
                style: theme.textTheme.bodyMedium,
                decoration: const InputDecoration(
                  labelText: 'Alarm Sound',
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                ),
                items: [
                  for (final entry in AlarmService.presetLabels.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value, overflow: TextOverflow.ellipsis),
                    ),
                  const DropdownMenuItem(
                    value: 'custom',
                    child: Text('Custom Audio File…', overflow: TextOverflow.ellipsis),
                  ),
                ],
                onChanged: (val) {
                  if (val == null) return;
                  if (val == 'custom') {
                    _pickCustomAudio();
                  } else {
                    setState(() => _sound = val);
                  }
                },
              ),
              if (_sound == 'custom') ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.audio_file, size: 15),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _customPath != null
                            ? AlarmService.describeSound('custom', _customPath)
                            : 'No file selected (will use siren)',
                        style: theme.textTheme.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      onPressed: _pickCustomAudio,
                      child: const Text('Change File'),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Escalate volume over 15s',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  Transform.scale(
                    scale: 0.78,
                    child: Switch(
                      value: _escalateVolume,
                      onChanged: (v) => setState(() => _escalateVolume = v),
                    ),
                  ),
                ],
              ),
              const Divider(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => setState(() => _showAutomation = !_showAutomation),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(
                              Icons.bolt_rounded,
                              size: 15,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                'Automation (Webhook / Shell)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        _showAutomation
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
              if (_showAutomation) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _webhookController,
                  decoration: const InputDecoration(
                    labelText: 'Webhook URL (optional POST JSON)',
                    hintText: 'https://hooks.example.com/battery',
                  ),
                ),
                if (widget.allowShellCommands) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _shellController,
                    decoration: const InputDecoration(
                      labelText: 'Shell command (optional)',
                      hintText: 'e.g. say "Battery at {{percentage}}%"',
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Variables: {{percentage}}, {{label}}, {{watts}}, {{temp}}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 10.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        OutlinedButton.icon(
          onPressed: () => widget.onPreview(_sound, customPathForSound),
          icon: const Icon(Icons.play_arrow_rounded, size: 15),
          label: const Text('Preview'),
          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 4),
            FilledButton(
              onPressed: () {
                final webhook = _webhookController.text.trim();
                final shell = _shellController.text.trim();
                final rule = ThresholdRule(
                  id: widget.initialId ??
                      'rule_${DateTime.now().millisecondsSinceEpoch}',
                  percentage: _value,
                  label: _labelController.text.trim().isEmpty
                      ? '$_value$unit Alert'
                      : _labelController.text.trim(),
                  isEnabled: widget.initialEnabled,
                  soundType: _sound,
                  customSoundPath: customPathForSound,
                  type: _type,
                  urgency: _urgency,
                  escalateVolume: _escalateVolume,
                  webhookUrl: webhook.isEmpty ? null : webhook,
                  shellCommand:
                      (widget.allowShellCommands && shell.isNotEmpty) ? shell : null,
                );
                widget.onConfirm(rule);
                Navigator.of(context).pop();
              },
              child: Text(widget.confirmLabel),
            ),
          ],
        ),
      ],
    );
  }
}
