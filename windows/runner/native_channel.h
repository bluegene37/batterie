// Gene - Dec, 26, 2026: first-party Windows native bridge for battery telemetry, WASAPI audio, startup registry, and power events

#ifndef RUNNER_NATIVE_CHANNEL_H_
#define RUNNER_NATIVE_CHANNEL_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/event_channel.h>
#include <flutter/event_sink.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <mutex>
#include <string>

class BatterieNativeChannel {
 public:
  BatterieNativeChannel();
  ~BatterieNativeChannel();

  void Register(flutter::BinaryMessenger* messenger, HWND window_handle);
  void EmitSystemEvent(const std::string& type);

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  flutter::EncodableMap ReadBatteryTelemetry();
  flutter::EncodableMap ReadSystemAudioState();
  bool WriteSystemAudio(bool has_volume, double volume, bool has_muted,
                        bool muted);
  flutter::EncodableMap ReadLaunchAtLogin();
  flutter::EncodableMap WriteLaunchAtLogin(bool enabled);
  bool ShowBalloonNotification(const std::string& title,
                               const std::string& body);
  flutter::EncodableMap ReadAppVersion();
  bool IsStoreMsixBuild();

  HWND hwnd_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      method_channel_;
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>>
      event_channel_;
  std::mutex sink_mutex_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> event_sink_;
};

#endif  // RUNNER_NATIVE_CHANNEL_H_
