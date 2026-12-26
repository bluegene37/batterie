# Batterie

<p align="center">
  <img src="assets/icons/app_logo.png" alt="Batterie Logo" width="128" height="128" />
</p>

<p align="center">
  <b>Native desktop battery monitor, bidirectional alarm system, and power insights utility for macOS and Windows.</b><br>
  Protect battery health at 80% and never let your laptop die unexpectedly again.
</p>

---

## Highlights (v2.0)

* **Zero-Spawn Native Hardware Telemetry**: Reads live battery percentage, charging state, real-time power flow (Watts), adapter wattage, battery health (max vs design capacity), cycle count, pack temperature, voltage/current, and time remaining directly through macOS IOKit (`AppleSmartBattery`) and Windows Win32 (`GetSystemPowerStatus` + `IOCTL_BATTERY`). No background PowerShell or `pmset` polling loops.
* **Instant OS Power & Sleep/Wake Events**: Event-driven updates via `IOPSNotificationCreateRunLoopSource` / `NSWorkspace` (macOS) and `WM_POWERBROADCAST` (Windows), with automatic single-instance window focus and desktop no-battery detection.
* **Bidirectional & Thermal Alarm Engine**:
  * **Low Battery rules**: ring when draining to or below a target percentage (auto-disarms on plug-in).
  * **Charge Limit rules**: remind you to unplug at 80% or 90% to protect lithium-ion longevity (auto-disarms on unplug).
  * **Thermal Warning rules**: alert when pack temperature rises above a Celsius limit (auto-clears after cooling down).
  * **Per-Rule Urgency**: choose full-window pulsing **Takeover**, non-intrusive **Gentle** chime + OS notification, or **Visual** only.
  * **Critical-Override Snooze & Per-Rule Hysteresis**: snoozing a 20% warning never suppresses a 10% or 5% emergency, with an exact live `MM:SS` snooze countdown.
* **Meeting Mode & Quiet Hours**: Pause alarms for 30m, 1h, 2h, or until unplugged from the header or tray, or schedule nightly Quiet Hours (*Visual only* or *Allow <= 10% critical*).
* **Audio Engine & Mute Safeguard**:
  * Six built-in alarm and chime presets: **Urgent Siren**, **Digital Alarm**, **Alert Bell**, **Gentle Chime**, **Sonar Pulse**, and **Emergency Klaxon**, plus custom `.mp3`, `.wav`, `.m4a`, `.aac`, `.aif`, and `.aiff` audio files.
  * Optional 15-second progressive volume ramp per rule.
  * System audio mute detection with an opt-in override that boosts system volume during critical takeovers and restores your prior mute/volume level automatically when silenced.
* **Opt-In Power Automation**: Attach HTTP POST JSON webhooks or custom shell commands (with `{{percentage}}`, `{{label}}`, `{{watts}}`, and `{{temp}}` template variables) to individual rules. Shell commands are omitted on Microsoft Store MSIX builds.
* **24-Hour Power Insights**: Custom-painted interactive 24h Battery % and Wattage trend chart with shaded charging zones, threshold reference lines, hover readouts, session drain-rate analytics, and a 100-entry activity log.
* **Adaptive Dual-Mode Cockpit**: Opens as a compact `440 x 680` 4-tab popover (`Monitor`, `Alarms`, `Insights`, `Settings`) and expands in one click to a resizable `840 x 620` two-column live cockpit.
* **Menu Bar, System Tray & Launch at Login**: Configurable macOS menu bar readout (`Icon only`, `83%`, `83% · 4:12`, or `83% · -12W`), quick Snooze/Dismiss/Meeting Mode actions in the tray menu, native Launch at Login (`SMAppService` on macOS, Startup Registry on Windows), and zero-secrets JSON settings export/import.
* **Verified Auto-Updates**: Checks GitHub Releases, verifies SHA-256 digests (`SHA256SUMS.txt`), swaps bundles with rollback on failure, and routes Microsoft Store MSIX installs to Microsoft Store updates.

---

## Architecture

```text
lib/
├── main.dart                          # Entry point, native channel & tray wiring
├── models/
│   ├── battery_info.dart              # Extended hardware telemetry & desktop detection
│   ├── threshold_rule.dart            # Low/high/thermal rules, urgency, automation hooks
│   ├── alarm_state.dart               # Idle, ringing, gentleAlert, snoozed states
│   ├── quiet_hours_config.dart        # Quiet Hours, Meeting Mode pause, menu bar modes
│   ├── power_history.dart             # 24h power samples, activity log, session metrics
│   ├── rule_presets.dart              # Balanced, Longevity 20-80%, Travel profiles
│   └── update_info.dart               # GitHub release & SHA256SUMS asset parsing
├── services/
│   ├── native_platform_service.dart   # First-party com.batterie/native bridge
│   ├── battery_service.dart           # Native telemetry + EWMA ETA + shell fallback
│   ├── alarm_engine.dart              # Pure-Dart rule evaluation & hysteresis engine
│   ├── alarm_service.dart             # 6 presets, custom audio, volume ramp, mute override
│   ├── power_history_service.dart     # Rolling 24h ring buffer & drain-rate analytics
│   ├── automation_service.dart        # Webhook POST & shell command runner
│   ├── settings_service.dart          # Preferences persistence & zero-secrets backup
│   ├── tray_window_service.dart       # Dual-mode window, menu bar title, tray menu
│   └── update_service.dart            # SHA-256 verified updater with rollback
├── controllers/
│   └── battery_alarm_controller.dart  # Reactive app controller
├── theme/
│   └── app_theme.dart                 # Precision Instrument Frost (light) & Obsidian (dark)
└── ui/
    ├── dashboard_screen.dart          # Adaptive compact popover & 2-column cockpit
    └── widgets/
        ├── battery_gauge.dart         # Hero battery bar with plotted threshold ticks
        ├── telemetry_strip.dart       # Health, cycles, temperature, voltage/current tiles
        ├── power_history_chart.dart   # Custom-painted 24h % & Watts chart
        ├── insights_panel.dart        # Chart, session drain stats, and activity log
        ├── threshold_list.dart        # Low/high/thermal rule list, presets, editor
        ├── settings_panel.dart        # Audio, Quiet Hours, menu bar, startup, backup
        ├── audio_settings_card.dart   # Sound presets, volume, snooze, repeat, updates
        ├── active_alarm_banner.dart   # Live snooze countdown, gentle alerts, pause, mute
        ├── alarm_takeover.dart        # Full-window pulsing alarm screen
        └── update_banner.dart         # In-app update progress & action banner
```

---

## Getting Started

### Prerequisites

* [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.47.2+)
* **macOS**: Xcode 15+ (macOS 13+ recommended for `SMAppService` Launch at Login)
* **Windows**: Visual Studio 2022 with Desktop development with C++ workload

### Run Locally

```bash
flutter pub get

# macOS
flutter run -d macos

# Windows
flutter run -d windows
```

### Build Release Binaries

```bash
# macOS
flutter build macos --release

# Windows
flutter build windows --release
```

### Analyze & Test

```bash
flutter analyze --no-fatal-infos
flutter test
```

---

## License
This project is open source and available under the [MIT License](LICENSE).
