#include "teto_desktop_bridge.h"
#include "teto_crash_capture.h"
#include "teto_notifications.h"
#include "teto_restart.h"
#include "teto_device_profile.h"

#include <bcrypt.h>
#include <algorithm>
#include <chrono>
#include <cstring>
#include <windowsx.h>

namespace {
using Value = flutter::EncodableValue;
using Map = flutter::EncodableMap;
using Bytes = std::vector<uint8_t>;
constexpr UINT kDeviceScanReady = WM_APP + 82;

const Value* Field(const Value* arguments, const char* key) {
  const auto* map = arguments ? std::get_if<Map>(arguments) : nullptr;
  if (!map) return nullptr;
  const auto found = map->find(Value(key));
  return found == map->end() ? nullptr : &found->second;
}
bool Boolean(const Value* arguments, const char* key) {
  const auto* value = Field(arguments, key);
  const auto* boolean = value ? std::get_if<bool>(value) : nullptr;
  return boolean && *boolean;
}
const Bytes* Component(const Value* arguments, const char* key) {
  const auto* field = Field(arguments, key);
  const auto* bytes = field ? std::get_if<Bytes>(field) : nullptr;
  return bytes && bytes->size() == 32 ? bytes : nullptr;
}
struct EcdhResources {
  BCRYPT_ALG_HANDLE algorithm = nullptr;
  BCRYPT_KEY_HANDLE local = nullptr, remote = nullptr;
  BCRYPT_SECRET_HANDLE secret = nullptr;
  ~EcdhResources() {
    if (secret) BCryptDestroySecret(secret);
    if (local) BCryptDestroyKey(local);
    if (remote) BCryptDestroyKey(remote);
    if (algorithm) BCryptCloseAlgorithmProvider(algorithm, 0);
  }
};
bool GenerateP256(Map& output) {
  EcdhResources key;
  if (BCryptOpenAlgorithmProvider(&key.algorithm, BCRYPT_ECDH_P256_ALGORITHM, nullptr, 0) < 0 ||
      BCryptGenerateKeyPair(key.algorithm, &key.local, 256, 0) < 0 ||
      BCryptFinalizeKeyPair(key.local, 0) < 0) return false;
  Bytes blob(sizeof(BCRYPT_ECCKEY_BLOB) + 96);
  ULONG size = 0;
  const bool ok = BCryptExportKey(key.local, nullptr, BCRYPT_ECCPRIVATE_BLOB,
      blob.data(), static_cast<ULONG>(blob.size()), &size, 0) >= 0 && size == blob.size();
  if (ok) {
    const auto start = blob.begin() + sizeof(BCRYPT_ECCKEY_BLOB);
    output = {{Value("x"), Value(Bytes(start, start + 32))},
              {Value("y"), Value(Bytes(start + 32, start + 64))},
              {Value("d"), Value(Bytes(start + 64, start + 96))}};
  }
  SecureZeroMemory(blob.data(), blob.size());
  return ok;
}
bool AgreeP256(const Value* arguments, Bytes& output) {
  const auto* d = Component(arguments, "privateD");
  const auto* x = Component(arguments, "localX");
  const auto* y = Component(arguments, "localY");
  const auto* rx = Component(arguments, "remoteX");
  const auto* ry = Component(arguments, "remoteY");
  if (!d || !x || !y || !rx || !ry) return false;
  EcdhResources key;
  if (BCryptOpenAlgorithmProvider(&key.algorithm, BCRYPT_ECDH_P256_ALGORITHM, nullptr, 0) < 0) return false;
  Bytes local(sizeof(BCRYPT_ECCKEY_BLOB) + 96), remote(sizeof(BCRYPT_ECCKEY_BLOB) + 64);
  BCRYPT_ECCKEY_BLOB private_header{BCRYPT_ECDH_PRIVATE_P256_MAGIC, 32};
  BCRYPT_ECCKEY_BLOB public_header{BCRYPT_ECDH_PUBLIC_P256_MAGIC, 32};
  std::memcpy(local.data(), &private_header, sizeof(private_header));
  std::memcpy(remote.data(), &public_header, sizeof(public_header));
  auto start = local.begin() + sizeof(private_header);
  std::copy(x->begin(), x->end(), start);
  std::copy(y->begin(), y->end(), start + 32);
  std::copy(d->begin(), d->end(), start + 64);
  start = remote.begin() + sizeof(public_header);
  std::copy(rx->begin(), rx->end(), start);
  std::copy(ry->begin(), ry->end(), start + 32);
  // Validation is deliberately not disabled with BCRYPT_NO_KEY_VALIDATION.
  bool ok = BCryptImportKeyPair(key.algorithm, nullptr, BCRYPT_ECCPRIVATE_BLOB,
      &key.local, local.data(), static_cast<ULONG>(local.size()), 0) >= 0 &&
      BCryptImportKeyPair(key.algorithm, nullptr, BCRYPT_ECCPUBLIC_BLOB,
      &key.remote, remote.data(), static_cast<ULONG>(remote.size()), 0) >= 0 &&
      BCryptSecretAgreement(key.local, key.remote, &key.secret, 0) >= 0;
  SecureZeroMemory(local.data(), local.size());
  if (!ok) return false;
  output.resize(32);
  ULONG size = 0;
  ok = BCryptDeriveKey(key.secret, BCRYPT_KDF_RAW_SECRET, nullptr, output.data(), 32, &size, 0) >= 0 && size == 32;
  if (ok) std::reverse(output.begin(), output.end()); // CNG raw secret is little-endian; WebCrypto uses big-endian.
  else SecureZeroMemory(output.data(), output.size());
  return ok;
}

// Overlapped writes are bounded even if Discord stops servicing its pipe.
bool WriteFrame(HANDLE pipe, uint32_t opcode, const std::string& json) {
  Bytes frame(8 + json.size());
  const uint32_t length = static_cast<uint32_t>(json.size());
  std::memcpy(frame.data(), &opcode, 4);
  std::memcpy(frame.data() + 4, &length, 4);
  std::memcpy(frame.data() + 8, json.data(), json.size());
  OVERLAPPED operation{};
  operation.hEvent = CreateEventW(nullptr, TRUE, FALSE, nullptr);
  if (!operation.hEvent) return false;
  DWORD written = 0;
  bool ok = WriteFile(pipe, frame.data(), static_cast<DWORD>(frame.size()), &written, &operation) != FALSE;
  if (!ok && GetLastError() == ERROR_IO_PENDING) {
    ok = WaitForSingleObject(operation.hEvent, 1500) == WAIT_OBJECT_0 &&
         GetOverlappedResult(pipe, &operation, &written, FALSE);
    if (!ok) {
      CancelIoEx(pipe, &operation);
      GetOverlappedResult(pipe, &operation, &written, TRUE);
    }
  }
  CloseHandle(operation.hEvent);
  return ok && written == frame.size();
}
}  // namespace

TetoDesktopBridge::TetoDesktopBridge(flutter::BinaryMessenger* messenger, HWND window)
    : window_(window), workflow_(window), gamepads_(window), media_controls_(window), channel_(std::make_unique<flutter::MethodChannel<Value>>(
          messenger, "dev.tetotv/windows", &flutter::StandardMethodCodec::GetInstance())) {
  channel_->SetMethodCallHandler([this](const auto& call, auto result) { Handle(call, std::move(result)); });
  workflow_.event = [this](const char* method, const Value& value) { channel_->InvokeMethod(method, std::make_unique<Value>(value)); };
  discord_thread_ = std::thread([this] { DiscordLoop(); });
}
TetoDesktopBridge::~TetoDesktopBridge() {
  channel_->SetMethodCallHandler(nullptr);
  if (device_scan_) {
    std::lock_guard<std::mutex> lock(device_scan_->mutex);
    device_scan_->cancelled = true;
  }
  device_scan_result_.reset();
  stopping_ = true;
  discord_enabled_ = false;
  if (discord_thread_.joinable()) discord_thread_.join();
  SetThreadExecutionState(ES_CONTINUOUS);
}
void TetoDesktopBridge::Handle(const flutter::MethodCall<Value>& call,
                              std::unique_ptr<flutter::MethodResult<Value>> result) {
  const auto& method = call.method_name();
  const auto* args = call.arguments();
  if (workflow_.Handle(method, args, result.get())) return;
  if (method == "getDeviceProfile") {
    CompleteDeviceScan();
    if (device_scan_result_) {
      result->Error("DEVICE_SCAN_BUSY", "A Windows device scan is still running.");
      return;
    }
    device_scan_result_ = std::move(result);
    device_scan_ = std::make_shared<DeviceScanState>();
    const auto state = device_scan_;
    const HWND window = window_;
    const HMONITOR monitor = MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST);
    // The worker owns only shared data, not this bridge, a Flutter result or
    // messenger. A wedged vendor probe cannot block UI/exit or touch a dead engine.
    std::thread([state, window, monitor] {
      std::optional<Map> profile;
      try { profile = teto_device::Scan(monitor); } catch (...) { /* fixed failure below */ }
      std::lock_guard<std::mutex> lock(state->mutex);
      if (state->cancelled) return;
      state->profile = std::move(profile);
      state->ready = true;
      PostMessageW(window, kDeviceScanReady, 0, 0);
    }).detach();
  } else if (method == "pollGamepads") {
    result->Success(gamepads_.Poll());
  } else if (method == "attachTorrentWorker") {
    const auto* value = Field(args, "pid");
    const auto* number = value ? std::get_if<int32_t>(value) : nullptr;
    result->Success(Value(number && *number > 0 && torrent_job_.Attach(static_cast<DWORD>(*number))));
  } else if (method == "attachExtensionController") {
    const auto* value = Field(args, "pid");
    const auto* number = value ? std::get_if<int32_t>(value) : nullptr;
    result->Success(Value(number && *number > 0 && extension_job_.Attach(
        static_cast<DWORD>(*number), TetoChildKind::ExtensionController)));
  } else if (method == "closeExtensionController") {
    extension_job_.Close();
    result->Success();
  } else if (method == "closeTorrentWorker") {
    torrent_job_.Close();
    result->Success();
  } else if (method == "clearScheduledNotifications") {
    teto_notifications::ClearAll();
    result->Success();
  } else if (method == "scheduleReminder") {
    result->Success(Value(teto_notifications::ScheduleReminder(args)));
  } else if (method == "syncEpisodeReleaseNotifications") {
    result->Success(Value(static_cast<int32_t>(teto_notifications::SyncReleases(args))));
  } else if (method == "setNativeCrashCapture") {
    result->Success(Value(teto_crash::SetEnabled(Boolean(args, "enabled"))));
  } else if (method == "pendingNativeCrash") {
    result->Success(teto_crash::Pending());
  } else if (method == "acknowledgeNativeCrash") {
    teto_crash::Acknowledge();
    result->Success();
  } else if (method == "getAppVersion") {
    wchar_t revision[32]{};
    DWORD revision_size = static_cast<DWORD>(sizeof(revision));
    const auto read_revision = RegGetValueW(HKEY_CURRENT_USER,
        L"Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\TetoTV",
        L"InstallRevision", RRF_RT_REG_SZ | RRF_SUBKEY_WOW6464KEY, nullptr,
        revision, &revision_size);
    std::string local_revision;
    if (read_revision == ERROR_SUCCESS) {
      for (const auto digit : revision) {
        if (digit == 0) break;
        if (digit < L'0' || digit > L'9') { local_revision.clear(); break; }
        local_revision.push_back(static_cast<char>(digit));
      }
    }
    result->Success(Value(Map{{Value("versionName"), Value(std::string(FLUTTER_VERSION))},
                              {Value("installationRevision"), Value(local_revision)},
                              {Value("versionCode"), Value(static_cast<int32_t>(FLUTTER_VERSION_BUILD))}}));
  } else if (method == "generatePhoneSetupP256KeyPair") {
    Map output;
    if (GenerateP256(output)) result->Success(Value(output));
    else result->Error("PHONE_SETUP_CRYPTO_OUTPUT", "Windows could not generate a secure pairing key.");
  } else if (method == "derivePhoneSetupP256SharedSecret") {
    Bytes output;
    if (AgreeP256(args, output)) result->Success(Value(output));
    else result->Error("PHONE_SETUP_CRYPTO_INPUT", "The P-256 pairing key is invalid.");
    if (!output.empty()) SecureZeroMemory(output.data(), output.size());
  } else if (method == "updateMediaSession") {
    const bool available = media_controls_.Update(args);
    SetThreadExecutionState(ES_CONTINUOUS | (Boolean(args, "playing") ? ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED : 0));
    result->Success(Value(available));
  } else if (method == "clearMediaSession") {
    media_controls_.Clear();
    SetThreadExecutionState(ES_CONTINUOUS);
    result->Success();
  } else if (method == "enableDesktopLifecycle") {
    lifecycle_enabled_ = true;
    result->Success();
  } else if (method == "completeClose") {
    if (close_pending_) {
      close_pending_ = false;
      close_approved_ = Boolean(args, "approved");
      if (close_approved_) PostMessageW(window_, WM_CLOSE, 0, 0);
    }
    result->Success();
  } else if (method == "getWindowPlacement") {
    WINDOWPLACEMENT saved{sizeof(WINDOWPLACEMENT)};
    if (workflow_.mini()) saved = workflow_.normalPlacement();
    else if (fullscreen_) saved = placement_;
    else GetWindowPlacement(window_, &saved);
    const auto& r = saved.rcNormalPosition;
    result->Success(Value(Map{{Value("left"), Value(static_cast<int32_t>(r.left))}, {Value("top"), Value(static_cast<int32_t>(r.top))},
      {Value("right"), Value(static_cast<int32_t>(r.right))}, {Value("bottom"), Value(static_cast<int32_t>(r.bottom))},
      {Value("maximized"), Value(saved.showCmd == SW_SHOWMAXIMIZED ||
          (saved.flags & WPF_RESTORETOMAXIMIZED) != 0)}}));
  } else if (method == "restoreWindowPlacement") {
    auto number = [&](const char* key) -> int32_t {
      const auto* field = Field(args, key);
      const auto* value = field ? std::get_if<int32_t>(field) : nullptr;
      return value ? *value : INT32_MIN;
    };
    const auto left = number("left"), top = number("top"), right = number("right"), bottom = number("bottom");
    const bool valid = left >= -100000 && top >= -100000 && right <= 100000 && bottom <= 100000 &&
        static_cast<int64_t>(right) - left >= 320 && static_cast<int64_t>(right) - left <= 32768 &&
        static_cast<int64_t>(bottom) - top >= 240 && static_cast<int64_t>(bottom) - top <= 32768;
    if (valid && !fullscreen_) {
      WINDOWPLACEMENT saved{sizeof(WINDOWPLACEMENT)};
      saved.showCmd = Boolean(args, "maximized") ? SW_SHOWMAXIMIZED : SW_SHOWNORMAL;
      saved.rcNormalPosition = RECT{left, top, right, bottom};
      // Workspace coordinates belong to SetWindowPlacement. It also rescues
      // off-screen windows after monitors/work areas have changed.
      result->Success(Value(SetWindowPlacement(window_, &saved) != FALSE));
    } else result->Success(Value(false));
  } else if (method == "keepAwake") {
    SetThreadExecutionState(ES_CONTINUOUS | (Boolean(args, "enabled") ? ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED : 0));
    result->Success();
  } else if (method == "toggleFullscreen") {
    SetFullscreen(!fullscreen_);
    result->Success(Value(fullscreen_));
  } else if (method == "setFullscreen") {
    SetFullscreen(Boolean(args, "enabled"));
    result->Success(Value(fullscreen_));
  } else if (method == "restartApplication") {
    if (close_pending_ || restart_pending_) {
      result->Error("RESTART_BUSY", "TetoTV is already closing or restarting.");
    } else if (!teto_restart::LaunchReplacement()) {
      // Do not close the existing session if the replacement could not start.
      result->Error("RESTART_FAILED", "TetoTV could not start its replacement.");
    } else {
      restart_pending_ = true;
      // Dart already saved placement and approved all lifecycle cleanup.
      close_approved_ = true;
      result->Success(Value(true));
      PostMessageW(window_, WM_CLOSE, 0, 0);
    }
  } else if (method == "closeApplication") {
    result->Success();
    PostMessageW(window_, WM_CLOSE, 0, 0);
  } else if (method == "discordEnable") {
    discord_enabled_ = Boolean(args, "enabled");
    if (!discord_enabled_) {
      std::lock_guard<std::mutex> lock(discord_mutex_);
      activity_.clear();
      ++activity_revision_;
      discord_frames_.clear();
    }
    result->Success();
  } else if (method == "discordReady") {
    std::lock_guard<std::mutex> lock(discord_mutex_);
    discord_ready_ = discord_connected_ && discord_enabled_;
    result->Success();
  } else if (method == "discordSetActivity") {
    const auto* value = Field(args, "json");
    const auto* json = value ? std::get_if<std::string>(value) : nullptr;
    if (!json || json->size() > 16 * 1024) {
      result->Error("DISCORD_ACTIVITY_INVALID", "The Discord activity is invalid.");
      return;
    }
    if (discord_enabled_) {
      std::lock_guard<std::mutex> lock(discord_mutex_);
      activity_ = *json;
      ++activity_revision_;
    }
    result->Success();
  } else if (method == "discordPoll") {
    std::lock_guard<std::mutex> lock(discord_mutex_);
    flutter::EncodableList frames;
    for (const auto& frame : discord_frames_) frames.emplace_back(frame);
    discord_frames_.clear();
    result->Success(Value(Map{{Value("connected"), Value(discord_connected_)},
                              {Value("frames"), Value(frames)}}));
  } else result->NotImplemented();
}
std::optional<LRESULT> TetoDesktopBridge::WindowMessage(UINT message, WPARAM wparam, LPARAM lparam) {
  if (message == kDeviceScanReady) { CompleteDeviceScan(); return 0; }
  if (close_approved_ || restart_pending_) workflow_.allowClose();
  if (const auto result = workflow_.WindowMessage(message, wparam, lparam)) return result;
  auto event = [&](const char* name, Map data = {}) {
    channel_->InvokeMethod(name, std::make_unique<Value>(data));
  };
  if (message == WM_CLOSE && lifecycle_enabled_ && !close_approved_) {
    if (!close_pending_) { close_pending_ = true; event("closeRequested"); }
    return 0;
  }
  if (message == WM_POWERBROADCAST && wparam == PBT_APMSUSPEND) {
    event("systemSuspend");
    SetThreadExecutionState(ES_CONTINUOUS);
  } else if (message == WM_POWERBROADCAST && wparam == PBT_APMRESUMEAUTOMATIC) {
    event("systemResume");
  } else if (message == WM_EXITSIZEMOVE || (message == WM_SIZE &&
      (wparam == SIZE_MAXIMIZED || wparam == SIZE_RESTORED))) {
    if (lifecycle_enabled_) event("windowPlacementChanged");
  } else if (message == kTetoMediaAction) {
    const char* action = wparam == 1 ? "play" : wparam == 2 ? "pause" : "seekTo";
    event("mediaAction", Map{{Value("action"), Value(action)},
      {Value("value"), Value(static_cast<int64_t>(lparam))}});
    return 0;
  } else if (message == WM_APPCOMMAND) {
    const auto command = GET_APPCOMMAND_LPARAM(lparam);
    const char* action = nullptr;
    if (command == APPCOMMAND_MEDIA_PLAY_PAUSE) action = "toggle";
    if (command == APPCOMMAND_MEDIA_PLAY) action = "play";
    if (command == APPCOMMAND_MEDIA_PAUSE || command == APPCOMMAND_MEDIA_STOP) action = "pause";
    if (command == APPCOMMAND_MEDIA_NEXTTRACK) action = "next";
    if (command == APPCOMMAND_MEDIA_PREVIOUSTRACK) action = "previous";
    if (action) { event("mediaAction", Map{{Value("action"), Value(action)}}); return TRUE; }
  }
  return std::nullopt;
}
void TetoDesktopBridge::CompleteDeviceScan() {
  if (!device_scan_ || !device_scan_result_) return;
  std::lock_guard<std::mutex> lock(device_scan_->mutex);
  if (!device_scan_->ready) return;
  if (device_scan_->profile) device_scan_result_->Success(Value(*device_scan_->profile));
  else device_scan_result_->Error("DEVICE_SCAN_FAILED", "Windows could not complete the device scan.");
  device_scan_result_.reset();
}
void TetoDesktopBridge::SetFullscreen(bool enabled) {
  if (enabled == fullscreen_) return;
  if (enabled) {
    GetWindowPlacement(window_, &placement_);
    MONITORINFO monitor{sizeof(MONITORINFO)};
    if (!GetMonitorInfoW(MonitorFromWindow(window_, MONITOR_DEFAULTTONEAREST), &monitor)) return;
    SetWindowLongPtrW(window_, GWL_STYLE, GetWindowLongPtrW(window_, GWL_STYLE) & ~WS_OVERLAPPEDWINDOW);
    const auto& rect = monitor.rcMonitor;
    SetWindowPos(window_, HWND_TOP, rect.left, rect.top, rect.right - rect.left,
                 rect.bottom - rect.top, SWP_FRAMECHANGED | SWP_NOOWNERZORDER);
  } else {
    SetWindowLongPtrW(window_, GWL_STYLE, GetWindowLongPtrW(window_, GWL_STYLE) | WS_OVERLAPPEDWINDOW);
    SetWindowPlacement(window_, &placement_);
    SetWindowPos(window_, nullptr, 0, 0, 0, 0,
                 SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER);
  }
  fullscreen_ = enabled;
}
void TetoDesktopBridge::DiscordLoop() {
  HANDLE pipe = INVALID_HANDLE_VALUE;
  uint64_t sent_revision = 0;
  Bytes incoming;
  auto retry_at = std::chrono::steady_clock::now();
  const auto close_pipe = [&] {
    if (pipe != INVALID_HANDLE_VALUE) CloseHandle(pipe);
    pipe = INVALID_HANDLE_VALUE;
    incoming.clear();
    sent_revision = 0;
    std::lock_guard<std::mutex> lock(discord_mutex_);
    discord_connected_ = false;
    discord_ready_ = false;
    discord_frames_.clear();
    retry_at = std::chrono::steady_clock::now() + std::chrono::seconds(3);
  };
  while (!stopping_) {
    if (!discord_enabled_) {
      if (pipe != INVALID_HANDLE_VALUE) close_pipe();
      std::this_thread::sleep_for(std::chrono::milliseconds(100));
      continue;
    }
    if (pipe == INVALID_HANDLE_VALUE && std::chrono::steady_clock::now() >= retry_at) {
      for (int index = 0; index < 10; ++index) {
        const auto name = L"\\\\.\\pipe\\discord-ipc-" + std::to_wstring(index);
        pipe = CreateFileW(name.c_str(), GENERIC_READ | GENERIC_WRITE, 0,
                           nullptr, OPEN_EXISTING, FILE_FLAG_OVERLAPPED, nullptr);
        if (pipe != INVALID_HANDLE_VALUE) break;
      }
      if (pipe != INVALID_HANDLE_VALUE && WriteFrame(pipe, 0,
          R"({"v":1,"client_id":"1536801401710055474"})")) {
        std::lock_guard<std::mutex> lock(discord_mutex_);
        discord_connected_ = true;
      } else close_pipe();
    }
    if (pipe != INVALID_HANDLE_VALUE) {
      std::string pending;
      uint64_t revision = 0;
      {
        std::lock_guard<std::mutex> lock(discord_mutex_);
        revision = activity_revision_;
        if (discord_ready_ && revision != sent_revision) pending = activity_;
      }
      if (!pending.empty()) {
        if (!WriteFrame(pipe, 1, pending)) { close_pipe(); continue; }
        sent_revision = revision;
      }
      DWORD available = 0;
      if (!PeekNamedPipe(pipe, nullptr, 0, nullptr, &available, nullptr)) { close_pipe(); continue; }
      if (available) {
        uint8_t buffer[8192];
        DWORD read = 0;
        // Peek proved these bytes are available; the overlapped read still
        // owns an event so cancellation/shutdown cannot strand stack memory.
        OVERLAPPED operation{};
        operation.hEvent = CreateEventW(nullptr, TRUE, FALSE, nullptr);
        bool ok = operation.hEvent && ReadFile(pipe, buffer, std::min<DWORD>(available, sizeof(buffer)), &read, &operation);
        if (!ok && operation.hEvent && GetLastError() == ERROR_IO_PENDING) {
          ok = WaitForSingleObject(operation.hEvent, 1000) == WAIT_OBJECT_0 && GetOverlappedResult(pipe, &operation, &read, FALSE);
          if (!ok) { CancelIoEx(pipe, &operation); GetOverlappedResult(pipe, &operation, &read, TRUE); }
        }
        if (operation.hEvent) CloseHandle(operation.hEvent);
        if (!ok || incoming.size() + read > 128 * 1024) { close_pipe(); continue; }
        incoming.insert(incoming.end(), buffer, buffer + read);
        while (incoming.size() >= 8) {
          uint32_t opcode = 0, length = 0;
          std::memcpy(&opcode, incoming.data(), 4);
          std::memcpy(&length, incoming.data() + 4, 4);
          if (length > 64 * 1024) { close_pipe(); break; }
          if (incoming.size() < 8 + length) break;
          std::string payload(incoming.begin() + 8, incoming.begin() + 8 + length);
          incoming.erase(incoming.begin(), incoming.begin() + 8 + length);
          if (opcode == 2) { close_pipe(); break; }
          if (opcode == 3 && !WriteFrame(pipe, 4, payload)) { close_pipe(); break; }
          if (opcode == 1) {
            std::lock_guard<std::mutex> lock(discord_mutex_);
            if (discord_frames_.size() < 8) discord_frames_.push_back(std::move(payload));
          }
        }
      }
    }
    std::this_thread::sleep_for(std::chrono::milliseconds(100));
  }
  close_pipe();
}
