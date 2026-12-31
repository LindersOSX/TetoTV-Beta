#include "teto_restart.h"

#include <windows.h>
#include <charconv>
#include <cstdint>

namespace teto_restart {
namespace {
constexpr char kRestartArgument[] = "--tetotv-restart-handle=";
}

bool LaunchReplacement() {
  std::wstring executable(32768, L'\0');
  const DWORD size = GetModuleFileNameW(nullptr, executable.data(),
                                      static_cast<DWORD>(executable.size()));
  if (size == 0 || size >= executable.size()) return false;
  executable.resize(size);
  const auto separator = executable.find_last_of(L"\\/");
  if (separator == std::wstring::npos) return false;
  const auto directory = executable.substr(0, separator);

  // Inherit only a SYNCHRONIZE handle to ourselves. No account/file handles,
  // shell, PID-reuse race, or duplicate database/secure-storage writers.
  HANDLE previous = OpenProcess(SYNCHRONIZE, TRUE, GetCurrentProcessId());
  if (!previous) return false;
  SIZE_T bytes = 0;
  InitializeProcThreadAttributeList(nullptr, 1, 0, &bytes);
  std::vector<uint8_t> attributes(bytes);
  auto* list = reinterpret_cast<LPPROC_THREAD_ATTRIBUTE_LIST>(attributes.data());
  if (!InitializeProcThreadAttributeList(list, 1, 0, &bytes)) {
    CloseHandle(previous);
    return false;
  }
  bool started = false;
  if (UpdateProcThreadAttribute(list, 0, PROC_THREAD_ATTRIBUTE_HANDLE_LIST,
                               &previous, sizeof(previous), nullptr, nullptr)) {
    auto command = L"\"" + executable + L"\" --tetotv-restart-handle=" +
                   std::to_wstring(reinterpret_cast<uintptr_t>(previous));
    STARTUPINFOEXW startup{};
    startup.StartupInfo.cb = sizeof(startup);
    startup.lpAttributeList = list;
    PROCESS_INFORMATION process{};
    started = CreateProcessW(executable.c_str(), command.data(), nullptr, nullptr,
                             TRUE, EXTENDED_STARTUPINFO_PRESENT, nullptr,
                             directory.c_str(), &startup.StartupInfo,
                             &process) != FALSE;
    if (started) {
      CloseHandle(process.hThread);
      CloseHandle(process.hProcess);
    }
  }
  DeleteProcThreadAttributeList(list);
  CloseHandle(previous);
  return started;
}

bool WaitForPreviousProcess(std::vector<std::string>& arguments) {
  for (const auto& argument : arguments) {
    if (argument.rfind(kRestartArgument, 0) != 0) continue;
    if (arguments.size() != 1) return false;
    const auto number = argument.substr(sizeof(kRestartArgument) - 1);
    uintptr_t value = 0;
    const auto parsed = std::from_chars(number.data(), number.data() + number.size(), value);
    if (number.empty() || parsed.ec != std::errc{} ||
        parsed.ptr != number.data() + number.size() || value == 0) return false;
    HANDLE previous = reinterpret_cast<HANDLE>(value);
    DWORD flags = 0;
    if (!GetHandleInformation(previous, &flags) || !(flags & HANDLE_FLAG_INHERIT)) return false;
    const auto wait = WaitForSingleObject(previous, 30000);
    CloseHandle(previous);
    if (wait != WAIT_OBJECT_0) return false;
    arguments.clear();
    return true;
  }
  return true;
}
}  // namespace teto_restart
