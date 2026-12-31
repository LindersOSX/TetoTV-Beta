#include "../../../windows/runner/teto_device_profile.h"
#include <iostream>
#include <set>
#include <string>

int main() {
  using Value = flutter::EncodableValue;
  using Map = flutter::EncodableMap;
  using List = flutter::EncodableList;
  const auto monitor = MonitorFromPoint(POINT{0, 0}, MONITOR_DEFAULTTOPRIMARY);
  const Map profile = teto_device::Scan(monitor);
  const std::set<std::string> allowed{"platform", "manufacturer", "model", "sdk",
    "abis", "videoProbeStatus", "displayProbeStatus", "audioProbeStatus", "codecs",
    "displayModes", "hdrTypes", "audioOutputs", "platformKey"};
  for (const auto& [key, value] : profile) {
    const auto* text = std::get_if<std::string>(&key);
    if (!text || !allowed.contains(*text)) return 1;
  }
  if (profile.at(Value("platform")) != Value("windows") ||
      profile.at(Value("manufacturer")) != Value("Windows") ||
      profile.at(Value("model")) != Value("PC")) return 2;
  for (const auto* field : {"videoProbeStatus", "displayProbeStatus", "audioProbeStatus"}) {
    const auto status = std::get<std::string>(profile.at(Value(field)));
    if (status != "available" && status != "unavailable" && status != "partial") return 3;
    std::cout << field << '=' << status << '\n';
  }
  for (const auto& codec : std::get<List>(profile.at(Value("codecs")))) {
    const auto& item = std::get<Map>(codec);
    const auto mime = std::get<std::string>(item.at(Value("mime")));
    if (mime != "video/avc" && mime != "video/hevc" && mime != "video/av01") return 4;
    if (item.at(Value("hardware")) != Value(true)) return 5;
    std::cout << "decoder=" << mime << " tenBit="
      << std::get<bool>(item.at(Value("tenBit"))) << '\n';
  }
  // A missing active monitor must not fall back to GPU 0 or claim HDR/decode.
  const auto absent = teto_device::Scan(nullptr);
  if (absent.contains(Value("platformKey")) ||
      absent.at(Value("videoProbeStatus")) != Value("unavailable") ||
      absent.at(Value("displayProbeStatus")) != Value("unavailable")) return 6;
  std::cout << "Native read-only probe and missing-monitor fallback passed.\n";
}
