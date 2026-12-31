#include "windows/runner/teto_captured_version.h"
int main() {
  if (TetoCapturedVersion(1, 89, kTetoShortPublicPatch) != "1.89") return 1;
  if (TetoCapturedVersion(1, 0, 88) != "1.0.88") return 2;
  // An old record keeps its original family after the app changes channels.
  if (TetoCapturedVersion(2, 0, 80) != "2.0.80") return 3;
  if (TetoCapturedVersion(1, 0, kTetoShortPublicPatch) != "1.0") return 4;
  if (TetoCapturedVersion(0, 1, kTetoShortPublicPatch) != "0.1") return 5;
  return 0;
}
