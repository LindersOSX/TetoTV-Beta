#pragma once
#include <windows.h>
#include <shobjidl.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <functional>
#include <optional>

class TetoDesktopWorkflow {
 public:
  using Value = flutter::EncodableValue;
  explicit TetoDesktopWorkflow(HWND window);
  ~TetoDesktopWorkflow();
  std::function<void(const char*, const Value&)> event;
  void attachView(HWND view);
  bool Handle(const std::string& method, const Value* args, flutter::MethodResult<Value>* result);
  std::optional<LRESULT> WindowMessage(UINT message, WPARAM wparam, LPARAM lparam);
  bool mini() const { return mini_; }
  WINDOWPLACEMENT normalPlacement() const { return previous_; }
  void allowClose() { close_to_tray_ = false; }
 private:
  void Tray(bool enabled);
  void Restore();
  HWND window_;
  HWND view_ = nullptr;
  ITaskbarList3* taskbar_ = nullptr;
  bool tray_ = false, close_to_tray_ = false, mini_ = false;
  WINDOWPLACEMENT previous_{sizeof(WINDOWPLACEMENT)};
};
