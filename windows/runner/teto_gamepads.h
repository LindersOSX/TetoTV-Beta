#ifndef TETO_GAMEPADS_H_
#define TETO_GAMEPADS_H_

#include <flutter/encodable_value.h>
#include <windows.h>
#include <SDL3/SDL.h>
#include <map>

// SDL owns USB/Bluetooth mappings for Xbox, PlayStation and Switch families.
// No names, serial numbers, global keystrokes, rumble or device settings leave
// this adapter. Input is acted on only while our own window is foreground.
class TetoGamepads {
 public:
  explicit TetoGamepads(HWND window) : window_(window) {}
  ~TetoGamepads();
  flutter::EncodableValue Poll();
 private:
  HWND window_;
  bool initialized_ = false;
  bool attempted_ = false;
  std::map<SDL_JoystickID, SDL_Gamepad*> controllers_;
};
#endif
