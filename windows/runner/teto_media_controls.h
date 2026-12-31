#ifndef TETO_MEDIA_CONTROLS_H_
#define TETO_MEDIA_CONTROLS_H_

#include <windows.h>
#include <winrt/Windows.Media.h>
#include <flutter/encodable_value.h>

// SMTC callbacks run off the Flutter platform thread. Only numeric actions
// cross PostMessage; title/URLs and Flutter channel objects never do.
constexpr UINT kTetoMediaAction = WM_APP + 73;
class TetoMediaControls {
 public:
  explicit TetoMediaControls(HWND window);
  ~TetoMediaControls();
  bool Update(const flutter::EncodableValue* arguments);
  void Clear();
 private:
  winrt::Windows::Media::SystemMediaTransportControls controls_{nullptr};
  winrt::event_token buttons_{};
  winrt::event_token seek_{};
};
#endif
