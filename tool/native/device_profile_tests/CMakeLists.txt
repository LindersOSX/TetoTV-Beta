cmake_minimum_required(VERSION 3.20)
project(tetotv_device_profile_tests LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
add_executable(device_profile_test
  device_profile_test.cpp
  ../../../windows/runner/teto_device_profile.cpp)
target_include_directories(device_profile_test PRIVATE
  ../../../windows/flutter/ephemeral/cpp_client_wrapper/include)
target_compile_definitions(device_profile_test PRIVATE UNICODE _UNICODE NOMINMAX)
target_compile_options(device_profile_test PRIVATE /W4 /WX /EHsc)
target_link_libraries(device_profile_test PRIVATE d3d11 dxgi dxguid ole32)
enable_testing()
add_test(NAME device_profile_readonly_smoke COMMAND device_profile_test)
set_tests_properties(device_profile_readonly_smoke PROPERTIES TIMEOUT 20)
