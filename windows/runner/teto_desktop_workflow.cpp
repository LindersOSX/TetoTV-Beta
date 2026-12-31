#include "teto_desktop_workflow.h"
#include <shellapi.h>
#include <shlobj.h>
#include <algorithm>
#include <cwctype>
#include <commctrl.h>
#include <string>
#include <vector>

namespace {
LRESULT CALLBACK ForwardDesktopInput(HWND window, UINT message, WPARAM wparam, LPARAM lparam, UINT_PTR id, DWORD_PTR parent) {
  if (message == WM_DROPFILES || message == WM_XBUTTONUP) {
    PostMessageW(reinterpret_cast<HWND>(parent), message, wparam, lparam);
    return message == WM_XBUTTONUP ? TRUE : 0;
  }
  if (message == WM_NCDESTROY) RemoveWindowSubclass(window, ForwardDesktopInput, id);
  return DefSubclassProc(window, message, wparam, lparam);
}
constexpr UINT kTrayMessage = WM_APP + 81;
const auto taskbarCreated = RegisterWindowMessageW(L"TaskbarCreated");
using Map = flutter::EncodableMap;
const flutter::EncodableValue* Field(const flutter::EncodableValue* args, const char* key) {
  const auto map = args ? std::get_if<Map>(args) : nullptr;
  if (!map) return nullptr;
  const auto found = map->find(flutter::EncodableValue(key));
  return found == map->end() ? nullptr : &found->second;
}
bool Bool(const flutter::EncodableValue* args, const char* key) {
  const auto value = Field(args, key);
  const auto result = value ? std::get_if<bool>(value) : nullptr;
  return result && *result;
}
int64_t Number(const flutter::EncodableValue* args, const char* key) {
  const auto value = Field(args, key);
  if (value) { if (auto n = std::get_if<int64_t>(value)) return *n; if (auto n = std::get_if<int32_t>(value)) return *n; }
  return 0;
}
std::wstring Wide(const std::string& input) {
  const auto count = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, input.data(), static_cast<int>(input.size()), nullptr, 0);
  if (count <= 0) return {};
  std::wstring output(count, 0);
  MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, input.data(), static_cast<int>(input.size()), output.data(), count);
  return output;
}
std::string Utf8(const std::wstring& input) {
  const auto count = WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, input.data(), static_cast<int>(input.size()), nullptr, 0, nullptr, nullptr);
  if (count <= 0) return {};
  std::string output(count, 0);
  WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, input.data(), static_cast<int>(input.size()), output.data(), count, nullptr, nullptr);
  return output;
}
}
TetoDesktopWorkflow::TetoDesktopWorkflow(HWND window) : window_(window) {}
void TetoDesktopWorkflow::attachView(HWND view) {
  view_ = view;
  SetWindowSubclass(view_, ForwardDesktopInput, 81, reinterpret_cast<DWORD_PTR>(window_));
}
TetoDesktopWorkflow::~TetoDesktopWorkflow() {
  if (view_ && IsWindow(view_)) {
    DragAcceptFiles(view_, FALSE);
    RemoveWindowSubclass(view_, ForwardDesktopInput, 81);
  }
  DragAcceptFiles(window_, FALSE);
  Tray(false);
  if (taskbar_) { taskbar_->SetProgressState(window_, TBPF_NOPROGRESS); taskbar_->Release(); }
}
void TetoDesktopWorkflow::Tray(bool enabled) {
  NOTIFYICONDATAW icon{sizeof(icon)};
  icon.hWnd = window_; icon.uID = 1;
  if (enabled) {
    icon.uFlags = NIF_ICON | NIF_TIP | NIF_MESSAGE;
    icon.uCallbackMessage = kTrayMessage;
    icon.hIcon = reinterpret_cast<HICON>(GetClassLongPtrW(window_, GCLP_HICON));
    wcscpy_s(icon.szTip, L"TetoTV - double-click to open");
    tray_ = Shell_NotifyIconW(NIM_ADD, &icon) != FALSE;
    if (tray_) { icon.uVersion = NOTIFYICON_VERSION_4; Shell_NotifyIconW(NIM_SETVERSION, &icon); }
  } else { Shell_NotifyIconW(NIM_DELETE, &icon); tray_ = false; }
}
void TetoDesktopWorkflow::Restore() {
  ShowWindow(window_, IsIconic(window_) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(window_);
}
bool TetoDesktopWorkflow::Handle(const std::string& method, const Value* args, flutter::MethodResult<Value>* result) {
  if (method == "enableDesktopWorkflow") {
    DragAcceptFiles(window_, TRUE);
    if (view_) DragAcceptFiles(view_, TRUE);
    result->Success(Value(true));
  } else if (method == "setCloseToTray") {
    close_to_tray_ = Bool(args, "enabled");
    if (close_to_tray_ && !tray_) Tray(true);
    if (!close_to_tray_) { Restore(); Tray(false); }
    result->Success(Value(!close_to_tray_ || tray_));
  } else if (method == "setTaskbarProgress") {
    if (!taskbar_) {
      if (SUCCEEDED(CoCreateInstance(CLSID_TaskbarList, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&taskbar_)))) taskbar_->HrInit();
    }
    if (taskbar_) {
      const auto total = std::max<int64_t>(0, Number(args, "total"));
      const auto done = std::clamp<int64_t>(Number(args, "done"), 0, total);
      const auto status = Bool(args, "active") ? (total > 0 ? TBPF_NORMAL : TBPF_INDETERMINATE) : Bool(args, "paused") ? TBPF_PAUSED : TBPF_NOPROGRESS;
      taskbar_->SetProgressState(window_, status);
      if (total > 0 && status != TBPF_NOPROGRESS) taskbar_->SetProgressValue(window_, done, total);
    }
    result->Success(Value(taskbar_ != nullptr));
  } else if (method == "revealLocalFile") {
    const auto value = Field(args, "path");
    const auto text = value ? std::get_if<std::string>(value) : nullptr;
    const auto path = text && text->size() <= 32767 ? Wide(*text) : std::wstring();
    // No shell commands, network/UNC paths, device namespaces or arbitrary URI.
    const bool local = path.size() >= 3 && iswalpha(path[0]) && path[1] == L':' && path[2] == L'\\' && path.find(L':', 2) == std::wstring::npos && path.find(L'\0') == std::wstring::npos;
    const auto attributes = local ? GetFileAttributesW(path.c_str()) : INVALID_FILE_ATTRIBUTES;
    PIDLIST_ABSOLUTE item = nullptr;
    bool opened = false;
    if (attributes != INVALID_FILE_ATTRIBUTES && !(attributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT)) && SUCCEEDED(SHParseDisplayName(path.c_str(), nullptr, &item, 0, nullptr))) {
      opened = SUCCEEDED(SHOpenFolderAndSelectItems(item, 0, nullptr, 0));
      CoTaskMemFree(item);
    }
    result->Success(Value(opened));
  } else if (method == "setMiniPlayer") {
    const auto enabled = Bool(args, "enabled");
    if (enabled != mini_) {
      if (enabled) {
        GetWindowPlacement(window_, &previous_);
        MONITORINFO monitor{sizeof(monitor)};
        if (!GetMonitorInfoW(MonitorFromWindow(window_, MONITOR_DEFAULTTONEAREST), &monitor)) { result->Success(Value(false)); return true; }
        const auto dpi = GetDpiForWindow(window_);
        const int width = MulDiv(480, dpi, 96), height = MulDiv(300, dpi, 96);
        ShowWindow(window_, SW_RESTORE);
        SetWindowPos(window_, HWND_TOPMOST, monitor.rcWork.right - width - 24, monitor.rcWork.bottom - height - 24, width, height, SWP_SHOWWINDOW);
      } else {
        SetWindowPos(window_, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE);
        SetWindowPlacement(window_, &previous_);
      }
      mini_ = enabled;
    }
    result->Success(Value(mini_));
  } else { return false; }
  return true;
}
std::optional<LRESULT> TetoDesktopWorkflow::WindowMessage(UINT message, WPARAM wparam, LPARAM lparam) {
  if (message == WM_DROPFILES) {
    const auto drop = reinterpret_cast<HDROP>(wparam);
    const auto count = DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
    flutter::EncodableList paths;
    if (count <= 20) for (UINT i = 0; i < count; ++i) {
      const auto length = DragQueryFileW(drop, i, nullptr, 0);
      if (!length || length > 32767) continue;
      std::vector<wchar_t> buffer(length + 1);
      DragQueryFileW(drop, i, buffer.data(), length + 1);
      paths.emplace_back(Utf8(std::wstring(buffer.data(), length)));
    }
    DragFinish(drop);
    if (event && !paths.empty()) event("filesDropped", Value(paths));
    return 0;
  }
  if (message == WM_XBUTTONUP) {
    if (event) event(GET_XBUTTON_WPARAM(wparam) == XBUTTON1 ? "navigateBack" : "navigateForward", Value());
    return TRUE;
  }
  if (message == WM_CLOSE && close_to_tray_ && tray_) {
    ShowWindow(window_, SW_HIDE);
    if (event) event("windowHiddenToTray", Value());
    return 0;
  }
  if (message == taskbarCreated && close_to_tray_) { tray_ = false; Tray(true); }
  if (message == kTrayMessage) {
    const auto action = LOWORD(lparam);
    if (action == WM_LBUTTONDBLCLK || action == NIN_SELECT) Restore();
    if (action == WM_CONTEXTMENU || action == WM_RBUTTONUP) {
      POINT point; GetCursorPos(&point);
      const auto menu = CreatePopupMenu();
      AppendMenuW(menu, MF_STRING, 1, L"Open TetoTV");
      AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
      AppendMenuW(menu, MF_STRING, 2, L"Quit TetoTV");
      SetForegroundWindow(window_);
      const auto chosen = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_NONOTIFY, point.x, point.y, 0, window_, nullptr);
      DestroyMenu(menu);
      if (chosen == 1) Restore();
      if (chosen == 2) { close_to_tray_ = false; Restore(); PostMessageW(window_, WM_CLOSE, 0, 0); }
    }
    return 0;
  }
  return std::nullopt;
}
