#!/usr/bin/env bash
set -euo pipefail
# Run in WSL; the toolchain is portable and never installed system-wide.
task_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
task_toolchain="${1:-$task_root/build/toolchains/llvm-mingw-20261006-ucrt-ubuntu-22.04-x86_64}"
task_target="$task_root/build/windows-quickjs/x64"
test -x "$task_toolchain/bin/x86_64-w64-mingw32-clang"
cmake -S "$task_root/tool/native/windows_quickjs" -B "$task_target" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_SYSTEM_NAME=Windows \
  -DCMAKE_C_COMPILER="$task_toolchain/bin/x86_64-w64-mingw32-clang" \
  -DCMAKE_CXX_COMPILER="$task_toolchain/bin/x86_64-w64-mingw32-clang++" \
  -DCMAKE_RC_COMPILER="$task_toolchain/bin/x86_64-w64-mingw32-windres"
cmake --build "$task_target" --parallel 4
sha256sum "$task_target/quickjs_c_bridge.dll"
