#!/usr/bin/env bash
set -euo pipefail
task_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
task_toolchain="$task_root/build/toolchains/llvm-mingw-20261006-ucrt-ubuntu-22.04-x86_64"
task_output="$task_root/build/windows-aniyomi/native"
cmake -S "$task_root/tool/native/windows_aniyomi/native" -B "$task_output" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_SYSTEM_NAME=Windows \
  -DCMAKE_C_COMPILER="$task_toolchain/bin/x86_64-w64-mingw32-clang" \
  -DCMAKE_CXX_COMPILER="$task_toolchain/bin/x86_64-w64-mingw32-clang++" \
  -DCMAKE_RC_COMPILER="$task_toolchain/bin/x86_64-w64-mingw32-windres" \
  '-DTETO_JAVA_HOME=/mnt/c/Program Files/Microsoft/jdk-17.0.20.8-hotspot'
cmake --build "$task_output" --parallel 4
sha256sum "$task_output/quickjs.dll"
