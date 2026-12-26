// Gene - Dec, 26, 2026: unit tests for NativePlatformService method channel contract and graceful fallback

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:batterie/models/battery_info.dart';
import 'package:batterie/services/native_platform_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(NativePlatformService.methodChannelName);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('NativePlatformService', () {
    test('parses telemetry, audio state, launch-at-login, and version from channel', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'getBatteryTelemetry':
            return {
              'hasBattery': true,
              'percentage': 64,
              'isCharging': false,
              'isOnAc': false,
              'timeRemainingMinutes': 190,
              'powerWatts': -11.4,
              'healthPercent': 93.0,
              'cycleCount': 88,
              'temperatureCelsius': 31.2,
              'condition': 'normal',
            };
          case 'getSystemAudioState':
            return {'supported': true, 'isMuted': true, 'volume': 0.0};
          case 'getLaunchAtLogin':
            return {'supported': true, 'enabled': true, 'managedByStore': false};
          case 'getAppVersion':
            return {'version': '2.0.0', 'buildNumber': '6'};
          default:
            return null;
        }
      });

      final service = NativePlatformService();
      final info = await service.getBatteryTelemetry();
      expect(info, isNotNull);
      expect(info!.percentage, equals(64));
      expect(info.powerWatts, equals(-11.4));
      expect(info.healthPercent, equals(93.0));
      expect(info.cycleCount, equals(88));
      expect(info.condition, equals(BatteryCondition.normal));

      final audio = await service.getSystemAudioState();
      expect(audio.supported, isTrue);
      expect(audio.isMuted, isTrue);
      expect(audio.isTooQuietForAlarm, isTrue);

      final startup = await service.getLaunchAtLogin();
      expect(startup.supported, isTrue);
      expect(startup.enabled, isTrue);

      final version = await service.getAppVersion();
      expect(version?.version, equals('2.0.0'));
      expect(version?.buildNumber, equals('6'));
    });

    test('degrades cleanly when native plugin is missing', () async {
      final service = NativePlatformService();
      expect(await service.getBatteryTelemetry(), isNull);
      final audio = await service.getSystemAudioState();
      expect(audio.supported, isFalse);
      expect(audio.isTooQuietForAlarm, isFalse);
      expect(await service.setSystemAudio(volume: 0.5, muted: false), isFalse);
      expect(await service.getAppVersion(), isNull);
    });
  });
}
