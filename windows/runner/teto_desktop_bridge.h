#ifndef TETO_DESKTOP_BRIDGE_H_
#define TETO_DESKTOP_BRIDGE_H_

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>
#include <atomic>
#include <mutex>
#include <string>
#include <thread>
#include <vector>
#include "teto_gamepads.h"
#include "teto_media_controls.h"
#include "teto_child_job.h"
#include "teto_desktop_workflow.h"
#include <optional>
#include <memory>

// Owns only this window's native resources. Discord is opt-in, local IPC;
// no account tokens, browser cookies or private media URLs cross this adapter.
class TetoDesktopBridge {
 public:
  TetoDesktopBridge(flutter::BinaryMessenger* messenger, HWND window);
  ~TetoDesktopBridge();
  void attachView(HWND view) { workflow_.attachView(view); }
  std::optional<LRESULT> WindowMessage(UINT message, WPARAM wparam, LPARAM lparam);
 private:
  using Value = flutter::EncodableValue;
  void Handle(const flutter::MethodCall<Value>& call,
              std::unique_ptr<flutter::MethodResult<Value>> result);
  void DiscordLoop();
  void SetFullscreen(bool enabled);
  void CompleteDeviceScan();
  struct DeviceScanState {
    std::mutex mutex;
    bool cancelled = false;
    bool ready = false;
    std::optional<flutter::EncodableMap> profile;
  };
  std::shared_ptr<DeviceScanState> device_scan_;
  std::unique_ptr<flutter::MethodResult<Value>> device_scan_result_;
  HWND window_;
  TetoDesktopWorkflow workflow_;
  TetoGamepads gamepads_;
  TetoMediaControls media_controls_;
  TetoChildJob torrent_job_;
  TetoChildJob extension_job_;
  std::unique_ptr<flutter::MethodChannel<Value>> channel_;
  bool fullscreen_ = false;
  bool lifecycle_enabled_ = false;
  bool close_pending_ = false;
  bool close_approved_ = false;
  bool restart_pending_ = false;
  WINDOWPLACEMENT placement_{sizeof(WINDOWPLACEMENT)};
  std::atomic<bool> stopping_{false};
  std::atomic<bool> discord_enabled_{false};
  std::thread discord_thread_;
  std::mutex discord_mutex_;
  bool discord_connected_ = false;
  bool discord_ready_ = false;
  std::string activity_;
  uint64_t activity_revision_ = 0;
  std::vector<std::string> discord_frames_;
};
#endif
