// Gene - Dec, 26, 2026: unit tests for AutomationService template escaping, webhook POST, shell runner, and Store guard

import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:batterie/models/battery_info.dart';
import 'package:batterie/models/threshold_rule.dart';
import 'package:batterie/services/automation_service.dart';

void main() {
  group('AutomationService', () {
    const info = BatteryInfo(
      percentage: 12,
      isCharging: false,
      source: PowerSource.battery,
      powerWatts: -15.4,
      temperatureCelsius: 34.5,
    );

    const rule = ThresholdRule(
      id: 'rule-auto',
      percentage: 15,
      label: "Bob's Critical",
      type: ThresholdType.lowBattery,
      shellCommand: 'echo {{label}} {{percentage}} {{watts}}',
    );

    test('interpolates template variables with safe POSIX shell escaping', () {
      final service = AutomationService(
        clock: () => DateTime.utc(2026, 12, 26, 12, 0),
      );
      final expanded = service.interpolate(
        'notify {{label}} {{percentage}} {{watts}} {{temp}}',
        info,
        rule,
        shellEscape: true,
        isWindowsOverride: false,
      );
      expect(expanded, contains("'Bob'\\''s Critical'"));
      expect(expanded, contains("'12'"));
      expect(expanded, contains("'-15.4'"));
      expect(expanded, contains("'34.5'"));
    });

    test('rate-limits per episode and skips shell commands on Store build', () async {
      int shellCalls = 0;
      final service = AutomationService(
        shellExecutor: (exe, args) async {
          shellCalls++;
          return ProcessResult(1, 0, 'ok', '');
        },
      );

      // Store build skips shell execution cleanly
      final storeRes = await service.executeForRule(
        rule: rule,
        info: info,
        allowShellCommands: false,
      );
      expect(storeRes?.shellExecuted, isFalse);
      expect(shellCalls, equals(0));

      // Reset episode and run with shell enabled
      service.resetEpisode(rule.id);
      final okRes = await service.executeForRule(
        rule: rule,
        info: info,
        allowShellCommands: true,
      );
      expect(okRes?.shellExecuted, isTrue);
      expect(okRes?.ok, isTrue);
      expect(shellCalls, equals(1));

      // Second call in same episode is suppressed
      final duplicate = await service.executeForRule(
        rule: rule,
        info: info,
        allowShellCommands: true,
      );
      expect(duplicate, isNull);
      expect(shellCalls, equals(1));
    });

    test('sends JSON POST payload to local webhook endpoint', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      Map<String, dynamic>? received;
      server.listen((req) async {
        final body = await utf8.decoder.bind(req).join();
        received = jsonDecode(body) as Map<String, dynamic>;
        req.response.statusCode = 200;
        await req.response.close();
      });

      final hookRule = rule.copyWith(
        clearShellCommand: true,
        webhookUrl: 'http://127.0.0.1:${server.port}/hook',
      );
      final service = AutomationService();
      final res = await service.executeForRule(
        rule: hookRule,
        info: info,
        allowShellCommands: false,
      );

      expect(res?.webhookSent, isTrue);
      expect(res?.ok, isTrue);
      expect(received?['event'], equals('threshold_triggered'));
      expect((received?['battery'] as Map)['percentage'], equals(12));
    });
  });
}
