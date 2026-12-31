#pragma once

#include <flutter/standard_method_codec.h>
#include <windows.h>

namespace teto_device {
// Read-only, bounded probes. Call on a worker, never the Flutter platform thread.
// Reports driver configurations, not proof of successful playback or passthrough.
flutter::EncodableMap Scan(HMONITOR monitor);
}
