#ifndef TETO_CHILD_JOB_H_
#define TETO_CHILD_JOB_H_
#include <windows.h>

enum class TetoChildKind { Torrent, ExtensionController };
// Only our fixed bundled JVMs, never an arbitrary PID/executable.
// Closing the application also terminates its peer worker after a crash.
class TetoChildJob {
 public:
  ~TetoChildJob();
  bool Attach(DWORD pid, TetoChildKind kind = TetoChildKind::Torrent);
  void Close();
 private:
  HANDLE job_ = nullptr;
};
#endif
