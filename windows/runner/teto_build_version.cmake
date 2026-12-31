# Flutter requires three numeric components internally. Public's visible 1.x
# (or pre-launch 0.x) name is a validated presentation of the same x.y.0 build, never a
# different product, package, data directory or installation identity.
function(teto_configure_public_version)
  set(TETO_SHORT_PUBLIC_VERSION 0 PARENT_SCOPE)
  set(public "$ENV{TETOTV_PUBLIC_VERSION}")
  if(public STREQUAL "")
    return()
  endif()
  if(NOT public MATCHES "^[01]\\.(0|[1-9][0-9]*)$" OR public STREQUAL "0.0")
    message(FATAL_ERROR "TETOTV_PUBLIC_VERSION must use Public 1.x or pre-launch 0.x numbering (starting at 0.1).")
  endif()
  string(REGEX REPLACE "^[01]\\." "" minor "${public}")
  if(minor GREATER 65535 OR
      NOT FLUTTER_VERSION STREQUAL "${public}.0+${FLUTTER_VERSION_BUILD}")
    message(FATAL_ERROR "Public display version does not match the compiled Flutter version/build.")
  endif()
  set(FLUTTER_VERSION "${public}+${FLUTTER_VERSION_BUILD}" PARENT_SCOPE)
  set(TETO_SHORT_PUBLIC_VERSION 1 PARENT_SCOPE)
endfunction()
