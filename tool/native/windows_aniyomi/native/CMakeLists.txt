cmake_minimum_required(VERSION 3.22)
project(tetotv_aniyomi_quickjs LANGUAGES C CXX)
if(NOT WIN32 OR NOT CMAKE_C_COMPILER_ID MATCHES "Clang")
  message(FATAL_ERROR "Use the pinned Windows LLVM-MinGW toolchain")
endif()
get_filename_component(REPO_ROOT "${CMAKE_CURRENT_LIST_DIR}/../../../.." ABSOLUTE)
set(SOURCE "${REPO_ROOT}/third_party/app_cash_quickjs/upstream/quickjs/common/native")
set(JAVA_INCLUDE "${TETO_JAVA_HOME}/include")
if(NOT EXISTS "${JAVA_INCLUDE}/win32/jni_md.h")
  message(FATAL_ERROR "Windows JDK JNI headers required")
endif()
add_library(quickjs SHARED
  "${SOURCE}/Context.cpp" "${SOURCE}/ExceptionThrowers.cpp"
  "${SOURCE}/JavaMethodProxy.cpp" "${SOURCE}/JavaObjectProxy.cpp"
  "${SOURCE}/JsMethodProxy.cpp" "${SOURCE}/JsObjectProxy.cpp"
  "${SOURCE}/quickjs-jni.cpp" "${SOURCE}/quickjs/cutils.c"
  "${SOURCE}/quickjs/libregexp.c" "${SOURCE}/quickjs/libunicode.c"
  "${SOURCE}/quickjs/quickjs.c")
target_include_directories(quickjs PRIVATE "${JAVA_INCLUDE}" "${JAVA_INCLUDE}/win32")
target_compile_features(quickjs PRIVATE c_std_99 cxx_std_17)
target_compile_definitions(quickjs PRIVATE CONFIG_VERSION="2021-03-27" _GNU_SOURCE)
target_compile_options(quickjs PRIVATE -O2 -pthread)
target_link_options(quickjs PRIVATE -static -Wl,--export-all-symbols)
target_link_libraries(quickjs PRIVATE pthread)
set_target_properties(quickjs PROPERTIES PREFIX "" OUTPUT_NAME "quickjs")
