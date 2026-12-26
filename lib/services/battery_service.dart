import 'dart:async';
import 'dart:io';
import 'package:battery_plus/battery_plus.dart' as bp;
import 'package:flutter/foundation.dart';
import '../models/battery_info.dart';
// Gene - Dec, 26, 2026: query first-party native channel for zero-spawn telemetry and power/wake events
import 'native_platform_service.dart';

class BatteryService {
  final bp.Battery _batteryPlugin;
  final NativePlatformService _nativePlatform;
  final String? Function(BatteryInfo info)? _fallbackEtaEstimator;
  Timer? _timer;
  // Gene - Nov, 24, 2026: Store OS battery state StreamSubscription so dispose() can cancel it cleanly.
  StreamSubscription<bp.BatteryState>? _stateSubscription;
  StreamSubscription<NativeEvent>? _nativeEventSubscription;
  final _controller = StreamController<BatteryInfo>.broadcast();
  final _wakeController = StreamController<void>.broadcast();
  BatteryInfo _lastKnown = const BatteryInfo(
    percentage: 100,
    isCharging: true,
    source: PowerSource.ac,
  );
  bool _isDisposed = false;
  bool _isSleeping = false;

  // Gene - Dec, 26, 2026: inject NativePlatformService and optional EWMA ETA estimator, keeping default constructor compatible
  // BatteryService({bp.Battery? batteryPlugin})
  //     : _batteryPlugin = batteryPlugin ?? bp.Battery() {
  //   _init();
  // }
  BatteryService({
    bp.Battery? batteryPlugin,
    NativePlatformService? nativePlatform,
    String? Function(BatteryInfo info)? fallbackEtaEstimator,
    bool autoStart = true,
  })  : _batteryPlugin = batteryPlugin ?? bp.Battery(),
        _nativePlatform = nativePlatform ?? NativePlatformService(),
        _fallbackEtaEstimator = fallbackEtaEstimator {
    if (autoStart) {
      _init();
    }
  }

  BatteryInfo get currentInfo => _lastKnown;
  Stream<BatteryInfo> get onBatteryChanged => _controller.stream;
  Stream<void> get onSystemWake => _wakeController.stream;

  void _init() {
    // Subscribe to first-party OS power and sleep/wake events.
    _nativeEventSubscription = _nativePlatform.events.listen((event) {
      switch (event.type) {
        case NativeEventType.powerChanged:
          fetchBatteryInfo().then((_) => _scheduleNextPoll());
          break;
        case NativeEventType.systemSleep:
          _isSleeping = true;
          _timer?.cancel();
          break;
        case NativeEventType.systemWake:
          _isSleeping = false;
          if (!_wakeController.isClosed) {
            _wakeController.add(null);
          }
          fetchBatteryInfo().then((_) => _scheduleNextPoll());
          break;
        case NativeEventType.secondInstance:
        case NativeEventType.unknown:
          break;
      }
    });

    // Listen for OS battery state transitions (plug/unplug) as fallback
    try {
      // Gene - Nov, 24, 2026: Capture subscription handle for cleanup in dispose(). Preserved uncaptured listen call below.
      // _batteryPlugin.onBatteryStateChanged.listen(
      _stateSubscription = _batteryPlugin.onBatteryStateChanged.listen(
        (_) {
          fetchBatteryInfo();
        },
        onError: (err) {
          debugPrint('BatteryState stream error: $err');
        },
      );
    } catch (e) {
      debugPrint('BatteryState listen not supported on this platform: $e');
    }

    // Immediate initial poll
    fetchBatteryInfo();
    _scheduleNextPoll();
  }

  void _scheduleNextPoll() {
    _timer?.cancel();
    if (_isDisposed || _isSleeping) return;

    // Gene - Dec, 26, 2026: poll every 5s when discharging or actively charging, 20s when full/idle or on desktop AC
    // final duration = _lastKnown.isDischarging
    //     ? const Duration(seconds: 5)
    //     : const Duration(seconds: 20);
    final activelyMoving = _lastKnown.hasBattery &&
        (_lastKnown.isDischarging ||
            (_lastKnown.isCharging && !_lastKnown.isFullyCharged && _lastKnown.percentage < 100));
    final duration = activelyMoving
        ? const Duration(seconds: 5)
        : const Duration(seconds: 20);

    _timer = Timer(duration, () async {
      await fetchBatteryInfo();
      _scheduleNextPoll();
    });
  }

  Future<BatteryInfo> fetchBatteryInfo() async {
    // Gene - Dec, 26, 2026: prefer zero-spawn native IOKit/Win32 bridge before falling back to shell or battery_plus
    // BatteryInfo? info;
    //
    // if (Platform.isMacOS) {
    //   info = await _getMacOsBatteryInfo();
    // } else if (Platform.isWindows) {
    //   info = await _getWindowsBatteryInfo();
    // }
    //
    // // Fallback to battery_plus plugin
    // info ??= await _getPluginBatteryInfo();
    BatteryInfo? info = await _nativePlatform.getBatteryTelemetry();

    if (info == null) {
      if (Platform.isMacOS) {
        info = await _getMacOsBatteryInfo();
      } else if (Platform.isWindows) {
        info = await _getWindowsBatteryInfo();
      }
    }

    // Fallback to battery_plus plugin
    info ??= await _getPluginBatteryInfo();

    // Fill in smoothed ETA when OS reports calculating/missing
    if (info.hasBattery &&
        (info.timeRemaining == null || info.timeRemaining!.isEmpty) &&
        _fallbackEtaEstimator != null) {
      final estimated = _fallbackEtaEstimator(info);
      if (estimated != null && estimated.isNotEmpty) {
        info = info.copyWith(timeRemaining: estimated);
      }
    }

    _lastKnown = info;
    if (!_controller.isClosed) {
      _controller.add(info);
    }
    return info;
  }

  Future<BatteryInfo?> _getMacOsBatteryInfo() async {
    try {
      final result = await Process.run('pmset', ['-g', 'batt']);
      if (result.exitCode == 0) {
        return parsePmsetOutput(result.stdout.toString());
      }
    } catch (e) {
      debugPrint('Error running pmset: $e');
    }
    return null;
  }

  Future<BatteryInfo?> _getWindowsBatteryInfo() async {
    try {
      // Gene - Nov, 24, 2026: Run PowerShell with -WindowStyle Hidden so background battery polls never flash a console window on Windows. Preserved previous Process.run call below.
      // final result = await Process.run(
      //   'powershell',
      //   [
      //     '-NoProfile',
      //     '-Command',
      //     'Get-CimInstance -ClassName Win32_Battery | Select-Object -Property EstimatedChargeRemaining, BatteryStatus',
      //   ],
      // );
      final result = await Process.run(
        'powershell',
        [
          '-NoProfile',
          '-WindowStyle',
          'Hidden',
          '-Command',
          'Get-CimInstance -ClassName Win32_Battery | Select-Object -Property EstimatedChargeRemaining, BatteryStatus',
        ],
      );
      if (result.exitCode == 0) {
        return parseWindowsCimOutput(result.stdout.toString());
      }
    } catch (e) {
      debugPrint('Error querying Windows battery: $e');
    }
    return null;
  }

  Future<BatteryInfo> _getPluginBatteryInfo() async {
    int level = 100;
    bool isCharging = true;
    try {
      level = await _batteryPlugin.batteryLevel;
      final state = await _batteryPlugin.batteryState;
      isCharging = (state == bp.BatteryState.charging ||
          state == bp.BatteryState.full);
    } catch (e) {
      debugPrint('Battery plugin error: $e');
    }

    return BatteryInfo(
      percentage: level,
      isCharging: isCharging,
      source: isCharging ? PowerSource.ac : PowerSource.battery,
    );
  }

  static BatteryInfo? parsePmsetOutput(String output) {
    if (output.trim().isEmpty) return null;

    final percentMatch = RegExp(r'(\d+)%').firstMatch(output);
    if (percentMatch == null) {
      // Desktop Mac with AC Power and no InternalBattery line
      if (output.toLowerCase().contains('ac power') &&
          !output.toLowerCase().contains('battery')) {
        return const BatteryInfo(
          percentage: 100,
          isCharging: true,
          source: PowerSource.ac,
          hasBattery: false,
        );
      }
      return null;
    }
    final percentage = int.tryParse(percentMatch.group(1) ?? '') ?? 100;

    final lower = output.toLowerCase();
    final isDischarging = lower.contains('discharging');
    final isAc = lower.contains('ac power');
    final isCharging = !isDischarging &&
        (lower.contains('charging') || lower.contains('charged') || isAc);

    final timeMatch = RegExp(r'(\d+:\d+)\s+remaining').firstMatch(output);
    final remaining = timeMatch?.group(1);

    return BatteryInfo(
      percentage: percentage,
      isCharging: isCharging,
      isFullyCharged: lower.contains('charged') && !lower.contains('discharging'),
      source: isAc ? PowerSource.ac : PowerSource.battery,
      timeRemaining: remaining,
    );
  }

  static BatteryInfo? parseWindowsCimOutput(String output) {
    if (output.trim().isEmpty) return null;

    final chargeMatch = RegExp(r'EstimatedChargeRemaining\s*:\s*(\d+)').firstMatch(output);
    if (chargeMatch == null) return null;
    final percentage = int.tryParse(chargeMatch.group(1) ?? '') ?? 100;

    final statusMatch = RegExp(r'BatteryStatus\s*:\s*(\d+)').firstMatch(output);
    final statusCode = int.tryParse(statusMatch?.group(1) ?? '') ?? 1;

    // BatteryStatus: 1 = Discharging, 2 = Unknown/AC connected, 3 = Fully Charged, 6 = Charging
    final isCharging = statusCode != 1;

    return BatteryInfo(
      percentage: percentage,
      isCharging: isCharging,
      isFullyCharged: statusCode == 3,
      source: isCharging ? PowerSource.ac : PowerSource.battery,
    );
  }

  // Gene - Nov, 24, 2026: Cancel OS battery state subscription on dispose. Preserved previous dispose below.
  // void dispose() {
  //   _isDisposed = true;
  //   _timer?.cancel();
  //   _controller.close();
  // }
  // Gene - Dec, 26, 2026: cancel native event stream and wake controller on dispose
  void dispose() {
    _isDisposed = true;
    _timer?.cancel();
    _stateSubscription?.cancel();
    _nativeEventSubscription?.cancel();
    _controller.close();
    _wakeController.close();
  }
}
