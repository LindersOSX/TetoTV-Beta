// Trusted one-shot launcher. Provider bytecode runs only in the capability-free
// AppContainer child, never in this launcher or TetoTV's account-owning process.
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <userenv.h>
#include <aclapi.h>
#include <sddl.h>
#include <bcrypt.h>
#include <filesystem>
#include <string>
#include <thread>
#include <vector>
#include <atomic>
#pragma comment(lib, "userenv.lib")
#pragma comment(lib, "advapi32.lib")
#pragma comment(lib, "bcrypt.lib")

namespace fs = std::filesystem;
struct Handle {
  HANDLE value = nullptr;
  ~Handle() { if (value && value != INVALID_HANDLE_VALUE) CloseHandle(value); }
  void close() { if (value && value != INVALID_HANDLE_VALUE) CloseHandle(value); value = nullptr; }
};
static bool WriteAll(HANDLE handle, const char* data, DWORD length) {
  while (length) {
    DWORD count = 0;
    if (!WriteFile(handle, data, length, &count, nullptr) || !count) return false;
    data += count; length -= count;
  }
  return true;
}
static bool ReadAll(HANDLE handle, char* data, DWORD length) {
  while (length) {
    DWORD count = 0;
    if (!ReadFile(handle, data, length, &count, nullptr) || !count) return false;
    data += count; length -= count;
  }
  return true;
}
static bool OrdinaryPath(const fs::path& path) {
  // No junction/symlink traversal in the executable, input or runtime tree.
  for (fs::path part = path; !part.empty(); part = part.parent_path()) {
    DWORD flags = GetFileAttributesW(part.c_str());
    if (flags == INVALID_FILE_ATTRIBUTES || (flags & FILE_ATTRIBUTE_REPARSE_POINT)) return false;
    if (part == part.parent_path()) break;
  }
  return true;
}
static bool AllowRuntimeRead(const fs::path& runtime) {
  // Only public bundled code receives package RX access, never TetoTV's data,
  // credentials, executable directory, Downloads or a user-profile ancestor.
  if (!OrdinaryPath(runtime)) return false;
  PSID packages = nullptr;
  if (!ConvertStringSidToSidW(L"S-1-15-2-1", &packages)) return false;
  PACL previous = nullptr, updated = nullptr;
  PSECURITY_DESCRIPTOR descriptor = nullptr;
  DWORD result = GetNamedSecurityInfoW(runtime.c_str(), SE_FILE_OBJECT,
      DACL_SECURITY_INFORMATION, nullptr, nullptr, &previous, nullptr, &descriptor);
  if (result == ERROR_SUCCESS) {
    EXPLICIT_ACCESSW access{};
    access.grfAccessPermissions = FILE_GENERIC_READ | FILE_GENERIC_EXECUTE;
    access.grfAccessMode = GRANT_ACCESS;
    access.grfInheritance = SUB_CONTAINERS_AND_OBJECTS_INHERIT;
    access.Trustee.TrusteeForm = TRUSTEE_IS_SID;
    access.Trustee.TrusteeType = TRUSTEE_IS_WELL_KNOWN_GROUP;
    access.Trustee.ptstrName = reinterpret_cast<LPWSTR>(packages);
    result = SetEntriesInAclW(1, &access, previous, &updated);
    if (result == ERROR_SUCCESS) result = SetNamedSecurityInfoW(
        const_cast<LPWSTR>(runtime.c_str()), SE_FILE_OBJECT, DACL_SECURITY_INFORMATION,
        nullptr, nullptr, updated, nullptr);
  }
  if (updated) LocalFree(updated);
  if (descriptor) LocalFree(descriptor);
  LocalFree(packages);
  // Installed read-only bundles can have this ACL provisioned by the installer.
  return result == ERROR_SUCCESS || result == ERROR_ACCESS_DENIED;
}
static bool IsExpectedContainer(HANDLE process, PSID expected) {
  Handle token;
  if (!OpenProcessToken(process, TOKEN_QUERY, &token.value)) return false;
  DWORD container = 0, size = 0;
  if (!GetTokenInformation(token.value, TokenIsAppContainer, &container, sizeof(container), &size) || !container) return false;
  std::vector<char> bytes(4096);
  if (!GetTokenInformation(token.value, TokenAppContainerSid, bytes.data(), static_cast<DWORD>(bytes.size()), &size)) return false;
  auto actual = reinterpret_cast<TOKEN_APPCONTAINER_INFORMATION*>(bytes.data());
  if (!EqualSid(expected, actual->TokenAppContainer)) return false;
  if (!GetTokenInformation(token.value, TokenCapabilities, bytes.data(), static_cast<DWORD>(bytes.size()), &size)) return false;
  return reinterpret_cast<TOKEN_GROUPS*>(bytes.data())->GroupCount == 0;
}
static bool AllowPrivateProfile(const fs::path& folder, PSID sid) {
  PACL current = nullptr, updated = nullptr;
  PSECURITY_DESCRIPTOR descriptor = nullptr, label = nullptr;
  DWORD result = GetNamedSecurityInfoW(folder.c_str(), SE_FILE_OBJECT,
      DACL_SECURITY_INFORMATION, nullptr, nullptr, &current, nullptr, &descriptor);
  if (result == ERROR_SUCCESS) {
    EXPLICIT_ACCESSW access{};
    access.grfAccessPermissions = FILE_ALL_ACCESS;
    access.grfAccessMode = GRANT_ACCESS;
    access.grfInheritance = SUB_CONTAINERS_AND_OBJECTS_INHERIT;
    access.Trustee.TrusteeForm = TRUSTEE_IS_SID;
    access.Trustee.ptstrName = static_cast<LPWSTR>(sid);
    result = SetEntriesInAclW(1, &access, current, &updated);
    if (result == ERROR_SUCCESS) result = SetNamedSecurityInfoW(const_cast<LPWSTR>(folder.c_str()),
        SE_FILE_OBJECT, DACL_SECURITY_INFORMATION, nullptr, nullptr, updated, nullptr);
  }
  // A low-integrity process needs a low mandatory label as well as its own
  // package SID ACL. Limit both changes to its new, disposable profile.
  if (result == ERROR_SUCCESS && ConvertStringSecurityDescriptorToSecurityDescriptorW(
      L"S:(ML;OICI;NW;;;LW)", SDDL_REVISION_1, &label, nullptr)) {
    BOOL present = FALSE, defaulted = FALSE; PACL sacl = nullptr;
    if (!GetSecurityDescriptorSacl(label, &present, &sacl, &defaulted) || !present) result = ERROR_INVALID_ACL;
    else result = SetNamedSecurityInfoW(const_cast<LPWSTR>(folder.c_str()), SE_FILE_OBJECT,
        LABEL_SECURITY_INFORMATION, nullptr, nullptr, nullptr, sacl);
  } else if (result == ERROR_SUCCESS) result = ERROR_INVALID_ACL;
  if (updated) LocalFree(updated);
  if (descriptor) LocalFree(descriptor);
  if (label) LocalFree(label);
  return result == ERROR_SUCCESS;
}
int wmain(int argc, wchar_t** argv) {
  SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX | SEM_NOOPENFILEERRORBOX);
  if (argc != 3) return 20;
  wchar_t* end = nullptr;
  auto budget = wcstoul(argv[2], &end, 10);
  if (!end || *end || budget < 1 || budget > 30000) return 20;
  wchar_t module[32768]{};
  if (!GetModuleFileNameW(nullptr, module, 32768)) return 21;
  const fs::path runtime = fs::path(module).parent_path();
  const fs::path executable = runtime / L"java/bin/java.exe";
  const fs::path apk = fs::absolute(argv[1]);
  if (!OrdinaryPath(apk) || !OrdinaryPath(executable) || !AllowRuntimeRead(runtime)) return 21;
  Handle source;
  source.value = CreateFileW(apk.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr,
      OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT | FILE_FLAG_SEQUENTIAL_SCAN, nullptr);
  LARGE_INTEGER length{};
  if (source.value == INVALID_HANDLE_VALUE || !GetFileSizeEx(source.value, &length) || length.QuadPart < 1 || length.QuadPart > 32LL*1024*1024) return 22;
  unsigned char random[16]{};
  if (BCryptGenRandom(nullptr, random, sizeof(random), BCRYPT_USE_SYSTEM_PREFERRED_RNG)) return 21;
  std::wstring name = L"TetoTV.Extension.";
  constexpr wchar_t hex[] = L"0123456789abcdef";
  for (auto byte : random) { name += hex[byte >> 4]; name += hex[byte & 15]; }
  PSID sid = nullptr;
  if (FAILED(CreateAppContainerProfile(name.c_str(), L"TetoTV isolated extension",
      L"Disposable, no network capabilities", nullptr, 0, &sid))) return 23;
  int outcome = 24;
  LPWSTR sidText = nullptr, folderText = nullptr;
  Handle job, process, mainThread, childIn, childOut, inputWrite, outputRead, nullError;
  LPPROC_THREAD_ATTRIBUTE_LIST attributes = nullptr;
  do {
    outcome = 30;
    if (!ConvertSidToStringSidW(sid, &sidText) || FAILED(GetAppContainerFolderPath(sidText, &folderText))) break;
    fs::path folder(folderText);
    // The path is supplied by Windows for this newly created random identity.
    // Some Windows releases name its directory after the profile, not the SID.
    if (!folder.is_absolute() || !OrdinaryPath(folder)) break;
    if (!AllowPrivateProfile(folder, sid)) break;
    outcome = 31;
    std::error_code error;
    fs::create_directory(folder / L"input", error); if (error) break;
    fs::create_directory(folder / L"temp", error); if (error) break;
    outcome = 32;
    Handle target;
    target.value = CreateFileW((folder / L"input/extension.apk").c_str(), GENERIC_WRITE,
        0, nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (target.value == INVALID_HANDLE_VALUE) break;
    std::vector<char> buffer(32768);
    LONGLONG total = 0;
    bool copied = true;
    while (true) {
      DWORD count = 0;
      if (!ReadFile(source.value, buffer.data(), static_cast<DWORD>(buffer.size()), &count, nullptr)) { copied = false; break; }
      if (!count) break;
      total += count;
      if (total > length.QuadPart || !WriteAll(target.value, buffer.data(), count)) { copied = false; break; }
    }
    target.close(); source.close();
    if (!copied || total != length.QuadPart) break;
    outcome = 33;
    SECURITY_ATTRIBUTES security{sizeof(SECURITY_ATTRIBUTES), nullptr, TRUE};
    if (!CreatePipe(&childIn.value, &inputWrite.value, &security, 0) ||
        !CreatePipe(&outputRead.value, &childOut.value, &security, 0)) break;
    SetHandleInformation(inputWrite.value, HANDLE_FLAG_INHERIT, 0);
    SetHandleInformation(outputRead.value, HANDLE_FLAG_INHERIT, 0);
    nullError.value = CreateFileW(L"NUL", GENERIC_WRITE, FILE_SHARE_WRITE | FILE_SHARE_READ,
        &security, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (nullError.value == INVALID_HANDLE_VALUE) break;
    outcome = 34;
    job.value = CreateJobObjectW(nullptr, nullptr);
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits{};
    limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE |
        JOB_OBJECT_LIMIT_ACTIVE_PROCESS | JOB_OBJECT_LIMIT_PROCESS_MEMORY | JOB_OBJECT_LIMIT_DIE_ON_UNHANDLED_EXCEPTION;
    limits.BasicLimitInformation.ActiveProcessLimit = 1;
    limits.ProcessMemoryLimit = 512ULL * 1024 * 1024;
    if (!job.value || !SetInformationJobObject(job.value, JobObjectExtendedLimitInformation, &limits, sizeof(limits))) break;
    outcome = 35;
    SIZE_T attributeBytes = 0;
    InitializeProcThreadAttributeList(nullptr, 2, 0, &attributeBytes);
    std::vector<char> attributeStorage(attributeBytes);
    attributes = reinterpret_cast<LPPROC_THREAD_ATTRIBUTE_LIST>(attributeStorage.data());
    if (!InitializeProcThreadAttributeList(attributes, 2, 0, &attributeBytes)) { attributes = nullptr; break; }
    SECURITY_CAPABILITIES capabilities{};
    capabilities.AppContainerSid = sid; // CapabilityCount == 0, including no network.
    HANDLE inherited[] = {childIn.value, childOut.value, nullError.value};
    if (!UpdateProcThreadAttribute(attributes, 0, PROC_THREAD_ATTRIBUTE_SECURITY_CAPABILITIES,
        &capabilities, sizeof(capabilities), nullptr, nullptr) ||
        !UpdateProcThreadAttribute(attributes, 0, PROC_THREAD_ATTRIBUTE_HANDLE_LIST,
        inherited, sizeof(inherited), nullptr, nullptr)) {
      DeleteProcThreadAttributeList(attributes); attributes = nullptr; break;
    }
    STARTUPINFOEXW startup{}; startup.StartupInfo.cb = sizeof(startup);
    startup.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
    startup.StartupInfo.hStdInput = childIn.value; startup.StartupInfo.hStdOutput = childOut.value;
    startup.StartupInfo.hStdError = nullError.value; startup.lpAttributeList = attributes;
    wchar_t systemRoot[32768]{}; GetWindowsDirectoryW(systemRoot, 32768);
    std::vector<std::wstring> variables = {
      L"SystemRoot=" + std::wstring(systemRoot), L"TEMP=" + (folder/L"temp").wstring(),
      L"TMP=" + (folder/L"temp").wstring(), L"USERPROFILE=" + folder.wstring(),
      L"APPDATA=" + folder.wstring(), L"LOCALAPPDATA=" + folder.wstring(),
      L"TETO_EXTENSION_SANDBOX=1"};
    std::wstring environment;
    for (const auto& variable : variables) { environment += variable; environment += L'\0'; }
    environment += L'\0';
    std::wstring command = L"\"" + executable.wstring() + L"\" -Xms16m -Xmx192m -XX:MaxMetaspaceSize=128m -XX:+DisableAttachMechanism -XX:-UsePerfData -Djava.awt.headless=true -Djava.io.tmpdir=temp -Djava.library.path=\"" +
        (runtime/L"native").wstring() + L"\" -cp \"" + (runtime/L"tetotv-extension-host.jar").wstring() +
        L";" + (runtime/L"lib/*").wstring() + L"\" dev.animetv.anime_tv.aniyomi.WindowsExtensionHost";
    PROCESS_INFORMATION info{};
    outcome = 36;
    const bool started = CreateProcessW(executable.c_str(), command.data(), nullptr, nullptr, TRUE,
        EXTENDED_STARTUPINFO_PRESENT | CREATE_SUSPENDED | CREATE_NO_WINDOW | CREATE_UNICODE_ENVIRONMENT,
        environment.data(), folder.c_str(), &startup.StartupInfo, &info) != FALSE;
    DeleteProcThreadAttributeList(attributes); attributes = nullptr;
    if (!started) break;
    process.value = info.hProcess; mainThread.value = info.hThread;
    outcome = 37;
    if (!IsExpectedContainer(process.value, sid) || !AssignProcessToJobObject(job.value, process.value)) {
      TerminateProcess(process.value, 25); break;
    }
    childIn.close(); childOut.close(); nullError.close();
    std::atomic<bool> stopped{false};
    std::thread incoming([&] {
      auto parent = GetStdHandle(STD_INPUT_HANDLE);
      std::vector<char> frame;
      while (!stopped) {
        unsigned char header[4];
        if (!ReadAll(parent, reinterpret_cast<char*>(header), 4)) break;
        DWORD size = (static_cast<DWORD>(header[0])<<24) | (static_cast<DWORD>(header[1])<<16) |
            (static_cast<DWORD>(header[2])<<8) | header[3];
        if (size < 2 || size > 6*1024*1024) break;
        frame.resize(size);
        if (!ReadAll(parent, frame.data(), size) || !WriteAll(inputWrite.value, reinterpret_cast<char*>(header), 4) ||
            !WriteAll(inputWrite.value, frame.data(), size)) break;
      }
      if (!stopped) TerminateJobObject(job.value, 26);
    });
    std::thread outgoing([&] {
      char data[32768]; DWORD totalBytes = 0;
      while (!stopped) {
        DWORD count = 0;
        if (!ReadFile(outputRead.value, data, sizeof(data), &count, nullptr) || !count) break;
        totalBytes += count;
        if (totalBytes > 2*1024*1024 || !WriteAll(GetStdHandle(STD_OUTPUT_HANDLE), data, count)) {
          TerminateJobObject(job.value, 27); break;
        }
      }
    });
    if (ResumeThread(mainThread.value) == static_cast<DWORD>(-1)) TerminateJobObject(job.value, 25);
    // Bound disposable storage as well as memory/processes/time. Do not follow
    // provider-created reparse points while observing the scratch directory.
    const ULONGLONG expires = GetTickCount64() + budget;
    DWORD wait = WAIT_TIMEOUT;
    while (GetTickCount64() < expires) {
      wait = WaitForSingleObject(process.value, 100);
      if (wait != WAIT_TIMEOUT) break;
      uint64_t diskBytes = 0; size_t entries = 0;
      std::error_code scanError;
      fs::recursive_directory_iterator iterator(folder, fs::directory_options::none, scanError), finish;
      for (; !scanError && iterator != finish; iterator.increment(scanError)) {
        if (++entries > 12288) break;
        DWORD attributesValue = GetFileAttributesW(iterator->path().c_str());
        if (attributesValue == INVALID_FILE_ATTRIBUTES) {
          const auto missing = GetLastError();
          if (missing == ERROR_FILE_NOT_FOUND || missing == ERROR_PATH_NOT_FOUND) continue;
          scanError = std::make_error_code(std::errc::permission_denied); break;
        }
        if (attributesValue & FILE_ATTRIBUTE_REPARSE_POINT) { iterator.disable_recursion_pending(); continue; }
        if (iterator->is_regular_file(scanError)) diskBytes += iterator->file_size(scanError);
        if (scanError == std::errc::no_such_file_or_directory) scanError.clear();
        if (diskBytes > 160ULL*1024*1024) break;
      }
      if (scanError == std::errc::no_such_file_or_directory) scanError.clear();
      if (scanError || entries > 12288 || diskBytes > 160ULL*1024*1024) { TerminateJobObject(job.value, 28); break; }
    }
    if (wait != WAIT_OBJECT_0) TerminateJobObject(job.value, 28);
    WaitForSingleObject(process.value, 3000);
    DWORD exitCode = 29; GetExitCodeProcess(process.value, &exitCode);
    // Let the output drain after a successful exit before interrupting reads.
    if (wait == WAIT_OBJECT_0) {
      if (WaitForSingleObject(outgoing.native_handle(), 1000) != WAIT_OBJECT_0)
        CancelSynchronousIo(outgoing.native_handle());
    }
    stopped = true;
    CancelSynchronousIo(incoming.native_handle()); CancelSynchronousIo(outgoing.native_handle());
    incoming.join(); outgoing.join();
    outcome = wait == WAIT_OBJECT_0 && exitCode == 0 ? 0 : 28;
  } while (false);
  job.close(); process.close(); mainThread.close();
  childIn.close(); childOut.close(); inputWrite.close(); outputRead.close(); nullError.close();
  // The exact random OS-created profile is the only deletion target.
  if (folderText) CoTaskMemFree(folderText);
  if (sidText) LocalFree(sidText);
  FreeSid(sid);
  DeleteAppContainerProfile(name.c_str());
  return outcome;
}
