#ifndef TETO_CRASH_CAPTURE_H_
#define TETO_CRASH_CAPTURE_H_
#include <flutter/encodable_value.h>
// Fixed numeric metadata only. No process dumps, stack memory, media URLs,
// account data, machine name, or arbitrary exception strings are captured.
namespace teto_crash {
void Initialize();
bool SetEnabled(bool enabled);
flutter::EncodableValue Pending();
void Acknowledge();
}
#endif
