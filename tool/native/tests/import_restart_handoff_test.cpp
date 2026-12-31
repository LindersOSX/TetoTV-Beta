// Standalone test executable, never launches the installed TetoTV app. The same
// native handoff relaunches this test helper and proves the child cannot touch
// its marker until the original process has completely exited.
#include "../../../windows/runner/teto_restart.h"
#include <windows.h>
#include <string>
#include <vector>

int main(int argc, char** argv) {
  std::vector<std::string> arguments;
  for (int i = 1; i < argc; ++i) arguments.emplace_back(argv[i]);
  wchar_t marker[32768]{};
  const DWORD size = GetEnvironmentVariableW(L"TETOTV_RESTART_TEST_MARKER", marker, 32768);
  if (size == 0 || size >= 32768) return 1;
  if (!arguments.empty()) {
    if (!teto_restart::WaitForPreviousProcess(arguments) || !arguments.empty()) return 2;
    HANDLE output = CreateFileW(marker, GENERIC_WRITE, 0, nullptr, CREATE_NEW,
                                FILE_ATTRIBUTE_NORMAL, nullptr);
    if (output == INVALID_HANDLE_VALUE) return 3;
    constexpr char message[] = "replacement_started_after_parent_exit";
    DWORD written = 0;
    const bool saved = WriteFile(output, message, sizeof(message) - 1, &written,
                                 nullptr) && written == sizeof(message) - 1;
    CloseHandle(output);
    return saved ? 0 : 4;
  }
  for (const auto* invalid : {"", "0", "-1", "12junk", "184467440737095516160"}) {
    std::vector<std::string> bad{std::string("--tetotv-restart-handle=") + invalid};
    if (teto_restart::WaitForPreviousProcess(bad)) return 5;
  }
  if (!teto_restart::LaunchReplacement()) return 6;
  Sleep(1500);
  if (GetFileAttributesW(marker) != INVALID_FILE_ATTRIBUTES) return 7;
  return 0;
}
