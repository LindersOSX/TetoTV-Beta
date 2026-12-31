#include "teto_device_profile.h"

#include <audioclient.h>
#include <d3d11.h>
#include <dxgi1_6.h>
#include <mmdeviceapi.h>
#include <wrl/client.h>
#include <algorithm>
#include <cstdio>

namespace teto_device {
namespace {
using Value = flutter::EncodableValue;
using Map = flutter::EncodableMap;
using List = flutter::EncodableList;
using Microsoft::WRL::ComPtr;

void Status(Map& result, const char* field, const char* status) {
  result[Value(field)] = Value(status);
}

bool HasConfiguration(ID3D11VideoDevice* video, const GUID& guid,
                      DXGI_FORMAT format, UINT width, UINT height) {
  D3D11_VIDEO_DECODER_DESC description{guid, width, height, format};
  UINT count = 0;
  return SUCCEEDED(video->GetVideoDecoderConfigCount(&description, &count)) && count > 0;
}

void ProbeVideo(IDXGIAdapter1* adapter, Map& result) {
  ComPtr<ID3D11Device> device;
  if (FAILED(D3D11CreateDevice(adapter, D3D_DRIVER_TYPE_UNKNOWN, nullptr,
      D3D11_CREATE_DEVICE_VIDEO_SUPPORT, nullptr, 0, D3D11_SDK_VERSION,
      &device, nullptr, nullptr))) return;
  ComPtr<ID3D11VideoDevice> video;
  if (FAILED(device.As(&video))) return;
  const UINT count = video->GetVideoDecoderProfileCount();
  if (count > 256) return;
  List codecs;
  bool complete = true;
  for (UINT index = 0; index < count; ++index) {
    GUID guid{};
    if (FAILED(video->GetVideoDecoderProfile(index, &guid))) {
      complete = false;
      continue;
    }
    const char* mime = nullptr;
    const char* name = nullptr;
    bool main10 = false;
    bool av1 = false;
    if (guid == D3D11_DECODER_PROFILE_H264_VLD_NOFGT ||
        guid == D3D11_DECODER_PROFILE_H264_VLD_FGT ||
        guid == D3D11_DECODER_PROFILE_H264_VLD_WITHFMOASO_NOFGT) {
      mime = "video/avc"; name = "d3d11.h264";
    } else if (guid == D3D11_DECODER_PROFILE_HEVC_VLD_MAIN) {
      mime = "video/hevc"; name = "d3d11.hevc.main";
    } else if (guid == D3D11_DECODER_PROFILE_HEVC_VLD_MAIN10) {
      mime = "video/hevc"; name = "d3d11.hevc.main10"; main10 = true;
    } else if (guid == D3D11_DECODER_PROFILE_AV1_VLD_PROFILE0) {
      mime = "video/av01"; name = "d3d11.av1.main"; av1 = true;
    }
    if (!mime) continue;
    for (const auto format : {DXGI_FORMAT_NV12, DXGI_FORMAT_P010}) {
      if (format == DXGI_FORMAT_P010 && !main10 && !av1) continue;
      BOOL supported = FALSE;
      if (FAILED(video->CheckVideoDecoderFormat(&guid, format, &supported))) {
        complete = false;
        continue;
      }
      if (!supported) continue;
      UINT width = 0, height = 0;
      // Only claim configurations the driver actually reports. This is not a
      // maximum-resolution benchmark, nor a guarantee that MPV uses this GPU.
      for (const auto size : {std::pair<UINT, UINT>{640, 480}, {1280, 720},
                              {1920, 1080}, {3840, 2160}}) {
        if (HasConfiguration(video.Get(), guid, format, size.first, size.second)) {
          width = size.first; height = size.second;
        }
      }
      if (width == 0) continue;
      codecs.emplace_back(Map{{Value("name"), Value(name)},
        {Value("mime"), Value(mime)}, {Value("hardware"), Value(true)},
        {Value("tenBit"), Value(format == DXGI_FORMAT_P010)},
        {Value("maxWidth"), Value(static_cast<int32_t>(width))},
        {Value("maxHeight"), Value(static_cast<int32_t>(height))}});
    }
  }
  result[Value("codecs")] = Value(codecs);
  Status(result, "videoProbeStatus", complete ? "available" : "partial");
}

void ProbeDisplay(IDXGIOutput* output, Map& result) {
  DXGI_OUTPUT_DESC description{};
  if (FAILED(output->GetDesc(&description))) return;
  DEVMODEW mode{};
  mode.dmSize = sizeof(mode);
  if (EnumDisplaySettingsExW(description.DeviceName, ENUM_CURRENT_SETTINGS, &mode, 0)) {
    result[Value("displayModes")] = Value(List{Value(Map{
      {Value("id"), Value(0)},
      {Value("width"), Value(static_cast<int32_t>(mode.dmPelsWidth))},
      {Value("height"), Value(static_cast<int32_t>(mode.dmPelsHeight))},
      {Value("refreshRate"), Value(static_cast<double>(mode.dmDisplayFrequency))}})});
  }
  ComPtr<IDXGIOutput6> extended;
  DXGI_OUTPUT_DESC1 color{};
  if (FAILED(output->QueryInterface(IID_PPV_ARGS(&extended))) ||
      FAILED(extended->GetDesc1(&color))) return;
  // The active output color space, not EDID marketing support. Never equate
  // a 10-bit SDR desktop or scRGB intermediate surface with active HDR10.
  if (color.ColorSpace == DXGI_COLOR_SPACE_RGB_FULL_G2084_NONE_P2020) {
    result[Value("hdrTypes")] = Value(List{Value(2)});
  }
  Status(result, "displayProbeStatus", "available");
}

void ProbeAudio(Map& result) {
  ComPtr<IMMDeviceEnumerator> enumerator;
  ComPtr<IMMDevice> endpoint;
  ComPtr<IAudioClient> audio;
  if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_INPROC_SERVER,
      IID_PPV_ARGS(&enumerator))) ||
      FAILED(enumerator->GetDefaultAudioEndpoint(eRender, eMultimedia, &endpoint)) ||
      FAILED(endpoint->Activate(__uuidof(IAudioClient), CLSCTX_INPROC_SERVER,
      nullptr, reinterpret_cast<void**>(audio.GetAddressOf())))) return;
  WAVEFORMATEX* format = nullptr;
  if (FAILED(audio->GetMixFormat(&format)) || !format) return;
  if (format->nChannels > 0 && format->nChannels <= 32 &&
      format->nSamplesPerSec >= 8000 && format->nSamplesPerSec <= 768000) {
    result[Value("audioOutputs")] = Value(List{Value(Map{
      {Value("type"), Value(0)}, {Value("hdmi"), Value(false)},
      {Value("channels"), Value(List{Value(static_cast<int32_t>(format->nChannels))})},
      {Value("sampleRates"), Value(List{Value(static_cast<int32_t>(format->nSamplesPerSec))})}})});
    Status(result, "audioProbeStatus", "available");
  }
  CoTaskMemFree(format);
}
}

Map Scan(HMONITOR monitor) {
  Map result{{Value("platform"), Value("windows")},
    {Value("manufacturer"), Value("Windows")}, {Value("model"), Value("PC")},
    {Value("sdk"), Value(0)}, {Value("abis"), Value(List{Value("x86_64")})},
    {Value("videoProbeStatus"), Value("unavailable")},
    {Value("displayProbeStatus"), Value("unavailable")},
    {Value("audioProbeStatus"), Value("unavailable")},
    {Value("codecs"), Value(List{})}, {Value("displayModes"), Value(List{})},
    {Value("hdrTypes"), Value(List{})}, {Value("audioOutputs"), Value(List{})}};
  const HRESULT initialized = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
  struct Cleanup {
    bool initialized;
    ~Cleanup() { if (initialized) CoUninitialize(); }
  } cleanup{SUCCEEDED(initialized)};
  ComPtr<IDXGIFactory1> factory;
  if (SUCCEEDED(CreateDXGIFactory1(IID_PPV_ARGS(&factory)))) {
    // Match the window's monitor instead of assuming GPU 0 on hybrid/multi-GPU
    // systems. No software/WARP fallback may masquerade as hardware support.
    for (UINT index = 0; index < 16; ++index) {
      ComPtr<IDXGIAdapter1> adapter;
      if (factory->EnumAdapters1(index, &adapter) == DXGI_ERROR_NOT_FOUND) break;
      if (!adapter) continue;
      DXGI_ADAPTER_DESC1 description{};
      if (FAILED(adapter->GetDesc1(&description)) ||
          (description.Flags & DXGI_ADAPTER_FLAG_SOFTWARE) != 0) continue;
      ComPtr<IDXGIOutput> selected;
      for (UINT outputIndex = 0; outputIndex < 32; ++outputIndex) {
        ComPtr<IDXGIOutput> output;
        if (adapter->EnumOutputs(outputIndex, &output) == DXGI_ERROR_NOT_FOUND) break;
        if (!output) continue;
        DXGI_OUTPUT_DESC display{};
        if (SUCCEEDED(output->GetDesc(&display)) && display.Monitor == monitor &&
            display.AttachedToDesktop) { selected = output; break; }
      }
      if (!selected) continue;
      char identity[80]{};
      std::snprintf(identity, sizeof(identity), "windows/x86_64/gpu-%04x-%04x",
                    description.VendorId, description.DeviceId);
      result[Value("platformKey")] = Value(identity);
      ProbeDisplay(selected.Get(), result);
      ProbeVideo(adapter.Get(), result);
      break;
    }
  }
  if (SUCCEEDED(initialized)) ProbeAudio(result);
  // Deliberately never collect device/endpoint names, IDs, EDID serials,
  // adapter LUIDs, host/user names, registry identifiers or filesystem paths.
  return result;
}
}
