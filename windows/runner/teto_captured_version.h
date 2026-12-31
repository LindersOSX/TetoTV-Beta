#pragma once
#include <cstdint>
#include <string>

// Keep the existing fixed-size crash record compatible across channel changes.
// This reserved numeric patch represents a captured two-component Public name.
inline constexpr uint32_t kTetoShortPublicPatch = 0xffffffffu;
inline std::string TetoCapturedVersion(uint32_t major, uint32_t minor, uint32_t patch) {
  auto value = std::to_string(major) + "." + std::to_string(minor);
  if (patch != kTetoShortPublicPatch) value += "." + std::to_string(patch);
  return value;
}
