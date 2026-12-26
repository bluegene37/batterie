import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../services/alarm_service.dart';
import '../../services/settings_service.dart';
import '../../theme/app_theme.dart';
import 'paper_surface.dart';

// Gene - Dec, 26, 2026: fix dropdown floating-label collision with clean external label, add critical mute override toggle, and hide auto-update toggle on Store builds
class AudioSettingsCard extends StatefulWidget {
  final String selectedSound;
  final String? customSoundPath;
  final double volume;
  final int snoozeMinutes;
  final int repeatCount;
  final bool isTesting;
  final Function(String sound) onSoundChanged;
  final Function(String? path) onCustomPathChanged;
  final Function(double volume) onVolumeChanged;
  final Function(int minutes) onSnoozeChanged;
  final Function(int count) onRepeatCountChanged;
  final VoidCallback onTestAlarm;
  final bool autoUpdateEnabled;
  final ValueChanged<bool>? onAutoUpdateChanged;
  final VoidCallback? onCheckForUpdates;
  final bool isCheckingUpdates;
  final bool criticalMuteOverride;
  final ValueChanged<bool>? onCriticalMuteOverrideChanged;
  final bool isStoreBuild;

  static const List<int> supportedRepeatCounts = [1, 2, 3, 5, 10, 0];

  const AudioSettingsCard({
    super.key,
    required this.selectedSound,
    this.customSoundPath,
    required this.volume,
    required this.snoozeMinutes,
    required this.repeatCount,
    required this.isTesting,
    required this.onSoundChanged,
    required this.onCustomPathChanged,
    required this.onVolumeChanged,
    required this.onSnoozeChanged,
    required this.onRepeatCountChanged,
    required this.onTestAlarm,
    this.autoUpdateEnabled = true,
    this.onAutoUpdateChanged,
    this.onCheckForUpdates,
    this.isCheckingUpdates = false,
    this.criticalMuteOverride = false,
    this.onCriticalMuteOverrideChanged,
    this.isStoreBuild = false,
  });

  @override
  State<AudioSettingsCard> createState() => _AudioSettingsCardState();
}

class _AudioSettingsCardState extends State<AudioSettingsCard> {
  int _pickerResetCount = 0;

  Future<void> _pickCustomAudio(BuildContext context) async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['mp3', 'wav', 'm4a', 'aac', 'aif', 'aiff'],
      );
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
        widget.onCustomPathChanged(safePath);
        widget.onSoundChanged('custom');
      } else {
        setState(() {
          _pickerResetCount++;
        });
      }
    } catch (e) {
      if (context.mounted) {
        setState(() {
          _pickerResetCount++;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open file picker: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PaperSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      Icons.volume_up_outlined,
                      color: theme.colorScheme.primary,
                      size: 17,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Alarm Sound & Volume',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: widget.isTesting ? null : widget.onTestAlarm,
                icon: Icon(
                  widget.isTesting ? Icons.hourglass_top : Icons.play_arrow_rounded,
                  size: 14,
                ),
                label: Text(widget.isTesting ? 'Playing (3s)...' : 'Test Alarm'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Default sound (new thresholds & Test Alarm)',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          DropdownButtonFormField<String>(
            key: ValueKey('audio_settings_${widget.selectedSound}_${widget.customSoundPath ?? ""}_$_pickerResetCount'),
            initialValue: AlarmService.normalizeSoundType(widget.selectedSound),
            isDense: true,
            isExpanded: true,
            style: theme.textTheme.bodyMedium,
            decoration: const InputDecoration(
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 9),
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
              if (val == 'custom') {
                _pickCustomAudio(context);
              } else if (val != null) {
                widget.onSoundChanged(val);
              }
            },
          ),
          if (widget.selectedSound == 'custom') ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                border: Border.all(color: theme.colorScheme.outline),
              ),
              child: Row(
                children: [
                  const Icon(Icons.audio_file, size: 15),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      (widget.customSoundPath != null && widget.customSoundPath!.isNotEmpty)
                          ? widget.customSoundPath!.split(RegExp(r'[\\/]')).last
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
                    onPressed: () => _pickCustomAudio(context),
                    child: Text(widget.customSoundPath != null ? 'Change File' : 'Select File'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.volume_down_rounded,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              Expanded(
                child: Slider(
                  value: widget.volume,
                  min: 0.0,
                  max: 1.0,
                  divisions: 20,
                  label: '${(widget.volume * 100).round()}%',
                  onChanged: widget.onVolumeChanged,
                ),
              ),
              Icon(
                Icons.volume_up_rounded,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Container(
                constraints: const BoxConstraints(minWidth: 44),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.28),
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  '${(widget.volume * 100).round()}%',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.primary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      Icons.snooze_rounded,
                      size: 15,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Snooze Duration:',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                  border: Border.all(color: theme.colorScheme.outline),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: widget.snoozeMinutes,
                    isDense: true,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.primary,
                    ),
                    items: const [
                      DropdownMenuItem(value: 2, child: Text('2 minutes')),
                      DropdownMenuItem(value: 5, child: Text('5 minutes')),
                      DropdownMenuItem(value: 10, child: Text('10 minutes')),
                      DropdownMenuItem(value: 15, child: Text('15 minutes')),
                    ],
                    onChanged: (val) {
                      if (val != null) widget.onSnoozeChanged(val);
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      Icons.repeat_rounded,
                      size: 15,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Repeat Alarm:',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                  border: Border.all(color: theme.colorScheme.outline),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: AudioSettingsCard.supportedRepeatCounts.contains(widget.repeatCount)
                        ? widget.repeatCount
                        : 3,
                    isDense: true,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.primary,
                    ),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('1 time')),
                      DropdownMenuItem(value: 2, child: Text('2 times')),
                      DropdownMenuItem(value: 3, child: Text('3 times')),
                      DropdownMenuItem(value: 5, child: Text('5 times')),
                      DropdownMenuItem(value: 10, child: Text('10 times')),
                      DropdownMenuItem(value: 0, child: Text('Continuous')),
                    ],
                    onChanged: (val) {
                      if (val != null) widget.onRepeatCountChanged(val);
                    },
                  ),
                ),
              ),
            ],
          ),
          if (widget.onCriticalMuteOverrideChanged != null) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        Icons.volume_off_rounded,
                        size: 15,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Override mute on critical alarm',
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Transform.scale(
                  scale: 0.74,
                  alignment: Alignment.centerRight,
                  child: Switch(
                    value: widget.criticalMuteOverride,
                    onChanged: widget.onCriticalMuteOverrideChanged,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      Icons.autorenew_rounded,
                      size: 15,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        widget.isStoreBuild ? 'App Updates:' : 'Auto-Update App:',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.onCheckForUpdates != null) ...[
                    TextButton(
                      onPressed: widget.isCheckingUpdates
                          ? null
                          : widget.onCheckForUpdates,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: widget.isCheckingUpdates
                          ? const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 1.8),
                            )
                          : Text(
                              'Check now',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  if (!widget.isStoreBuild)
                    Transform.scale(
                      scale: 0.74,
                      alignment: Alignment.centerRight,
                      child: Switch(
                        value: widget.autoUpdateEnabled,
                        activeThumbColor: theme.colorScheme.primary,
                        onChanged: widget.onAutoUpdateChanged,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
