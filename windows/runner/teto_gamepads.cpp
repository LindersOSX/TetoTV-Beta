#include "teto_gamepads.h"
#define SDL_MAIN_HANDLED
#include <SDL3/SDL_main.h>
#include <algorithm>

namespace {
using Value = flutter::EncodableValue;
using Map = flutter::EncodableMap;
const char* Family(SDL_GamepadType type) {
  switch (type) {
    case SDL_GAMEPAD_TYPE_XBOX360:
    case SDL_GAMEPAD_TYPE_XBOXONE: return "xbox";
    case SDL_GAMEPAD_TYPE_PS3:
    case SDL_GAMEPAD_TYPE_PS4:
    case SDL_GAMEPAD_TYPE_PS5: return "playstation";
    case SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_PRO:
    case SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_JOYCON_LEFT:
    case SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_JOYCON_RIGHT:
    case SDL_GAMEPAD_TYPE_NINTENDO_SWITCH_JOYCON_PAIR: return "switch";
    default: return "standard";
  }
}
}

TetoGamepads::~TetoGamepads() {
  for (const auto& entry : controllers_) SDL_CloseGamepad(entry.second);
  if (initialized_) SDL_QuitSubSystem(SDL_INIT_GAMEPAD);
}

Value TetoGamepads::Poll() {
  if (!attempted_) {
    attempted_ = true;
    SDL_SetMainReady();
    // Flutter, not SDL, owns the window. The foreground gate below replaces
    // SDL's window-focus check; no input is injected into any other program.
    SDL_SetHint(SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS, "1");
    initialized_ = SDL_InitSubSystem(SDL_INIT_GAMEPAD);
  }
  const bool foreground = GetAncestor(GetForegroundWindow(), GA_ROOT) == window_;
  flutter::EncodableList values;
  if (initialized_) {
    SDL_Event event;
    for (int count = 0; count < 256 && SDL_PollEvent(&event); ++count) {}
    SDL_UpdateGamepads();
    for (auto entry = controllers_.begin(); entry != controllers_.end();) {
      if (!SDL_GamepadConnected(entry->second)) {
        SDL_CloseGamepad(entry->second);
        entry = controllers_.erase(entry);
      } else ++entry;
    }
    int count = 0;
    SDL_JoystickID* ids = SDL_GetGamepads(&count);
    if (ids) {
      for (int i = 0; i < std::min(count, 8); ++i) {
        if (controllers_.find(ids[i]) == controllers_.end()) {
          if (controllers_.size() >= 8) break;
          if (auto* pad = SDL_OpenGamepad(ids[i])) controllers_.emplace(ids[i], pad);
        }
      }
      SDL_free(ids);
    }
    for (const auto& entry : controllers_) {
      auto* pad = entry.second;
      int32_t buttons = 0;
      for (int i = 0; i <= SDL_GAMEPAD_BUTTON_DPAD_RIGHT; ++i) {
        if (SDL_GetGamepadButton(pad, static_cast<SDL_GamepadButton>(i))) buttons |= 1 << i;
      }
      values.emplace_back(Map{
        {Value("id"), Value(static_cast<int64_t>(entry.first))},
        {Value("family"), Value(std::string(Family(SDL_GetGamepadType(pad))))},
        {Value("buttons"), Value(buttons)},
        {Value("x"), Value(static_cast<int32_t>(SDL_GetGamepadAxis(pad, SDL_GAMEPAD_AXIS_LEFTX)))},
        {Value("y"), Value(static_cast<int32_t>(SDL_GetGamepadAxis(pad, SDL_GAMEPAD_AXIS_LEFTY)))},
      });
    }
  }
  return Value(Map{{Value("available"), Value(initialized_)},
                   {Value("foreground"), Value(foreground)},
                   {Value("controllers"), Value(values)}});
}
