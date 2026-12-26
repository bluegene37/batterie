// Gene - Dec, 26, 2026: opt-in per-rule webhook POST and custom shell command runner with template escaping and Store guard

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../models/battery_info.dart';
import '../models/threshold_rule.dart';

class AutomationResult {
  final bool webhookSent;
  final bool shellExecuted;
  final bool ok;
  final String summary;

  const AutomationResult({
    this.webhookSent = false,
    this.shellExecuted = false,
    this.ok = true,
    this.summary = '',
  });
}

typedef ShellCommandExecutor = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

class AutomationService {
  static const Duration webhookTimeout = Duration(seconds: 10);
  static const Duration shellTimeout = Duration(seconds: 15);

  final HttpClient? _customHttpClient;
  final ShellCommandExecutor? _customShellExecutor;
  final DateTime Function() _clock;
  final Set<String> _firedRuleIds = {};

  AutomationService({
    HttpClient? httpClient,
    ShellCommandExecutor? shellExecutor,
    DateTime Function()? clock,
  })  : _customHttpClient = httpClient,
        _customShellExecutor = shellExecutor,
        _clock = clock ?? DateTime.now;

  void resetEpisode(String ruleId) {
    _firedRuleIds.remove(ruleId);
  }

  void resetAllEpisodes() {
    _firedRuleIds.clear();
  }

  static String escapeShellArg(String value, {bool isWindows = false}) {
    if (isWindows) {
      return '"${value.replaceAll('"', '""').replaceAll('%', '%%')}"';
    }
    return "'${value.replaceAll("'", "'\\''")}'";
  }

  String interpolate(
    String template,
    BatteryInfo info,
    ThresholdRule rule, {
    bool shellEscape = false,
    bool? isWindowsOverride,
  }) {
    final isWin = isWindowsOverride ?? Platform.isWindows;
    final values = <String, String>{
      'percentage': '${info.percentage}',
      'label': rule.label,
      'type': rule.type.name,
      'watts': info.powerWatts?.toStringAsFixed(1) ?? '0.0',
      'temp': info.temperatureCelsius?.toStringAsFixed(1) ?? '',
      'source': info.source.name,
      'timestamp': _clock().toUtc().toIso8601String(),
    };

    var output = template;
    for (final entry in values.entries) {
      final replacement = shellEscape
          ? escapeShellArg(entry.value, isWindows: isWin)
          : entry.value;
      output = output.replaceAll('{{${entry.key}}}', replacement);
    }
    return output;
  }

  Future<AutomationResult?> executeForRule({
    required ThresholdRule rule,
    required BatteryInfo info,
    required bool allowShellCommands,
  }) async {
    if (!rule.hasAutomation) return null;
    if (!_firedRuleIds.add(rule.id)) {
      return null;
    }

    final summaries = <String>[];
    bool allOk = true;
    bool webhookSent = false;
    bool shellExecuted = false;

    final webhook = rule.webhookUrl?.trim();
    if (webhook != null && webhook.isNotEmpty) {
      final hookOk = await _runWebhook(webhook, rule, info, summaries);
      webhookSent = true;
      if (!hookOk) allOk = false;
    }

    final command = rule.shellCommand?.trim();
    if (command != null && command.isNotEmpty) {
      if (!allowShellCommands) {
        summaries.add('Shell command skipped on Store build');
      } else {
        final cmdOk = await _runShell(command, rule, info, summaries);
        shellExecuted = true;
        if (!cmdOk) allOk = false;
      }
    }

    if (!webhookSent && !shellExecuted && summaries.isEmpty) {
      return null;
    }

    return AutomationResult(
      webhookSent: webhookSent,
      shellExecuted: shellExecuted,
      ok: allOk,
      summary: summaries.join('; '),
    );
  }

  Future<bool> _runWebhook(
    String rawUrl,
    ThresholdRule rule,
    BatteryInfo info,
    List<String> summaries,
  ) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      summaries.add('Invalid webhook URL');
      return false;
    }

    final client = _customHttpClient ?? HttpClient();
    client.connectionTimeout = webhookTimeout;

    try {
      final req = await client.postUrl(uri).timeout(webhookTimeout);
      req.headers.set('Content-Type', 'application/json; charset=utf-8');
      req.headers.set('User-Agent', 'Batterie-Automation/2.0');

      final payload = jsonEncode({
        'event': 'threshold_triggered',
        'timestamp': _clock().toUtc().toIso8601String(),
        'rule': {
          'id': rule.id,
          'label': rule.label,
          'type': rule.type.name,
          'threshold': rule.percentage,
          'urgency': rule.urgency.name,
        },
        'battery': {
          'percentage': info.percentage,
          'isCharging': info.isCharging,
          'source': info.source.name,
          'powerWatts': info.powerWatts,
          'temperatureCelsius': info.temperatureCelsius,
          'healthPercent': info.healthPercent,
        },
      });
      req.write(payload);

      final res = await req.close().timeout(webhookTimeout);
      await res.drain<void>();
      if (res.statusCode >= 200 && res.statusCode < 300) {
        summaries.add('Webhook HTTP ${res.statusCode}');
        return true;
      }
      summaries.add('Webhook failed (HTTP ${res.statusCode})');
      return false;
    } catch (e) {
      debugPrint('AutomationService webhook error: $e');
      summaries.add('Webhook error: $e');
      return false;
    } finally {
      if (_customHttpClient == null) {
        client.close();
      }
    }
  }

  Future<bool> _runShell(
    String rawCommand,
    ThresholdRule rule,
    BatteryInfo info,
    List<String> summaries,
  ) async {
    final expanded = interpolate(rawCommand, info, rule, shellEscape: true);
    final executable = Platform.isWindows ? 'cmd.exe' : '/bin/sh';
    final args = Platform.isWindows ? ['/c', expanded] : ['-c', expanded];

    try {
      final runner = _customShellExecutor ?? Process.run;
      final res = await runner(executable, args).timeout(shellTimeout);
      if (res.exitCode == 0) {
        summaries.add('Shell command ok');
        return true;
      }
      final err = res.stderr.toString().trim();
      summaries.add(
        err.isEmpty
            ? 'Shell exited with code ${res.exitCode}'
            : 'Shell failed (${res.exitCode}): $err',
      );
      return false;
    } on TimeoutException {
      summaries.add('Shell command timed out after ${shellTimeout.inSeconds}s');
      return false;
    } catch (e) {
      debugPrint('AutomationService shell error: $e');
      summaries.add('Shell error: $e');
      return false;
    }
  }
}
