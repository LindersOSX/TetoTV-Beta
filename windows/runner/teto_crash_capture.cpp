#include "teto_crash_capture.h"
#include "teto_captured_version.h"
#include <windows.h>
#include <shlobj.h>
#include <winternl.h>
#include <atomic>
#include <string>

namespace teto_crash {
namespace {
struct Record {
  DWORD magic = 0x54435432;
  DWORD format = 1;
  DWORD app_major = FLUTTER_VERSION_MAJOR, app_minor = FLUTTER_VERSION_MINOR;
  DWORD app_patch = TETO_SHORT_PUBLIC_VERSION ? kTetoShortPublicPatch : FLUTTER_VERSION_PATCH;
  DWORD app_build = FLUTTER_VERSION_BUILD;
  DWORD os_major = 0, os_minor = 0, os_build = 0, exception_code = 0;
  ULONGLONG occurred_at = 0;
};
static_assert(sizeof(Record) <= 64);
std::wstring root;
std::atomic<HANDLE> output{INVALID_HANDLE_VALUE};
Record captured;

bool SafeDirectory(const std::wstring& path) {
  const auto flags = GetFileAttributesW(path.c_str());
  return flags != INVALID_FILE_ATTRIBUTES && (flags & FILE_ATTRIBUTE_DIRECTORY) &&
      !(flags & FILE_ATTRIBUTE_REPARSE_POINT);
}
bool SafeFile(const std::wstring& path) {
  const auto flags = GetFileAttributesW(path.c_str());
  return flags == INVALID_FILE_ATTRIBUTES ||
      !(flags & (FILE_ATTRIBUTE_REPARSE_POINT | FILE_ATTRIBUTE_DIRECTORY));
}
std::wstring Data() { return root + L"\\native-crash.bin"; }
std::wstring Consent() { return root + L"\\capture-enabled"; }
bool Read(Record& record) {
  if (root.empty() || !SafeFile(Data())) return false;
  const auto file = CreateFileW(Data().c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE,
      nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL | FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
  if (file == INVALID_HANDLE_VALUE) return false;
  LARGE_INTEGER size{};
  DWORD read = 0;
  const bool ok = GetFileSizeEx(file, &size) && size.QuadPart == sizeof(Record) &&
      ReadFile(file, &record, sizeof(Record), &read, nullptr) && read == sizeof(Record) &&
      record.magic == 0x54435432 && record.format == 1 && record.occurred_at > 0;
  CloseHandle(file);
  return ok;
}
LONG WINAPI Capture(EXCEPTION_POINTERS* exception) {
  const auto file = output.exchange(INVALID_HANDLE_VALUE);
  if (file != INVALID_HANDLE_VALUE && exception && exception->ExceptionRecord) {
    captured.exception_code = exception->ExceptionRecord->ExceptionCode;
    FILETIME time{};
    GetSystemTimeAsFileTime(&time);
    captured.occurred_at = (static_cast<ULONGLONG>(time.dwHighDateTime) << 32) | time.dwLowDateTime;
    DWORD written = 0;
    WriteFile(file, &captured, sizeof(captured), &written, nullptr);
    FlushFileBuffers(file);
    CloseHandle(file);
  }
  // Leave Windows' normal crash behavior intact. Do not try to resume corrupt
  // native state or suppress Windows Error Reporting.
  return EXCEPTION_CONTINUE_SEARCH;
}
bool Arm() {
  if (output.load() != INVALID_HANDLE_VALUE) return true;
  Record pending;
  if (Read(pending)) return true; // Never overwrite an undelivered crash.
  if (!SafeFile(Data())) return false;
  const auto file = CreateFileW(Data().c_str(), GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_DELETE,
      nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL | FILE_FLAG_WRITE_THROUGH | FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
  if (file == INVALID_HANDLE_VALUE) return false;
  output.store(file);
  return true;
}
}

void Initialize() {
  PWSTR app_data = nullptr;
  if (FAILED(SHGetKnownFolderPath(FOLDERID_RoamingAppData, KF_FLAG_DEFAULT, nullptr, &app_data))) return;
  std::wstring base(app_data);
  CoTaskMemFree(app_data);
  for (const auto* name : {L"TetoTV", L"TetoTV", L"crash-data"}) {
    base += L"\\"; base += name;
    CreateDirectoryW(base.c_str(), nullptr);
    if (!SafeDirectory(base)) return;
  }
  root = base;
  const auto ntdll = GetModuleHandleW(L"ntdll.dll");
  using Version = LONG (WINAPI*)(PRTL_OSVERSIONINFOW);
  const auto version = reinterpret_cast<Version>(GetProcAddress(ntdll, "RtlGetVersion"));
  RTL_OSVERSIONINFOW info{sizeof(info)};
  if (version && version(&info) == 0) {
    captured.os_major = info.dwMajorVersion;
    captured.os_minor = info.dwMinorVersion;
    captured.os_build = info.dwBuildNumber;
  }
  SetUnhandledExceptionFilter(Capture);
  // Native failures before Dart starts can be captured only after opt-in on a
  // previous run. One fixed flag carries that consent, not an installation ID.
  if (SafeFile(Consent()) && GetFileAttributesW(Consent().c_str()) != INVALID_FILE_ATTRIBUTES) Arm();
}

bool SetEnabled(bool enabled) {
  if (root.empty()) return false;
  if (!enabled) {
    const auto file = output.exchange(INVALID_HANDLE_VALUE);
    if (file != INVALID_HANDLE_VALUE) CloseHandle(file);
    if (SafeFile(Consent())) DeleteFileW(Consent().c_str());
    if (SafeFile(Data())) DeleteFileW(Data().c_str());
    return true;
  }
  if (!SafeFile(Consent())) return false;
  const auto consent = CreateFileW(Consent().c_str(), GENERIC_WRITE, FILE_SHARE_READ,
      nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL | FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
  if (consent == INVALID_HANDLE_VALUE) return false;
  CloseHandle(consent);
  return Arm();
}

flutter::EncodableValue Pending() {
  using Value = flutter::EncodableValue;
  Record record;
  if (!Read(record)) return Value();
  constexpr ULONGLONG epoch = 116444736000000000ULL;
  if (record.occurred_at < epoch) return Value();
  return Value(flutter::EncodableMap{
    {Value("exceptionCode"), Value(static_cast<int64_t>(record.exception_code))},
    {Value("occurredAtMs"), Value(static_cast<int64_t>((record.occurred_at - epoch) / 10000))},
    {Value("appVersion"), Value(TetoCapturedVersion(record.app_major, record.app_minor, record.app_patch))},
    {Value("buildNumber"), Value(static_cast<int64_t>(record.app_build))},
    {Value("osVersion"), Value(std::to_string(record.os_major) + "." + std::to_string(record.os_minor))},
    {Value("osBuild"), Value(std::to_string(record.os_build))}});
}
void Acknowledge() {
  if (root.empty()) return;
  const auto file = output.exchange(INVALID_HANDLE_VALUE);
  if (file != INVALID_HANDLE_VALUE) CloseHandle(file);
  if (SafeFile(Data())) DeleteFileW(Data().c_str());
  if (GetFileAttributesW(Consent().c_str()) != INVALID_FILE_ATTRIBUTES) Arm();
}
}
