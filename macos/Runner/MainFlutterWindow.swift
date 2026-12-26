import Cocoa
import FlutterMacOS
// Gene - Dec, 26, 2026: add native macOS bridge for IOKit telemetry, CoreAudio volume/mute, SMAppService login item, and OS notifications
import AudioToolbox
import CoreAudio
import IOKit
import IOKit.ps
import ServiceManagement
import UserNotifications

/// Hosts the Flutter view on top of a system vibrancy layer so the desktop
/// shows through the app's paper tint (frosted-glass window).
class GlassViewController: NSViewController {
  let flutterViewController = FlutterViewController()

  override func loadView() {
    let glass = NSVisualEffectView()
    glass.autoresizingMask = [.width, .height]
    glass.blendingMode = .behindWindow
    glass.state = .followsWindowActiveState
    glass.material = .sidebar
    view = glass
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    addChild(flutterViewController)
    flutterViewController.view.frame = view.bounds
    flutterViewController.view.autoresizingMask = [.width, .height]
    // Flutter paints an opaque black background by default; clear it so the
    // vibrancy layer underneath is visible wherever Dart paints translucently.
    flutterViewController.backgroundColor = .clear
    view.addSubview(flutterViewController.view)
  }
}

// Gene - Dec, 26, 2026: first-party native plugin handling com.batterie/native and com.batterie/native_events on macOS
final class BatterieNativeBridge: NSObject, FlutterStreamHandler {
  private var methodChannel: FlutterMethodChannel?
  private var eventChannel: FlutterEventChannel?
  private var eventSink: FlutterEventSink?
  private var powerRunLoopSource: CFRunLoopSource?
  private var wakeObserver: NSObjectProtocol?
  private var sleepObserver: NSObjectProtocol?
  private var reopenObserver: NSObjectProtocol?

  func attach(to registrar: FlutterPluginRegistrar) {
    let mChannel = FlutterMethodChannel(
      name: "com.batterie/native",
      binaryMessenger: registrar.messenger
    )
    mChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleMethodCall(call, result: result)
    }
    self.methodChannel = mChannel

    let eChannel = FlutterEventChannel(
      name: "com.batterie/native_events",
      binaryMessenger: registrar.messenger
    )
    eChannel.setStreamHandler(self)
    self.eventChannel = eChannel
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    self.eventSink = events
    startObservingSystemEvents()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    stopObservingSystemEvents()
    self.eventSink = nil
    return nil
  }

  private func emitEvent(_ type: String) {
    DispatchQueue.main.async { [weak self] in
      self?.eventSink?([
        "type": type,
        "timestampMs": Int(Date().timeIntervalSince1970 * 1000.0),
      ])
    }
  }

  private func startObservingSystemEvents() {
    stopObservingSystemEvents()

    let unmanagedSelf = Unmanaged.passUnretained(self).toOpaque()
    if let source = IOPSNotificationCreateRunLoopSource({ context in
      guard let context = context else { return }
      let bridge = Unmanaged<BatterieNativeBridge>.fromOpaque(context).takeUnretainedValue()
      bridge.emitEvent("powerChanged")
    }, unmanagedSelf)?.takeRetainedValue() {
      CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
      powerRunLoopSource = source
    }

    let wsCenter = NSWorkspace.shared.notificationCenter
    wakeObserver = wsCenter.addObserver(
      forName: NSWorkspace.didWakeNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.emitEvent("systemWake")
    }
    sleepObserver = wsCenter.addObserver(
      forName: NSWorkspace.willSleepNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.emitEvent("systemSleep")
    }
    reopenObserver = NotificationCenter.default.addObserver(
      forName: Notification.Name("BatterieSecondInstance"),
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.emitEvent("secondInstance")
    }
  }

  private func stopObservingSystemEvents() {
    if let source = powerRunLoopSource {
      CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode)
      powerRunLoopSource = nil
    }
    let wsCenter = NSWorkspace.shared.notificationCenter
    if let obs = wakeObserver {
      wsCenter.removeObserver(obs)
      wakeObserver = nil
    }
    if let obs = sleepObserver {
      wsCenter.removeObserver(obs)
      sleepObserver = nil
    }
    if let obs = reopenObserver {
      NotificationCenter.default.removeObserver(obs)
      reopenObserver = nil
    }
  }

  private func handleMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getBatteryTelemetry":
      result(readBatteryTelemetry())
    case "getSystemAudioState":
      result(readSystemAudioState())
    case "setSystemAudio":
      let args = call.arguments as? [String: Any] ?? [:]
      let volume = args["volume"] as? Double
      let muted = args["muted"] as? Bool
      result(["ok": writeSystemAudio(volume: volume, muted: muted)])
    case "getLaunchAtLogin":
      result(readLaunchAtLogin())
    case "setLaunchAtLogin":
      let args = call.arguments as? [String: Any] ?? [:]
      let enabled = args["enabled"] as? Bool ?? false
      result(writeLaunchAtLogin(enabled: enabled))
    case "showNativeNotification":
      let args = call.arguments as? [String: Any] ?? [:]
      let id = args["id"] as? String ?? UUID().uuidString
      let title = args["title"] as? String ?? "Batterie"
      let body = args["body"] as? String ?? ""
      let critical = args["critical"] as? Bool ?? false
      postNativeNotification(id: id, title: title, body: body, critical: critical, result: result)
    case "getAppVersion":
      let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
      let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
      result(["version": version, "buildNumber": build])
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func readBatteryTelemetry() -> [String: Any] {
    var hasBattery = false
    var percentage = 100
    var isCharging = false
    var isOnAc = false
    var isFullyCharged = false
    var timeRemainingMinutes: Int?
    var timeToFullMinutes: Int?
    var condition = "unknown"

    if let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
       let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] {
      for source in list {
        guard let desc = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any] else {
          continue
        }
        let type = desc[kIOPSTypeKey as String] as? String ?? ""
        if type != (kIOPSInternalBatteryType as String) {
          continue
        }
        hasBattery = true
        let cur = desc[kIOPSCurrentCapacityKey as String] as? Int ?? 100
        let maxCap = desc[kIOPSMaxCapacityKey as String] as? Int ?? 100
        if maxCap > 0 {
          percentage = Int(round((Double(cur) / Double(maxCap)) * 100.0))
        } else {
          percentage = cur
        }

        let psState = desc[kIOPSPowerSourceStateKey as String] as? String ?? ""
        isOnAc = (psState == (kIOPSACPowerValue as String))
        isCharging = (desc[kIOPSIsChargingKey as String] as? Bool ?? false) || (isOnAc && percentage >= 100)
        isFullyCharged = desc[kIOPSIsChargedKey as String] as? Bool ?? false

        if let tte = desc[kIOPSTimeToEmptyKey as String] as? Int, tte > 0 && tte < 60 * 99 {
          timeRemainingMinutes = tte
        }
        if let ttf = desc[kIOPSTimeToFullChargeKey as String] as? Int, ttf > 0 && ttf < 60 * 99 {
          timeToFullMinutes = ttf
        }
        if let healthCond = desc[kIOPSBatteryHealthConditionKey as String] as? String {
          condition = healthCond
        } else if let health = desc[kIOPSBatteryHealthKey as String] as? String {
          condition = health
        }
        break
      }
    }

    var powerWatts: Double?
    var voltageVolts: Double?
    var amperageAmps: Double?
    var adapterWatts: Int?
    var healthPercent: Double?
    var cycleCount: Int?
    var temperatureCelsius: Double?

    let matching = IOServiceMatching("AppleSmartBattery")
    let port: mach_port_t
    if #available(macOS 12.0, *) {
      port = kIOMainPortDefault
    } else {
      port = 0
    }
    let service = IOServiceGetMatchingService(port, matching)
    if service != 0 {
      defer { IOObjectRelease(service) }
      var propsRef: Unmanaged<CFMutableDictionary>?
      if IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
         let props = propsRef?.takeRetainedValue() as? [String: Any] {
        hasBattery = true
        let batteryData = props["BatteryData"] as? [String: Any]

        func numDouble(_ key: String) -> Double? {
          if let n = props[key] as? NSNumber { return n.doubleValue }
          if let n = batteryData?[key] as? NSNumber { return n.doubleValue }
          return nil
        }

        if let cycles = (props["CycleCount"] as? NSNumber)?.intValue, cycles >= 0 {
          cycleCount = cycles
        }

        // Apple Silicon nests DesignCapacity / NominalChargeCapacity / AppleRawMaxCapacity inside BatteryData.
        let rawMax = numDouble("NominalChargeCapacity")
          ?? numDouble("AppleRawMaxCapacity")
          ?? numDouble("FullChargeCapacity")
          ?? numDouble("MaxCapacity")
        let design = numDouble("DesignCapacity")
        if let rawMax = rawMax, let design = design, design > 100 {
          healthPercent = min(100.0, max(0.0, (rawMax / design) * 100.0))
        }

        if let mv = numDouble("Voltage") ?? numDouble("AppleRawBatteryVoltage"), mv > 0 {
          voltageVolts = mv / 1000.0
        }

        if let ampNum = (props["InstantAmperage"] as? NSNumber) ?? (props["Amperage"] as? NSNumber) {
          let signedMa = Int64(bitPattern: ampNum.uint64Value)
          let amps = Double(signedMa) / 1000.0
          if abs(amps) < 50.0 {
            amperageAmps = amps
            if let v = voltageVolts {
              powerWatts = v * amps
            }
          }
        }

        if let rawTemp = numDouble("Temperature") ?? numDouble("VirtualTemperature"), rawTemp > 0 {
          // AppleSmartBattery reports deci-Kelvin (e.g. 3050 = 305.0 K) or centi-Celsius (~3150 = 31.5 C).
          let kelvinC = (rawTemp / 10.0) - 273.15
          let centiC = rawTemp / 100.0
          if kelvinC > 0.0 && kelvinC < 95.0 {
            temperatureCelsius = kelvinC
          } else if centiC > 0.0 && centiC < 95.0 {
            temperatureCelsius = centiC
          }
        }

        if let adapter = props["AdapterDetails"] as? [String: Any],
           let watts = (adapter["Watts"] as? NSNumber)?.intValue, watts > 0 {
          adapterWatts = watts
        }
      }
    }

    var isBatterySaver = false
    if #available(macOS 12.0, *) {
      isBatterySaver = ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    var payload: [String: Any] = [
      "hasBattery": hasBattery,
      "percentage": max(0, min(100, percentage)),
      "isCharging": hasBattery ? isCharging : true,
      "isOnAc": hasBattery ? isOnAc : true,
      "isFullyCharged": isFullyCharged,
      "condition": condition,
      "isBatterySaver": isBatterySaver,
    ]
    if let v = timeRemainingMinutes { payload["timeRemainingMinutes"] = v }
    if let v = timeToFullMinutes { payload["timeToFullMinutes"] = v }
    if let v = powerWatts { payload["powerWatts"] = v }
    if let v = voltageVolts { payload["voltageVolts"] = v }
    if let v = amperageAmps { payload["amperageAmps"] = v }
    if let v = adapterWatts { payload["adapterWatts"] = v }
    if let v = healthPercent { payload["healthPercent"] = v }
    if let v = cycleCount { payload["cycleCount"] = v }
    if let v = temperatureCelsius { payload["temperatureCelsius"] = v }
    return payload
  }

  private func defaultOutputAudioDevice() -> AudioDeviceID? {
    var deviceId = AudioDeviceID(0)
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyDefaultOutputDevice,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain
    )
    let status = AudioObjectGetPropertyData(
      AudioObjectID(kAudioObjectSystemObject),
      &address,
      0,
      nil,
      &size,
      &deviceId
    )
    if status != noErr || deviceId == kAudioObjectUnknown {
      return nil
    }
    return deviceId
  }

  private func readSystemAudioState() -> [String: Any] {
    guard let deviceId = defaultOutputAudioDevice() else {
      return ["supported": false, "isMuted": false, "volume": 1.0]
    }

    var isMuted = false
    var muteVal: UInt32 = 0
    var muteSize = UInt32(MemoryLayout<UInt32>.size)
    var muteAddr = AudioObjectPropertyAddress(
      mSelector: kAudioDevicePropertyMute,
      mScope: kAudioDevicePropertyScopeOutput,
      mElement: kAudioObjectPropertyElementMain
    )
    if AudioObjectHasProperty(deviceId, &muteAddr),
       AudioObjectGetPropertyData(deviceId, &muteAddr, 0, nil, &muteSize, &muteVal) == noErr {
      isMuted = (muteVal != 0)
    }

    var volume: Float32 = 1.0
    var volSize = UInt32(MemoryLayout<Float32>.size)
    var virtualAddr = AudioObjectPropertyAddress(
      mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
      mScope: kAudioDevicePropertyScopeOutput,
      mElement: kAudioObjectPropertyElementMain
    )
    if AudioObjectHasProperty(deviceId, &virtualAddr),
       AudioObjectGetPropertyData(deviceId, &virtualAddr, 0, nil, &volSize, &volume) == noErr {
      // volume populated
    } else {
      var chAddr = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyVolumeScalar,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: 1
      )
      if AudioObjectHasProperty(deviceId, &chAddr) {
        AudioObjectGetPropertyData(deviceId, &chAddr, 0, nil, &volSize, &volume)
      }
    }

    return [
      "supported": true,
      "isMuted": isMuted || volume <= 0.001,
      "volume": Double(max(0.0, min(1.0, volume))),
    ]
  }

  private func writeSystemAudio(volume: Double?, muted: Bool?) -> Bool {
    guard let deviceId = defaultOutputAudioDevice() else { return false }
    var ok = true

    if let muted = muted {
      var muteVal: UInt32 = muted ? 1 : 0
      var muteAddr = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
      )
      if AudioObjectHasProperty(deviceId, &muteAddr) {
        let status = AudioObjectSetPropertyData(
          deviceId,
          &muteAddr,
          0,
          nil,
          UInt32(MemoryLayout<UInt32>.size),
          &muteVal
        )
        if status != noErr { ok = false }
      }
    }

    if let volume = volume {
      var vol = Float32(max(0.0, min(1.0, volume)))
      var virtualAddr = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
      )
      if AudioObjectHasProperty(deviceId, &virtualAddr) {
        let status = AudioObjectSetPropertyData(
          deviceId,
          &virtualAddr,
          0,
          nil,
          UInt32(MemoryLayout<Float32>.size),
          &vol
        )
        if status != noErr { ok = false }
      }
    }
    return ok
  }

  private func readLaunchAtLogin() -> [String: Any] {
    if #available(macOS 13.0, *) {
      let enabled = SMAppService.mainApp.status == .enabled
      return ["supported": true, "enabled": enabled, "managedByStore": false]
    }
    return ["supported": false, "enabled": false, "managedByStore": false]
  }

  private func writeLaunchAtLogin(enabled: Bool) -> [String: Any] {
    if #available(macOS 13.0, *) {
      do {
        if enabled {
          try SMAppService.mainApp.register()
        } else {
          try SMAppService.mainApp.unregister()
        }
        return [
          "ok": true,
          "enabled": SMAppService.mainApp.status == .enabled,
          "managedByStore": false,
        ]
      } catch {
        return [
          "ok": false,
          "enabled": SMAppService.mainApp.status == .enabled,
          "managedByStore": false,
        ]
      }
    }
    return ["ok": false, "enabled": false, "managedByStore": false]
  }

  private func postNativeNotification(
    id: String,
    title: String,
    body: String,
    critical: Bool,
    result: @escaping FlutterResult
  ) {
    guard Bundle.main.bundleIdentifier != nil else {
      result(["ok": false])
      return
    }
    let center = UNUserNotificationCenter.current()
    center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
      guard granted else {
        DispatchQueue.main.async { result(["ok": false]) }
        return
      }
      let content = UNMutableNotificationContent()
      content.title = title
      content.body = body
      content.sound = .default
      if #available(macOS 12.0, *) {
        content.interruptionLevel = critical ? .timeSensitive : .active
      }
      let req = UNNotificationRequest(identifier: id, content: content, trigger: nil)
      center.add(req) { err in
        DispatchQueue.main.async { result(["ok": err == nil]) }
      }
    }
  }
}

class MainFlutterWindow: NSWindow {
  private let nativeBridge = BatterieNativeBridge()

  override func awakeFromNib() {
    let glassViewController = GlassViewController()
    let windowFrame = self.frame
    self.contentViewController = glassViewController
    self.setFrame(windowFrame, display: true)

    isOpaque = false
    backgroundColor = .clear
    titlebarAppearsTransparent = true
    titleVisibility = .hidden
    styleMask.insert(.fullSizeContentView)
    isMovableByWindowBackground = true
    hasShadow = true

    RegisterGeneratedPlugins(registry: glassViewController.flutterViewController)
    // Gene - Dec, 26, 2026: attach BatterieNativeBridge to Flutter engine messenger
    nativeBridge.attach(
      to: glassViewController.flutterViewController.registrar(forPlugin: "BatterieNativeBridge")
    )

    super.awakeFromNib()
  }
}
