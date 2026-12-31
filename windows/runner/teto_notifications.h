#ifndef TETO_NOTIFICATIONS_H_
#define TETO_NOTIFICATIONS_H_
#include <flutter/encodable_value.h>
namespace teto_notifications {
constexpr const wchar_t* kAppId = L"TetoTV.Desktop";
bool ScheduleReminder(const flutter::EncodableValue* arguments);
int SyncReleases(const flutter::EncodableValue* arguments);
void ClearAll();
}
#endif
