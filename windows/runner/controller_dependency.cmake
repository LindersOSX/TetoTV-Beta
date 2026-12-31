# Official, immutable SDL release. No system installation or unsigned driver.
set(TETO_SDL_VERSION "3.4.18")
set(TETO_SDL_DEPS "${CMAKE_SOURCE_DIR}/../build/windows-deps")
set(TETO_SDL_ROOT "${TETO_SDL_DEPS}/SDL3-${TETO_SDL_VERSION}")
set(TETO_SDL_ARCHIVE "${TETO_SDL_DEPS}/SDL3-devel-${TETO_SDL_VERSION}-VC.zip")
set(TETO_SDL_ARCHIVE_HASH "78d84602ae616cfe26b33a73b7d3b9b6b56e8a6650e53d92c9c6ca938f747acd")
file(MAKE_DIRECTORY "${TETO_SDL_DEPS}")
if(NOT EXISTS "${TETO_SDL_ARCHIVE}")
  file(DOWNLOAD
    "https://github.com/libsdl-org/SDL/releases/download/release-${TETO_SDL_VERSION}/SDL3-devel-${TETO_SDL_VERSION}-VC.zip"
    "${TETO_SDL_ARCHIVE}"
    EXPECTED_HASH "SHA256=${TETO_SDL_ARCHIVE_HASH}" TLS_VERIFY ON)
endif()
file(SHA256 "${TETO_SDL_ARCHIVE}" TETO_SDL_ACTUAL_HASH)
if(NOT TETO_SDL_ACTUAL_HASH STREQUAL TETO_SDL_ARCHIVE_HASH)
  message(FATAL_ERROR "SDL controller SDK archive checksum mismatch")
endif()
if(NOT EXISTS "${TETO_SDL_ROOT}/include/SDL3/SDL.h")
  file(ARCHIVE_EXTRACT INPUT "${TETO_SDL_ARCHIVE}" DESTINATION "${TETO_SDL_DEPS}")
endif()
file(SHA256 "${TETO_SDL_ROOT}/lib/x64/SDL3.dll" TETO_SDL_DLL_HASH)
if(NOT TETO_SDL_DLL_HASH STREQUAL "2b4b128d8d510cc2d442693cf848c050d700d43dc667afe9e5fd82b0570d667e")
  message(FATAL_ERROR "SDL Windows x64 controller runtime checksum mismatch")
endif()
add_library(teto_sdl3 SHARED IMPORTED)
set_target_properties(teto_sdl3 PROPERTIES
  IMPORTED_LOCATION "${TETO_SDL_ROOT}/lib/x64/SDL3.dll"
  IMPORTED_IMPLIB "${TETO_SDL_ROOT}/lib/x64/SDL3.lib"
  INTERFACE_INCLUDE_DIRECTORIES "${TETO_SDL_ROOT}/include")
target_link_libraries(${BINARY_NAME} PRIVATE teto_sdl3)
install(FILES "${TETO_SDL_ROOT}/lib/x64/SDL3.dll"
  DESTINATION "$<TARGET_FILE_DIR:${BINARY_NAME}>" COMPONENT Runtime)
install(FILES "${TETO_SDL_ROOT}/LICENSE.txt"
  DESTINATION "$<TARGET_FILE_DIR:${BINARY_NAME}>/licenses"
  RENAME "SDL3-LICENSE.txt" COMPONENT Runtime)
