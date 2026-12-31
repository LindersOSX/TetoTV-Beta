cmake_minimum_required(VERSION 3.22)
project(tetotv_windows_quickjs LANGUAGES C CXX)
if(NOT WIN32 OR NOT CMAKE_C_COMPILER_ID MATCHES "Clang")
  message(FATAL_ERROR "Use the pinned LLVM-MinGW Windows cross-toolchain.")
endif()
get_filename_component(REPO_ROOT "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)
set(QUICKJS_DIR "${REPO_ROOT}/third_party/flutter_js/android/src/main/c")
add_library(quickjs_c_bridge SHARED
  "${QUICKJS_DIR}/quickjs_runtime.cpp"
  "${QUICKJS_DIR}/quickjs/quickjs.c"
  "${QUICKJS_DIR}/quickjs/cutils.c"
  "${QUICKJS_DIR}/quickjs/dtoa.c"
  "${QUICKJS_DIR}/quickjs/libregexp.c"
  "${QUICKJS_DIR}/quickjs/libunicode.c")
target_include_directories(quickjs_c_bridge PRIVATE "${QUICKJS_DIR}/quickjs")
target_compile_features(quickjs_c_bridge PRIVATE c_std_11 cxx_std_17)
target_compile_definitions(quickjs_c_bridge PRIVATE _GNU_SOURCE CONFIG_VERSION="2026-06-04")
target_compile_options(quickjs_c_bridge PRIVATE -O2 -pthread)
target_link_options(quickjs_c_bridge PRIVATE -static -Wl,--export-all-symbols)
target_link_libraries(quickjs_c_bridge PRIVATE pthread)
set_target_properties(quickjs_c_bridge PROPERTIES PREFIX "" OUTPUT_NAME "quickjs_c_bridge")

# Bind the generated DLL to all reviewed engine/bridge inputs. The desktop
# plugin refuses stale output instead of falling back to its old bundled DLL.
include("${REPO_ROOT}/third_party/flutter_js/windows/source_fingerprint.cmake")
file(WRITE "${CMAKE_BINARY_DIR}/quickjs-inputs.sha256" "${TETOTV_QUICKJS_INPUT_HASH}\n")
