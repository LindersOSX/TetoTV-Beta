#include "teto_child_job.h"
#include <tlhelp32.h>
#include <string>

namespace {
bool OurChild(DWORD pid) {
  HANDLE snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  if (snapshot == INVALID_HANDLE_VALUE) return false;
  PROCESSENTRY32W entry{sizeof(PROCESSENTRY32W)};
  bool found = false;
  if (Process32FirstW(snapshot, &entry)) {
    do {
      if (entry.th32ProcessID == pid) {
        found = entry.th32ParentProcessID == GetCurrentProcessId();
        break;
      }
    } while (Process32NextW(snapshot, &entry));
  }
  CloseHandle(snapshot);
  return found;
}
}
TetoChildJob::~TetoChildJob() { Close(); }
void TetoChildJob::Close() {
  if (job_) CloseHandle(job_); // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
  job_ = nullptr;
}
bool TetoChildJob::Attach(DWORD pid, TetoChildKind kind) {
  if (!pid || pid == GetCurrentProcessId() || !OurChild(pid)) return false;
  HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION |
      PROCESS_SET_QUOTA | PROCESS_TERMINATE | SYNCHRONIZE, FALSE, pid);
  if (!process) return false;
  wchar_t self[32768]{}, child[32768]{};
  DWORD count = 32768;
  const DWORD self_count = GetModuleFileNameW(nullptr, self, 32768);
  bool ok = self_count > 0 && self_count < 32768 &&
      QueryFullProcessImageNameW(process, 0, child, &count) &&
      WaitForSingleObject(process, 0) == WAIT_TIMEOUT;
  std::wstring expected(self);
  const auto separator = expected.find_last_of(L"\\/");
  ok = ok && separator != std::wstring::npos;
  if (ok) {
    expected.resize(separator);
    const auto base = expected;
    const std::wstring component = kind == TetoChildKind::Torrent ? L"torrent" : L"aniyomi";
    const std::wstring runtime = L"\\runtime\\" + component;
    expected += runtime + L"\\java\\bin\\java.exe";
    ok = _wcsicmp(expected.c_str(), child) == 0;
    for (const auto& suffix : {std::wstring(L"\\runtime"), runtime,
         runtime + L"\\java", runtime + L"\\java\\bin", runtime + L"\\java\\bin\\java.exe"}) {
      DWORD attrs = GetFileAttributesW((base + suffix).c_str());
      ok = ok && attrs != INVALID_FILE_ATTRIBUTES && !(attrs & FILE_ATTRIBUTE_REPARSE_POINT);
    }
  }
  HANDLE next = ok ? CreateJobObjectW(nullptr, nullptr) : nullptr;
  if (next) {
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits{};
    limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE |
        JOB_OBJECT_LIMIT_ACTIVE_PROCESS;
    // Controller + at most three disposable launchers/children. Each untrusted
    // child also has its own nested one-process AppContainer job.
    limits.BasicLimitInformation.ActiveProcessLimit = kind == TetoChildKind::Torrent ? 1 : 8;
    ok = SetInformationJobObject(next, JobObjectExtendedLimitInformation,
        &limits, sizeof(limits)) && AssignProcessToJobObject(next, process);
  } else { ok = false; }
  CloseHandle(process);
  if (!ok) { if (next) CloseHandle(next); return false; }
  Close();
  job_ = next;
  return true;
}
