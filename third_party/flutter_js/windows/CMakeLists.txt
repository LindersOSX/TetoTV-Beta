cmake_minimum_required(VERSION 3.15)

set(PROJECT_NAME "flutter_js")
project(${PROJECT_NAME} LANGUAGES CXX)
add_compile_options("$<$<CXX_COMPILER_ID:MSVC>:/utf-8>")

# This value is used when generating builds using this plugin, so it must
# not be changed
set(PLUGIN_NAME "flutter_js_plugin")

add_library(${PLUGIN_NAME} SHARED
  "flutter_js_plugin.cpp"
)
apply_standard_settings(${PLUGIN_NAME})
set_target_properties(${PLUGIN_NAME} PROPERTIES
  CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)
target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(${PLUGIN_NAME} PRIVATE flutter flutter_wrapper_plugin)

# List of absolute paths to libraries that should be bundled with the plugin
set(flutter_js_bundled_libraries
  ""
  PARENT_SCOPE
)


set(BUILD_BUNDLE_DIR "$<TARGET_FILE_DIR:${BINARY_NAME}>")
# Make the "install" step default, as it's required to run.
set(CMAKE_VS_INCLUDE_INSTALL_TO_DEFAULT_BUILD 1)
if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
  set(CMAKE_INSTALL_PREFIX "${BUILD_BUNDLE_DIR}" CACHE PATH "..." FORCE)
endif()

set(INSTALL_BUNDLE_LIB_DIR "${CMAKE_INSTALL_PREFIX}")
set(QUICKJSC_BRIDGE "quickjs_c_bridge.dll")
get_filename_component(TETOTV_REPO "${CMAKE_SOURCE_DIR}/.." ABSOLUTE)
set(QUICKJSC_BRIDGE_PATH "${TETOTV_REPO}/build/windows-quickjs/x64/${QUICKJSC_BRIDGE}")
set(TETOTV_QUICKJS_MANIFEST "${TETOTV_REPO}/build/windows-quickjs/x64/quickjs-inputs.sha256")
include("${CMAKE_CURRENT_SOURCE_DIR}/source_fingerprint.cmake")
if(NOT EXISTS "${QUICKJSC_BRIDGE_PATH}" OR NOT EXISTS "${TETOTV_QUICKJS_MANIFEST}")
  message(FATAL_ERROR "Build the pinned Windows QuickJS runtime with tool/native/build_windows_quickjs.sh first.")
endif()
file(READ "${TETOTV_QUICKJS_MANIFEST}" TETOTV_BUILT_INPUT_HASH)
string(STRIP "${TETOTV_BUILT_INPUT_HASH}" TETOTV_BUILT_INPUT_HASH)
if(NOT TETOTV_BUILT_INPUT_HASH STREQUAL TETOTV_QUICKJS_INPUT_HASH)
  message(FATAL_ERROR "Windows QuickJS source changed. Rebuild its DLL before building TetoTV.")
endif()
install(CODE "file(REMOVE_RECURSE \"${INSTALL_BUNDLE_LIB_DIR}/${QUICKJSC_BRIDGE}\")" COMPONENT Runtime)
install(FILES "${QUICKJSC_BRIDGE_PATH}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime)
