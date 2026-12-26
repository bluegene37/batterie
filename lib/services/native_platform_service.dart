// Gene - Dec, 26, 2026: typed Dart wrapper over first-party com.batterie/native method and event channels

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/battery_info.dart';

enum NativeEventType {
  powerChanged,
  systemWake,
  systemSleep,
  secondInstance,
  unknown,
}

class NativeEvent {
  final NativeEventType type;
  final DateTime timestamp;

  const NativeEvent({
    required this.type,
    required this.timestamp,
  });

  factory NativeEvent.fromRaw(dynamic raw) {
    if (raw is Map) {
      final typeStr = raw['type'] as String? ?? '';
      final tsMs = (raw['timestampMs'] as num?)?.toInt();
      final ts = tsMs != null
          ? DateTime.fromMillisecondsSinceEpoch(tsMs)
          : DateTime.now();
      return NativeEvent(
        type: _parseType(typeStr),
        timestamp: ts,
      );
    }
    return NativeEvent(
      type: NativeEventType.unknown,
      timestamp: DateTime.now(),
    );
  }

  static NativeEventType _parseType(String raw) {
    switch (raw) {
      case 'powerChanged':
        return NativeEventType.powerChanged;
      case 'systemWake':
        return NativeEventType.systemWake;
      case 'systemSleep':
        return NativeEventType.systemSleep;
      case 'secondInstance':
        return NativeEventType.secondInstance;
      default:
        return NativeEventType.unknown;
    }
  }
}

class SystemAudioState {
  final bool supported;
  final bool isMuted;
  final double volume;

  const SystemAudioState({
    this.supported = false,
    this.isMuted = false,
    this.volume = 1.0,
  });

  bool get isTooQuietForAlarm => supported && (isMuted || volume < 0.15);

  factory SystemAudioState.fromMap(Map<Object?, Object?> map) {
    return SystemAudioState(
      supported: map['supported'] as bool? ?? false,
      isMuted: map['isMuted'] as bool? ?? false,
      volume: ((map['volume'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 1.0),
    );
  }
}

class LaunchAtLoginState {
  final bool supported;
  final bool enabled;
  final bool managedByStore;

  const LaunchAtLoginState({
    this.supported = false,
    this.enabled = false,
    this.managedByStore = false,
  });

  factory LaunchAtLoginState.fromMap(Map<Object?, Object?> map) {
    return LaunchAtLoginState(
      supported: map['supported'] as bool? ?? false,
      enabled: map['enabled'] as bool? ?? false,
      managedByStore: map['managedByStore'] as bool? ?? false,
    );
  }
}

class AppVersionInfo {
  final String version;
  final String buildNumber;

  const AppVersionInfo({
    required this.version,
    this.buildNumber = '1',
  });
}

class NativePlatformService {
  static const String methodChannelName = 'com.batterie/native';
  static const String eventChannelName = 'com.batterie/native_events';

  final MethodChannel _channel;
  final EventChannel _eventChannel;
  Stream<NativeEvent>? _cachedEventStream;

  NativePlatformService({
    MethodChannel? channel,
    EventChannel? eventChannel,
  })  : _channel = channel ?? const MethodChannel(methodChannelName),
        _eventChannel = eventChannel ?? const EventChannel(eventChannelName);

  Stream<NativeEvent> get events {
    return _cachedEventStream ??= _createEventStream();
  }

  Stream<NativeEvent> _createEventStream() {
    final controller = StreamController<NativeEvent>.broadcast();
    StreamSubscription<dynamic>? sub;

    controller.onListen = () {
      try {
        sub = _eventChannel.receiveBroadcastStream().listen(
          (event) {
            if (!controller.isClosed) {
              controller.add(NativeEvent.fromRaw(event));
            }
          },
          onError: (Object err) {
            debugPrint('NativePlatformService event stream unavailable: $err');
          },
        );
      } catch (e) {
        debugPrint('NativePlatformService failed to subscribe events: $e');
      }
    };

    controller.onCancel = () {
      sub?.cancel();
      sub = null;
    };

    return controller.stream;
  }

  Future<BatteryInfo?> getBatteryTelemetry() async {
    try {
      final result =
          await _channel.invokeMethod<Map<Object?, Object?>>('getBatteryTelemetry');
      if (result == null) return null;
      return BatteryInfo.fromNativeMap(result);
    } on MissingPluginException {
      return null;
    } catch (e) {
      debugPrint('NativePlatformService getBatteryTelemetry error: $e');
      return null;
    }
  }

  Future<SystemAudioState> getSystemAudioState() async {
    try {
      final result =
          await _channel.invokeMethod<Map<Object?, Object?>>('getSystemAudioState');
      if (result == null) return const SystemAudioState();
      return SystemAudioState.fromMap(result);
    } on MissingPluginException {
      return const SystemAudioState();
    } catch (e) {
      debugPrint('NativePlatformService getSystemAudioState error: $e');
      return const SystemAudioState();
    }
  }

  Future<bool> setSystemAudio({double? volume, bool? muted}) async {
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'setSystemAudio',
        {
          if (volume != null) 'volume': volume.clamp(0.0, 1.0),
          'muted': ?muted,
        },
      );
      return result?['ok'] as bool? ?? false;
    } on MissingPluginException {
      return false;
    } catch (e) {
      debugPrint('NativePlatformService setSystemAudio error: $e');
      return false;
    }
  }

  Future<LaunchAtLoginState> getLaunchAtLogin() async {
    try {
      final result =
          await _channel.invokeMethod<Map<Object?, Object?>>('getLaunchAtLogin');
      if (result == null) return const LaunchAtLoginState();
      return LaunchAtLoginState.fromMap(result);
    } on MissingPluginException {
      return const LaunchAtLoginState();
    } catch (e) {
      debugPrint('NativePlatformService getLaunchAtLogin error: $e');
      return const LaunchAtLoginState();
    }
  }

  Future<LaunchAtLoginState> setLaunchAtLogin(bool enabled) async {
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'setLaunchAtLogin',
        {'enabled': enabled},
      );
      if (result == null) return const LaunchAtLoginState();
      return LaunchAtLoginState.fromMap({
        'supported': true,
        'enabled': result['enabled'] ?? enabled,
        'managedByStore': result['managedByStore'] ?? false,
      });
    } on MissingPluginException {
      return const LaunchAtLoginState();
    } catch (e) {
      debugPrint('NativePlatformService setLaunchAtLogin error: $e');
      return const LaunchAtLoginState();
    }
  }

  Future<bool> showNativeNotification({
    required String id,
    required String title,
    required String body,
    bool critical = false,
  }) async {
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'showNativeNotification',
        {
          'id': id,
          'title': title,
          'body': body,
          'critical': critical,
        },
      );
      return result?['ok'] as bool? ?? false;
    } on MissingPluginException {
      return false;
    } catch (e) {
      debugPrint('NativePlatformService showNativeNotification error: $e');
      return false;
    }
  }

  Future<AppVersionInfo?> getAppVersion() async {
    try {
      final result =
          await _channel.invokeMethod<Map<Object?, Object?>>('getAppVersion');
      if (result == null) return null;
      final version = (result['version'] as String? ?? '').trim();
      if (version.isEmpty) return null;
      return AppVersionInfo(
        version: version,
        buildNumber: (result['buildNumber'] as String? ?? '1').trim(),
      );
    } on MissingPluginException {
      return null;
    } catch (e) {
      debugPrint('NativePlatformService getAppVersion error: $e');
      return null;
    }
  }
}
