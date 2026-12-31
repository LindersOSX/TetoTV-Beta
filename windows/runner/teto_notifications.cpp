#include "teto_notifications.h"
#include <windows.h>
#include <shlobj.h>
#include <propkey.h>
#include <propvarutil.h>
#include <wrl/client.h>
#include <winrt/Windows.Data.Xml.Dom.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.UI.Notifications.h>
#include <chrono>
#include <cstdio>
#include <string>

namespace teto_notifications {
namespace {
using Value = flutter::EncodableValue;
using Map = flutter::EncodableMap;
using namespace winrt::Windows::UI::Notifications;
const Value* Field(const Value* value, const char* key) {
  auto map = value ? std::get_if<Map>(value) : nullptr;
  if (!map) return nullptr;
  auto it = map->find(Value(key));
  return it == map->end() ? nullptr : &it->second;
}
int64_t Number(const Value* value, const char* key) {
  auto field = Field(value, key);
  if (field) {
    if (auto n = std::get_if<int64_t>(field)) return *n;
    if (auto n = std::get_if<int32_t>(field)) return *n;
  }
  return 0;
}
bool NotRedirected(const std::wstring& path) {
  const auto attributes = GetFileAttributesW(path.c_str());
  return attributes == INVALID_FILE_ATTRIBUTES || !(attributes & FILE_ATTRIBUTE_REPARSE_POINT);
}
bool EnsureShortcut() {
  // This is called only after an in-app notification/reminder opt-in, not at
  // startup or while synthetic native smoke tests run.
  PWSTR programs = nullptr;
  if (FAILED(SHGetKnownFolderPath(FOLDERID_Programs, KF_FLAG_DEFAULT, nullptr, &programs))) return false;
  std::wstring folder(programs);
  CoTaskMemFree(programs);
  folder += L"\\TetoTV";
  if (!NotRedirected(folder)) return false;
  CreateDirectoryW(folder.c_str(), nullptr);
  const std::wstring shortcut = folder + L"\\TetoTV notifications.lnk";
  if (!NotRedirected(shortcut)) return false;
  wchar_t executable[32768]{};
  const auto length = GetModuleFileNameW(nullptr, executable, ARRAYSIZE(executable));
  if (length == 0 || length >= ARRAYSIZE(executable)) return false;
  Microsoft::WRL::ComPtr<IShellLinkW> link;
  if (FAILED(CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&link))) ||
      FAILED(link->SetPath(executable)) || FAILED(link->SetDescription(L"TetoTV episode notifications"))) return false;
  Microsoft::WRL::ComPtr<IPropertyStore> properties;
  if (FAILED(link.As(&properties))) return false;
  PROPVARIANT app_id{};
  const auto initialized = InitPropVariantFromString(kAppId, &app_id);
  if (FAILED(initialized)) return false;
  const auto set = properties->SetValue(PKEY_AppUserModel_ID, app_id);
  PropVariantClear(&app_id);
  if (FAILED(set) || FAILED(properties->Commit())) return false;
  Microsoft::WRL::ComPtr<IPersistFile> file;
  return SUCCEEDED(link.As(&file)) && SUCCEEDED(file->Save(shortcut.c_str(), TRUE));
}
bool Schedule(ToastNotifier const& notifier, const Value* arguments, bool manual) {
  const auto mid = Number(arguments, "mediaId"), episode = Number(arguments, "episode");
  const auto at = Number(arguments, "atMillis");
  const auto now = std::chrono::duration_cast<std::chrono::milliseconds>(
      std::chrono::system_clock::now().time_since_epoch()).count();
  const auto title_value = Field(arguments, "title");
  const auto title = title_value ? std::get_if<std::string>(title_value) : nullptr;
  if (mid <= 0 || mid > INT32_MAX || episode <= 0 || episode > 100000 ||
      at <= now || at > now + 90LL * 86400000 || !title || title->empty() || title->size() > 2048) return false;
  const auto kind_value = Field(arguments, "kind");
  const auto kind = kind_value ? std::get_if<std::string>(kind_value) : nullptr;
  const bool dub = kind && *kind == "dub";
  wchar_t id[17]{};
  swprintf_s(id, L"%c%08x%05x%c", manual ? L'm' : L'a', static_cast<unsigned int>(mid),
      static_cast<unsigned int>(episode), dub ? L'd' : L's');
  auto xml = ToastNotificationManager::GetTemplateContent(ToastTemplateType::ToastText02);
  auto nodes = xml.GetElementsByTagName(L"text");
  nodes.Item(0).AppendChild(xml.CreateTextNode(winrt::to_hstring(*title)));
  const std::wstring detail = L"Episode " + std::to_wstring(episode) +
      (manual ? L" airs in 10 minutes" : dub ? L" dub is available" : L" is available");
  nodes.Item(1).AppendChild(xml.CreateTextNode(detail));
  ScheduledToastNotification toast(xml, winrt::clock::from_time_t(static_cast<time_t>(at / 1000)));
  toast.Id(id);
  for (auto const& existing : notifier.GetScheduledToastNotifications()) {
    if (existing.Id() == toast.Id()) notifier.RemoveFromSchedule(existing);
  }
  notifier.AddToSchedule(toast);
  return true;
}
}

bool ScheduleReminder(const Value* arguments) {
  try {
    if (!EnsureShortcut()) return false;
    auto notifier = ToastNotificationManager::CreateToastNotifier(kAppId);
    if (notifier.Setting() != NotificationSetting::Enabled) return false;
    return Schedule(notifier, arguments, true);
  } catch (...) { return false; }
}
int SyncReleases(const Value* arguments) {
  try {
    const auto field = Field(arguments, "notifications");
    const auto list = field ? std::get_if<flutter::EncodableList>(field) : nullptr;
    if (!list || list->size() > 150) return 0;
    if (!list->empty() && !EnsureShortcut()) return 0;
    auto notifier = ToastNotificationManager::CreateToastNotifier(kAppId);
    for (auto const& existing : notifier.GetScheduledToastNotifications()) {
      if (existing.Id().size() == 15 && existing.Id()[0] == L'a') notifier.RemoveFromSchedule(existing);
    }
    if (notifier.Setting() != NotificationSetting::Enabled) return 0;
    int count = 0;
    for (auto const& item : *list) if (Schedule(notifier, &item, false)) ++count;
    return count;
  } catch (...) { return 0; }
}
void ClearAll() {
  try {
    auto notifier = ToastNotificationManager::CreateToastNotifier(kAppId);
    for (auto const& existing : notifier.GetScheduledToastNotifications()) notifier.RemoveFromSchedule(existing);
    ToastNotificationManager::History().Clear(kAppId);
  } catch (...) {}
}
}
