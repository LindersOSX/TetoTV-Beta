#ifndef RUNNER_TETO_RESTART_H_
#define RUNNER_TETO_RESTART_H_

#include <string>
#include <vector>

namespace teto_restart {
// Relaunch the exact running executable, not a PATH lookup or shell command.
// The replacement waits for this process to exit before accessing app storage.
bool LaunchReplacement();
bool WaitForPreviousProcess(std::vector<std::string>& arguments);
}  // namespace teto_restart

#endif  // RUNNER_TETO_RESTART_H_
