// Gene - Dec, 26, 2026: zero-spawn Win32/IOCTL_BATTERY telemetry, WASAPI mute/volume, Registry startup, and power event channel

#include "native_channel.h"

#include <initguid.h>
#include <batclass.h>
#include <devguid.h>
#include <endpointvolume.h>
#include <flutter/event_stream_handler_functions.h>
#include <flutter/standard_method_codec.h>
#include <mmdeviceapi.h>
#include <setupapi.h>
#include <shellapi.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cwctype>
#include <vector>

namespace {

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  int needed = MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(),
                                   static_cast<int>(utf8.size()), nullptr, 0);
  if (needed <= 0) return std::wstring();
  std::wstring wide(static_cast<size_t>(needed), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()),
                      &wide[0], needed);
  return wide;
}

std::wstring GetExecutablePath() {
  std::vector<wchar_t> buf(MAX_PATH);
  DWORD len = GetModuleFileNameW(nullptr, buf.data(),
                                 static_cast<DWORD>(buf.size()));
  while (len == buf.size() && buf.size() < 32768) {
    buf.resize(buf.size() * 2);
    len = GetModuleFileNameW(nullptr, buf.data(),
                             static_cast<DWORD>(buf.size()));
  }
  return std::wstring(buf.data(), len);
}

int64_t NowEpochMs() {
  return std::chrono::duration_cast<std::chrono::milliseconds>(
             std::chrono::system_clock::now().time_since_epoch())
      .count();
}

}  // namespace

BatterieNativeChannel::BatterieNativeChannel() = default;
BatterieNativeChannel::~BatterieNativeChannel() = default;

void BatterieNativeChannel::Register(flutter::BinaryMessenger* messenger,
                                     HWND window_handle) {
  hwnd_ = window_handle;

  method_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "com.batterie/native",
          &flutter::StandardMethodCodec::GetInstance());

  method_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });

  event_channel_ =
      std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
          messenger, "com.batterie/native_events",
          &flutter::StandardMethodCodec::GetInstance());

  auto handler = std::make_unique<
      flutter::StreamHandlerFunctions<flutter::EncodableValue>>(
      [this](const flutter::EncodableValue*,
             std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&&
                 events)
          -> std::unique_ptr<
              flutter::StreamHandlerError<flutter::EncodableValue>> {
        std::lock_guard<std::mutex> lock(sink_mutex_);
        event_sink_ = std::move(events);
        return nullptr;
      },
      [this](const flutter::EncodableValue*)
          -> std::unique_ptr<
              flutter::StreamHandlerError<flutter::EncodableValue>> {
        std::lock_guard<std::mutex> lock(sink_mutex_);
        event_sink_.reset();
        return nullptr;
      });

  event_channel_->SetStreamHandler(std::move(handler));
}

void BatterieNativeChannel::EmitSystemEvent(const std::string& type) {
  std::lock_guard<std::mutex> lock(sink_mutex_);
  if (!event_sink_) return;
  flutter::EncodableMap payload;
  payload[flutter::EncodableValue("type")] = flutter::EncodableValue(type);
  payload[flutter::EncodableValue("timestampMs")] =
      flutter::EncodableValue(NowEpochMs());
  event_sink_->Success(flutter::EncodableValue(payload));
}

void BatterieNativeChannel::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();

  if (method == "getBatteryTelemetry") {
    result->Success(flutter::EncodableValue(ReadBatteryTelemetry()));
    return;
  }

  if (method == "getSystemAudioState") {
    result->Success(flutter::EncodableValue(ReadSystemAudioState()));
    return;
  }

  if (method == "setSystemAudio") {
    bool has_volume = false;
    double volume = 1.0;
    bool has_muted = false;
    bool muted = false;
    if (const auto* args =
            std::get_if<flutter::EncodableMap>(call.arguments())) {
      auto vol_it = args->find(flutter::EncodableValue("volume"));
      if (vol_it != args->end() && std::holds_alternative<double>(vol_it->second)) {
        has_volume = true;
        volume = std::get<double>(vol_it->second);
      }
      auto mute_it = args->find(flutter::EncodableValue("muted"));
      if (mute_it != args->end() && std::holds_alternative<bool>(mute_it->second)) {
        has_muted = true;
        muted = std::get<bool>(mute_it->second);
      }
    }
    flutter::EncodableMap resp;
    resp[flutter::EncodableValue("ok")] = flutter::EncodableValue(
        WriteSystemAudio(has_volume, volume, has_muted, muted));
    result->Success(flutter::EncodableValue(resp));
    return;
  }

  if (method == "getLaunchAtLogin") {
    result->Success(flutter::EncodableValue(ReadLaunchAtLogin()));
    return;
  }

  if (method == "setLaunchAtLogin") {
    bool enabled = false;
    if (const auto* args =
            std::get_if<flutter::EncodableMap>(call.arguments())) {
      auto it = args->find(flutter::EncodableValue("enabled"));
      if (it != args->end() && std::holds_alternative<bool>(it->second)) {
        enabled = std::get<bool>(it->second);
      }
    }
    result->Success(flutter::EncodableValue(WriteLaunchAtLogin(enabled)));
    return;
  }

  if (method == "showNativeNotification") {
    std::string title = "Batterie";
    std::string body;
    if (const auto* args =
            std::get_if<flutter::EncodableMap>(call.arguments())) {
      auto t_it = args->find(flutter::EncodableValue("title"));
      if (t_it != args->end() && std::holds_alternative<std::string>(t_it->second)) {
        title = std::get<std::string>(t_it->second);
      }
      auto b_it = args->find(flutter::EncodableValue("body"));
      if (b_it != args->end() && std::holds_alternative<std::string>(b_it->second)) {
        body = std::get<std::string>(b_it->second);
      }
    }
    flutter::EncodableMap resp;
    resp[flutter::EncodableValue("ok")] =
        flutter::EncodableValue(ShowBalloonNotification(title, body));
    result->Success(flutter::EncodableValue(resp));
    return;
  }

  if (method == "getAppVersion") {
    result->Success(flutter::EncodableValue(ReadAppVersion()));
    return;
  }

  result->NotImplemented();
}

flutter::EncodableMap BatterieNativeChannel::ReadBatteryTelemetry() {
  flutter::EncodableMap out;
  SYSTEM_POWER_STATUS sps{};
  if (!GetSystemPowerStatus(&sps)) {
    out[flutter::EncodableValue("hasBattery")] = flutter::EncodableValue(false);
    return out;
  }

  const bool has_battery = (sps.BatteryFlag != 128 && sps.BatteryFlag != 255);
  const int percentage =
      (sps.BatteryLifePercent <= 100) ? static_cast<int>(sps.BatteryLifePercent) : 100;
  const bool is_on_ac = (sps.ACLineStatus == 1);
  const bool is_charging = is_on_ac || ((sps.BatteryFlag & 8) != 0);
  const bool is_fully_charged =
      is_on_ac && percentage >= 100 && ((sps.BatteryFlag & 8) == 0);

  out[flutter::EncodableValue("hasBattery")] =
      flutter::EncodableValue(has_battery);
  out[flutter::EncodableValue("percentage")] =
      flutter::EncodableValue(has_battery ? percentage : 100);
  out[flutter::EncodableValue("isCharging")] =
      flutter::EncodableValue(has_battery ? is_charging : true);
  out[flutter::EncodableValue("isOnAc")] =
      flutter::EncodableValue(has_battery ? is_on_ac : true);
  out[flutter::EncodableValue("isFullyCharged")] =
      flutter::EncodableValue(is_fully_charged);
  out[flutter::EncodableValue("isBatterySaver")] =
      flutter::EncodableValue(sps.SystemStatusFlag == 1);

  if (has_battery && !is_on_ac && sps.BatteryLifeTime != 0xFFFFFFFFUL &&
      sps.BatteryLifeTime > 60) {
    out[flutter::EncodableValue("timeRemainingMinutes")] =
        flutter::EncodableValue(static_cast<int>(sps.BatteryLifeTime / 60));
  }

  if (!has_battery) {
    return out;
  }

  // Query detailed pack metrics via IOCTL_BATTERY without spawning PowerShell.
  HDEVINFO hdev = SetupDiGetClassDevsW(
      &GUID_DEVCLASS_BATTERY, nullptr, nullptr,
      DIGCF_PRESENT | DIGCF_DEVICEINTERFACE);
  if (hdev == INVALID_HANDLE_VALUE) {
    return out;
  }

  SP_DEVICE_INTERFACE_DATA did{};
  did.cbSize = sizeof(did);
  if (SetupDiEnumDeviceInterfaces(hdev, nullptr, &GUID_DEVCLASS_BATTERY, 0,
                                  &did)) {
    DWORD required_size = 0;
    SetupDiGetDeviceInterfaceDetailW(hdev, &did, nullptr, 0, &required_size,
                                     nullptr);
    if (required_size > 0) {
      std::vector<BYTE> detail_buf(required_size);
      auto* detail =
          reinterpret_cast<PSP_DEVICE_INTERFACE_DETAIL_DATA_W>(detail_buf.data());
      detail->cbSize = sizeof(SP_DEVICE_INTERFACE_DETAIL_DATA_W);

      if (SetupDiGetDeviceInterfaceDetailW(hdev, &did, detail, required_size,
                                           nullptr, nullptr)) {
        HANDLE hbat = CreateFileW(detail->DevicePath,
                                  GENERIC_READ | GENERIC_WRITE,
                                  FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr,
                                  OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (hbat != INVALID_HANDLE_VALUE) {
          ULONG wait = 0;
          ULONG tag = 0;
          DWORD bytes = 0;
          if (DeviceIoControl(hbat, IOCTL_BATTERY_QUERY_TAG, &wait, sizeof(wait),
                              &tag, sizeof(tag), &bytes, nullptr) &&
              tag != 0) {
            BATTERY_QUERY_INFORMATION bqi{};
            bqi.BatteryTag = tag;
            bqi.InformationLevel = BatteryInformation;

            BATTERY_INFORMATION bi{};
            if (DeviceIoControl(hbat, IOCTL_BATTERY_QUERY_INFORMATION, &bqi,
                                sizeof(bqi), &bi, sizeof(bi), &bytes, nullptr)) {
              if (bi.DesignedCapacity > 0 && bi.FullChargedCapacity > 0) {
                double health =
                    (static_cast<double>(bi.FullChargedCapacity) /
                     static_cast<double>(bi.DesignedCapacity)) *
                    100.0;
                health = std::max(0.0, std::min(100.0, health));
                out[flutter::EncodableValue("healthPercent")] =
                    flutter::EncodableValue(health);
              }
              if (bi.CycleCount > 0) {
                out[flutter::EncodableValue("cycleCount")] =
                    flutter::EncodableValue(static_cast<int>(bi.CycleCount));
              }
            }

            // Battery temperature (0.1 Kelvin)
            bqi.InformationLevel = BatteryTemperature;
            ULONG raw_temp = 0;
            if (DeviceIoControl(hbat, IOCTL_BATTERY_QUERY_INFORMATION, &bqi,
                                sizeof(bqi), &raw_temp, sizeof(raw_temp), &bytes,
                                nullptr) &&
                raw_temp > 0) {
              double celsius = (static_cast<double>(raw_temp) / 10.0) - 273.15;
              if (celsius > -10.0 && celsius < 95.0) {
                out[flutter::EncodableValue("temperatureCelsius")] =
                    flutter::EncodableValue(celsius);
              }
            }

            // Instant status (voltage mV, charge/discharge rate mW)
            BATTERY_WAIT_STATUS bws{};
            bws.BatteryTag = tag;
            BATTERY_STATUS bs{};
            if (DeviceIoControl(hbat, IOCTL_BATTERY_QUERY_STATUS, &bws,
                                sizeof(bws), &bs, sizeof(bs), &bytes, nullptr)) {
              double voltage_v = 0.0;
              if (bs.Voltage != BATTERY_UNKNOWN_VOLTAGE && bs.Voltage > 0) {
                voltage_v = static_cast<double>(bs.Voltage) / 1000.0;
                out[flutter::EncodableValue("voltageVolts")] =
                    flutter::EncodableValue(voltage_v);
              }
              if (bs.Rate != static_cast<LONG>(BATTERY_UNKNOWN_RATE)) {
                double watts = static_cast<double>(bs.Rate) / 1000.0;
                if (std::abs(watts) < 350.0) {
                  out[flutter::EncodableValue("powerWatts")] =
                      flutter::EncodableValue(watts);
                  if (voltage_v > 0.5) {
                    out[flutter::EncodableValue("amperageAmps")] =
                        flutter::EncodableValue(watts / voltage_v);
                  }
                }
              }
            }
          }
          CloseHandle(hbat);
        }
      }
    }
  }

  SetupDiDestroyDeviceInfoList(hdev);
  return out;
}

flutter::EncodableMap BatterieNativeChannel::ReadSystemAudioState() {
  flutter::EncodableMap out;
  out[flutter::EncodableValue("supported")] = flutter::EncodableValue(false);
  out[flutter::EncodableValue("isMuted")] = flutter::EncodableValue(false);
  out[flutter::EncodableValue("volume")] = flutter::EncodableValue(1.0);

  IMMDeviceEnumerator* enumerator = nullptr;
  HRESULT hr = CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr,
                                CLSCTX_ALL, __uuidof(IMMDeviceEnumerator),
                                reinterpret_cast<void**>(&enumerator));
  if (FAILED(hr) || !enumerator) return out;

  IMMDevice* device = nullptr;
  hr = enumerator->GetDefaultAudioEndpoint(eRender, eConsole, &device);
  if (SUCCEEDED(hr) && device) {
    IAudioEndpointVolume* ep_vol = nullptr;
    hr = device->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL, nullptr,
                          reinterpret_cast<void**>(&ep_vol));
    if (SUCCEEDED(hr) && ep_vol) {
      BOOL muted = FALSE;
      float scalar = 1.0f;
      if (SUCCEEDED(ep_vol->GetMute(&muted)) &&
          SUCCEEDED(ep_vol->GetMasterVolumeLevelScalar(&scalar))) {
        out[flutter::EncodableValue("supported")] =
            flutter::EncodableValue(true);
        out[flutter::EncodableValue("isMuted")] =
            flutter::EncodableValue(muted != FALSE || scalar <= 0.001f);
        out[flutter::EncodableValue("volume")] = flutter::EncodableValue(
            static_cast<double>(std::max(0.0f, std::min(1.0f, scalar))));
      }
      ep_vol->Release();
    }
    device->Release();
  }
  enumerator->Release();
  return out;
}

bool BatterieNativeChannel::WriteSystemAudio(bool has_volume, double volume,
                                             bool has_muted, bool muted) {
  IMMDeviceEnumerator* enumerator = nullptr;
  HRESULT hr = CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr,
                                CLSCTX_ALL, __uuidof(IMMDeviceEnumerator),
                                reinterpret_cast<void**>(&enumerator));
  if (FAILED(hr) || !enumerator) return false;

  bool ok = false;
  IMMDevice* device = nullptr;
  hr = enumerator->GetDefaultAudioEndpoint(eRender, eConsole, &device);
  if (SUCCEEDED(hr) && device) {
    IAudioEndpointVolume* ep_vol = nullptr;
    hr = device->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL, nullptr,
                          reinterpret_cast<void**>(&ep_vol));
    if (SUCCEEDED(hr) && ep_vol) {
      ok = true;
      if (has_muted) {
        if (FAILED(ep_vol->SetMute(muted ? TRUE : FALSE, nullptr))) ok = false;
      }
      if (has_volume) {
        float v = static_cast<float>(std::max(0.0, std::min(1.0, volume)));
        if (FAILED(ep_vol->SetMasterVolumeLevelScalar(v, nullptr))) ok = false;
      }
      ep_vol->Release();
    }
    device->Release();
  }
  enumerator->Release();
  return ok;
}

bool BatterieNativeChannel::IsStoreMsixBuild() {
  std::wstring path = GetExecutablePath();
  std::transform(path.begin(), path.end(), path.begin(), [](wchar_t c) {
    return static_cast<wchar_t>(std::towlower(c));
  });
  return path.find(L"windowsapps") != std::wstring::npos;
}

flutter::EncodableMap BatterieNativeChannel::ReadLaunchAtLogin() {
  flutter::EncodableMap out;
  if (IsStoreMsixBuild()) {
    out[flutter::EncodableValue("supported")] = flutter::EncodableValue(false);
    out[flutter::EncodableValue("enabled")] = flutter::EncodableValue(false);
    out[flutter::EncodableValue("managedByStore")] =
        flutter::EncodableValue(true);
    return out;
  }

  HKEY key = nullptr;
  bool enabled = false;
  if (RegOpenKeyExW(HKEY_CURRENT_USER,
                    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run", 0,
                    KEY_READ, &key) == ERROR_SUCCESS) {
    DWORD type = 0;
    DWORD size = 0;
    if (RegQueryValueExW(key, L"Batterie", nullptr, &type, nullptr, &size) ==
            ERROR_SUCCESS &&
        size > 0) {
      enabled = true;
    }
    RegCloseKey(key);
  }

  out[flutter::EncodableValue("supported")] = flutter::EncodableValue(true);
  out[flutter::EncodableValue("enabled")] = flutter::EncodableValue(enabled);
  out[flutter::EncodableValue("managedByStore")] =
      flutter::EncodableValue(false);
  return out;
}

flutter::EncodableMap BatterieNativeChannel::WriteLaunchAtLogin(bool enabled) {
  flutter::EncodableMap out;
  if (IsStoreMsixBuild()) {
    out[flutter::EncodableValue("ok")] = flutter::EncodableValue(false);
    out[flutter::EncodableValue("enabled")] = flutter::EncodableValue(false);
    out[flutter::EncodableValue("managedByStore")] =
        flutter::EncodableValue(true);
    return out;
  }

  HKEY key = nullptr;
  bool ok = false;
  if (RegOpenKeyExW(HKEY_CURRENT_USER,
                    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run", 0,
                    KEY_SET_VALUE, &key) == ERROR_SUCCESS) {
    if (enabled) {
      std::wstring value = L"\"" + GetExecutablePath() + L"\"";
      DWORD bytes = static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t));
      ok = (RegSetValueExW(key, L"Batterie", 0, REG_SZ,
                           reinterpret_cast<const BYTE*>(value.c_str()),
                           bytes) == ERROR_SUCCESS);
    } else {
      LONG rc = RegDeleteValueW(key, L"Batterie");
      ok = (rc == ERROR_SUCCESS || rc == ERROR_FILE_NOT_FOUND);
    }
    RegCloseKey(key);
  }

  out[flutter::EncodableValue("ok")] = flutter::EncodableValue(ok);
  out[flutter::EncodableValue("enabled")] =
      flutter::EncodableValue(ok ? enabled : !enabled);
  out[flutter::EncodableValue("managedByStore")] =
      flutter::EncodableValue(false);
  return out;
}

bool BatterieNativeChannel::ShowBalloonNotification(const std::string& title,
                                                    const std::string& body) {
  if (!hwnd_) return false;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = hwnd_;
  nid.uID = 4201;
  nid.uFlags = NIF_INFO | NIF_ICON;
  nid.dwInfoFlags = NIIF_INFO;
  nid.hIcon = LoadIcon(nullptr, IDI_INFORMATION);

  std::wstring w_title = Utf8ToWide(title);
  std::wstring w_body = Utf8ToWide(body);
  wcsncpy_s(nid.szInfoTitle, w_title.c_str(), _TRUNCATE);
  wcsncpy_s(nid.szInfo, w_body.c_str(), _TRUNCATE);

  Shell_NotifyIconW(NIM_ADD, &nid);
  BOOL ok = Shell_NotifyIconW(NIM_MODIFY, &nid);
  Shell_NotifyIconW(NIM_DELETE, &nid);
  return ok != FALSE;
}

flutter::EncodableMap BatterieNativeChannel::ReadAppVersion() {
  flutter::EncodableMap out;
#ifdef FLUTTER_VERSION
  std::string full(FLUTTER_VERSION);
  auto plus = full.find('+');
  std::string ver = (plus == std::string::npos) ? full : full.substr(0, plus);
#ifdef FLUTTER_VERSION_BUILD
  std::string build = (plus == std::string::npos)
                          ? std::to_string(FLUTTER_VERSION_BUILD)
                          : full.substr(plus + 1);
#else
  std::string build =
      (plus == std::string::npos) ? "1" : full.substr(plus + 1);
#endif
  out[flutter::EncodableValue("version")] = flutter::EncodableValue(ver);
  out[flutter::EncodableValue("buildNumber")] = flutter::EncodableValue(build);
#else
  out[flutter::EncodableValue("version")] = flutter::EncodableValue("2.0.0");
  out[flutter::EncodableValue("buildNumber")] = flutter::EncodableValue("6");
#endif
  return out;
}
