#include "teto_media_controls.h"
#include <systemmediatransportcontrolsinterop.h>
#include <winrt/Windows.Foundation.h>
#include <algorithm>

namespace {
using Value = flutter::EncodableValue;
const Value* Field(const Value* value, const char* key) {
  auto map = value ? std::get_if<flutter::EncodableMap>(value) : nullptr;
  if (!map) return nullptr;
  auto it = map->find(Value(key));
  return it == map->end() ? nullptr : &it->second;
}
int64_t Number(const Value* value, const char* key) {
  auto field = Field(value, key);
  if (!field) return 0;
  if (auto n = std::get_if<int64_t>(field)) return *n;
  if (auto n = std::get_if<int32_t>(field)) return *n;
  return 0;
}
}

TetoMediaControls::TetoMediaControls(HWND window) {
  using namespace winrt::Windows::Media;
  try {
    auto interop = winrt::get_activation_factory<SystemMediaTransportControls,
        ISystemMediaTransportControlsInterop>();
    winrt::check_hresult(interop->GetForWindow(window, winrt::guid_of<SystemMediaTransportControls>(),
        winrt::put_abi(controls_)));
    controls_.IsPlayEnabled(true);
    controls_.IsPauseEnabled(true);
    // Next/previous depend on episode/source policy. The shared player owns
    // those decisions; desktop controls deliberately expose play/pause/seek.
    controls_.IsNextEnabled(false);
    controls_.IsPreviousEnabled(false);
    buttons_ = controls_.ButtonPressed([window](auto const&, auto const& args) {
      if (args.Button() == SystemMediaTransportControlsButton::Play)
        PostMessageW(window, kTetoMediaAction, 1, 0);
      if (args.Button() == SystemMediaTransportControlsButton::Pause)
        PostMessageW(window, kTetoMediaAction, 2, 0);
      if (args.Button() == SystemMediaTransportControlsButton::Stop)
        PostMessageW(window, kTetoMediaAction, 2, 0);
    });
    seek_ = controls_.PlaybackPositionChangeRequested([window](auto const&, auto const& args) {
      const auto milliseconds = args.RequestedPlaybackPosition().count() / 10000;
      if (milliseconds >= 0 && milliseconds <= 7LL * 86400000)
        PostMessageW(window, kTetoMediaAction, 3, static_cast<LPARAM>(milliseconds));
    });
  } catch (...) { controls_ = nullptr; }
}

TetoMediaControls::~TetoMediaControls() {
  try {
    if (controls_) {
      controls_.ButtonPressed(buttons_);
      controls_.PlaybackPositionChangeRequested(seek_);
      Clear();
    }
  } catch (...) {}
}

bool TetoMediaControls::Update(const Value* arguments) {
  using namespace winrt::Windows::Media;
  if (!controls_) return false;
  try {
    const auto title_field = Field(arguments, "title");
    const auto title = title_field ? std::get_if<std::string>(title_field) : nullptr;
    if (!title || title->empty() || title->size() > 2048) return false;
    const auto playing_field = Field(arguments, "playing");
    const auto playing = playing_field ? std::get_if<bool>(playing_field) : nullptr;
    const auto duration = std::clamp<int64_t>(Number(arguments, "durationMs"), 0, 7LL * 86400000);
    const auto position = std::clamp<int64_t>(Number(arguments, "positionMs"), 0, duration);
    auto display = controls_.DisplayUpdater();
    display.Type(MediaPlaybackType::Video);
    display.AppMediaId(L"TetoTV");
    display.VideoProperties().Title(winrt::to_hstring(*title));
    const auto episode = std::clamp<int64_t>(Number(arguments, "episode"), 0, 100000);
    display.VideoProperties().Subtitle(episode > 0 ? L"Episode " + winrt::to_hstring(episode) : L"");
    display.Update();
    SystemMediaTransportControlsTimelineProperties timeline;
    timeline.StartTime(std::chrono::milliseconds(0));
    timeline.EndTime(std::chrono::milliseconds(duration));
    timeline.MinSeekTime(std::chrono::milliseconds(0));
    timeline.MaxSeekTime(std::chrono::milliseconds(duration));
    timeline.Position(std::chrono::milliseconds(position));
    controls_.UpdateTimelineProperties(timeline);
    controls_.PlaybackStatus(playing && *playing ? MediaPlaybackStatus::Playing : MediaPlaybackStatus::Paused);
    controls_.IsEnabled(true);
    return true;
  } catch (...) { return false; }
}

void TetoMediaControls::Clear() {
  if (!controls_) return;
  try {
    controls_.PlaybackStatus(winrt::Windows::Media::MediaPlaybackStatus::Closed);
    controls_.IsEnabled(false);
    controls_.DisplayUpdater().ClearAll();
    controls_.DisplayUpdater().Update();
  } catch (...) {}
}
