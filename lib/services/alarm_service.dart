import 'dart:async';
// Gene - Oct, 07, 2026: Added dart:io for checking custom sound file existence
// import 'package:audioplayers/audioplayers.dart';
// import 'package:flutter/foundation.dart';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
// Gene - Dec, 26, 2026: support optional critical system mute override and automatic restore
import 'native_platform_service.dart';

class AlarmService {
  AudioPlayer? _player;
  final NativePlatformService? _nativePlatform;
  bool _isRinging = false;
  Timer? _testTimer;
  // Gene - Dec, 26, 2026: track playback generation, volume ramp timer, and saved OS audio state
  Timer? _rampTimer;
  int _playbackGeneration = 0;
  SystemAudioState? _savedSystemAudio;
  StreamSubscription<void>? _playerCompleteSubscription;
  Source? _currentSource;
  int _currentPlayCount = 0;
  int? _targetRepeatCount;

  // Gene - Dec, 26, 2026: allow injecting NativePlatformService for critical mute override
  // // ignore: prefer_initializing_formals
  // AlarmService({AudioPlayer? player}) : _player = player;
  // ignore: prefer_initializing_formals
  AlarmService({
    AudioPlayer? player,
    NativePlatformService? nativePlatform,
  })  : _player = player,
        _nativePlatform = nativePlatform;

  AudioPlayer get player => _player ??= AudioPlayer();

  bool get isRinging => _isRinging;

  // Gene - Dec, 26, 2026: add chime, sonar, and klaxon presets alongside siren, digital, and bell
  // static const Map<String, String> presetSounds = {
  //   'siren': 'assets/sounds/siren.wav',
  //   'digital': 'assets/sounds/digital_alarm.wav',
  //   'digital_alarm': 'assets/sounds/digital_alarm.wav',
  //   'bell': 'assets/sounds/bell.wav',
  // };
  //
  // /// Human readable names for the built-in presets, in menu order.
  // static const Map<String, String> presetLabels = {
  //   'siren': 'Urgent Siren',
  //   'digital': 'Digital Alarm',
  //   'bell': 'Alert Bell',
  // };
  static const Map<String, String> presetSounds = {
    'siren': 'assets/sounds/siren.wav',
    'digital': 'assets/sounds/digital_alarm.wav',
    'digital_alarm': 'assets/sounds/digital_alarm.wav',
    'bell': 'assets/sounds/bell.wav',
    'chime': 'assets/sounds/chime.wav',
    'sonar': 'assets/sounds/sonar.wav',
    'klaxon': 'assets/sounds/klaxon.wav',
  };

  /// Human readable names for the built-in presets, in menu order.
  static const Map<String, String> presetLabels = {
    'siren': 'Urgent Siren',
    'digital': 'Digital Alarm',
    'bell': 'Alert Bell',
    'chime': 'Gentle Chime',
    'sonar': 'Sonar Pulse',
    'klaxon': 'Emergency Klaxon',
  };

  /// Maps stored sound ids (including legacy aliases) to a preset id that
  /// exists in [presetLabels], or 'custom'.
  static String normalizeSoundType(String soundType) {
    final lower = soundType.toLowerCase();
    if (lower == 'custom') return 'custom';
    if (lower == 'digital_alarm') return 'digital';
    return presetLabels.containsKey(lower) ? lower : 'siren';
  }

  /// Display name for a rule's sound: preset label, or the custom file name.
  static String describeSound(String soundType, String? customPath) {
    final normalized = normalizeSoundType(soundType);
    if (normalized == 'custom') {
      if (customPath == null || customPath.isEmpty) return 'Custom file';
      return customPath.split(RegExp(r'[\\/]')).last;
    }
    return presetLabels[normalized]!;
  }

  static String resolveAssetPath(String soundType) {
    return presetSounds[soundType.toLowerCase()] ?? 'assets/sounds/siren.wav';
  }

  static double clampVolume(double volume) {
    return volume.clamp(0.0, 1.0);
  }

  // Gene - Dec, 26, 2026: fix _isRinging completion race with generation tokens, add 15s volume ramp and opt-in critical mute override
  Future<void> startAlarm({
    required String soundType,
    String? customPath,
    double volume = 1.0,
    int repeatCount = 0,
    bool escalateVolume = false,
    bool overrideSystemMute = false,
    VoidCallback? onComplete,
  }) async {
    try {
      _playbackGeneration++;
      final activeGen = _playbackGeneration;

      _testTimer?.cancel();
      _rampTimer?.cancel();
      _rampTimer = null;
      await _playerCompleteSubscription?.cancel();
      _playerCompleteSubscription = null;
      await player.stop();

      if (overrideSystemMute && _nativePlatform != null) {
        await _overrideSystemMuteIfNeeded();
      }

      final safeVolume = clampVolume(volume);
      final initialVolume = escalateVolume ? (safeVolume * 0.25) : safeVolume;
      await player.setVolume(initialVolume);

      final Source source;
      final normalizedType = normalizeSoundType(soundType);

      if (normalizedType == 'custom' && customPath != null && customPath.isNotEmpty) {
        final customFile = File(customPath);
        if (customFile.existsSync()) {
          source = DeviceFileSource(customPath);
        } else {
          debugPrint('Custom sound file not found at $customPath, falling back to siren preset');
          final fallbackPath = resolveAssetPath('siren');
          final relativePath = fallbackPath.startsWith('assets/')
              ? fallbackPath.substring('assets/'.length)
              : fallbackPath;
          source = AssetSource(relativePath);
        }
      } else {
        final assetPath = resolveAssetPath(normalizedType);
        final relativePath = assetPath.startsWith('assets/')
            ? assetPath.substring('assets/'.length)
            : assetPath;
        source = AssetSource(relativePath);
      }
      _currentSource = source;

      Future<void> safePlay(Source src) async {
        try {
          await player.play(src);
        } catch (e) {
          debugPrint('Failed to play source $src ($e), falling back to siren asset');
          if (src is DeviceFileSource) {
            final fallback = AssetSource('sounds/siren.wav');
            _currentSource = fallback;
            await player.play(fallback);
          }
        }
      }

      // Mark ringing before play() so fast clips never race with onPlayerComplete.
      _isRinging = true;

      if (escalateVolume && safeVolume > initialVolume) {
        _startVolumeRamp(
          startVolume: initialVolume,
          targetVolume: safeVolume,
          generation: activeGen,
        );
      }

      if (repeatCount <= 0) {
        _targetRepeatCount = null;
        await player.setReleaseMode(ReleaseMode.loop);
        await safePlay(source);
      } else {
        _targetRepeatCount = repeatCount;
        _currentPlayCount = 1;
        await player.setReleaseMode(ReleaseMode.stop);

        _playerCompleteSubscription = player.onPlayerComplete.listen((_) async {
          if (activeGen != _playbackGeneration || !_isRinging) return;
          if (_targetRepeatCount != null && _currentPlayCount >= _targetRepeatCount!) {
            await stopAlarm();
            onComplete?.call();
          } else {
            _currentPlayCount++;
            if (_currentSource != null && _isRinging && activeGen == _playbackGeneration) {
              await safePlay(_currentSource!);
            }
          }
        });

        await safePlay(source);
      }
    } catch (e) {
      _isRinging = false;
      debugPrint('Error starting alarm: $e');
    }
  }

  void _startVolumeRamp({
    required double startVolume,
    required double targetVolume,
    required int generation,
  }) {
    const totalSteps = 30; // 15 seconds at 500ms per step
    int step = 0;
    _rampTimer?.cancel();
    _rampTimer = Timer.periodic(const Duration(milliseconds: 500), (timer) async {
      if (generation != _playbackGeneration || !_isRinging) {
        timer.cancel();
        return;
      }
      step++;
      final t = (step / totalSteps).clamp(0.0, 1.0);
      final current = startVolume + (targetVolume - startVolume) * t;
      await setVolume(current);
      if (step >= totalSteps) {
        timer.cancel();
      }
    });
  }

  Future<void> _overrideSystemMuteIfNeeded() async {
    final platform = _nativePlatform;
    if (platform == null) return;
    final state = await platform.getSystemAudioState();
    if (!state.supported) return;
    if (state.isMuted || state.volume < 0.20) {
      _savedSystemAudio ??= state;
      await platform.setSystemAudio(muted: false, volume: 0.65);
    }
  }

  Future<void> _restoreSystemAudioIfSaved() async {
    final saved = _savedSystemAudio;
    final platform = _nativePlatform;
    if (saved == null || platform == null) return;
    _savedSystemAudio = null;
    await platform.setSystemAudio(volume: saved.volume, muted: saved.isMuted);
  }

  Future<void> testAlarm({
    required String soundType,
    String? customPath,
    double volume = 1.0,
    Duration duration = const Duration(seconds: 3),
    VoidCallback? onComplete,
  }) async {
    try {
      await startAlarm(
        soundType: soundType,
        customPath: customPath,
        volume: volume,
        repeatCount: 0,
      );

      _testTimer?.cancel();
      _testTimer = Timer(duration, () async {
        await stopAlarm();
        onComplete?.call();
      });
    } catch (e) {
      debugPrint('Error running test alarm: $e');
      await stopAlarm();
      onComplete?.call();
    }
  }

  Future<void> stopAlarm() async {
    try {
      _playbackGeneration++;
      _testTimer?.cancel();
      _rampTimer?.cancel();
      _rampTimer = null;
      await _playerCompleteSubscription?.cancel();
      _playerCompleteSubscription = null;
      _targetRepeatCount = null;
      _currentPlayCount = 0;
      await _player?.stop();
      _isRinging = false;
      await _restoreSystemAudioIfSaved();
    } catch (e) {
      debugPrint('Error stopping alarm: $e');
    }
  }

  Future<void> setVolume(double volume) async {
    final safeVolume = clampVolume(volume);
    try {
      await _player?.setVolume(safeVolume);
    } catch (e) {
      debugPrint('Error setting volume: $e');
    }
  }

  void dispose() {
    _playbackGeneration++;
    _testTimer?.cancel();
    _rampTimer?.cancel();
    _playerCompleteSubscription?.cancel();
    _player?.dispose();
  }
}
