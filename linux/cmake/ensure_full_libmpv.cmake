# Bundle the pinned full libmpv SDK and dependency closure into every Linux
# build. This script never uses the host's system mpv/libmpv packages.
cmake_minimum_required(VERSION 3.13)

if(NOT DEFINED FLY_NARWHAL_FETCH_FULL_LIBMPV)
  message(FATAL_ERROR "FLY_NARWHAL_FETCH_FULL_LIBMPV not defined")
endif()
if(NOT FLY_NARWHAL_FETCH_FULL_LIBMPV)
  message(STATUS "[full_libmpv] FLY_NARWHAL_FETCH_FULL_LIBMPV=OFF, skipping")
  return()
endif()

set(projectRoot "${CMAKE_SOURCE_DIR}/..")
if(CMAKE_SYSTEM_PROCESSOR MATCHES "(aarch64|arm64)")
  set(arch "arm64")
  set(archDir "aarch64")
else()
  set(arch "x64")
  set(archDir "x86_64")
endif()

set(runtimeDir "${CMAKE_BINARY_DIR}/intermediates_do_not_run")
set(bundleDir "${CMAKE_BINARY_DIR}/bundle")
set(sdkDir "${CMAKE_BINARY_DIR}/libmpv-sdk")
set(cacheDir "${projectRoot}/build/linux/libmpv_cache/${archDir}")
message(STATUS "[full_libmpv] Fetching the pinned libmpv SDK (${arch})")
if(NOT DEFINED ENV{FLY_NARWHAL_LIBMPV_CACHE})
  set(ENV{FLY_NARWHAL_LIBMPV_CACHE} "${cacheDir}")
endif()
execute_process(
  COMMAND dart run "${projectRoot}/scripts/libmpv/fetch_libmpv.dart" linux "${arch}"
  WORKING_DIRECTORY "${projectRoot}"
  RESULT_VARIABLE fetchResult
)
if(NOT fetchResult EQUAL 0)
  message(FATAL_ERROR "[full_libmpv] Pinned Linux SDK fetch failed (exit ${fetchResult})")
endif()

if(DEFINED ENV{FLY_NARWHAL_LIBMPV_CACHE})
  set(activeCacheDir "$ENV{FLY_NARWHAL_LIBMPV_CACHE}")
else()
  set(activeCacheDir "${cacheDir}")
endif()
set(sdkSource "")
set(currentSdk "${activeCacheDir}/current-linux-${arch}")
if(EXISTS "${currentSdk}")
  file(STRINGS "${currentSdk}" candidate LIMIT_COUNT 1)
  if(EXISTS "${candidate}/.verified")
    set(sdkSource "${candidate}")
  endif()
endif()
if(sdkSource STREQUAL "")
  message(FATAL_ERROR "[full_libmpv] No verified pinned Linux SDK under ${activeCacheDir}")
endif()
file(REMOVE_RECURSE "${sdkDir}")
file(COPY "${sdkSource}/" DESTINATION "${sdkDir}")
file(READ "${sdkDir}/manifest.json" sdkManifest)
string(JSON sdkPlatform GET "${sdkManifest}" platform)
string(JSON sdkArch GET "${sdkManifest}" arch)
if(NOT sdkPlatform STREQUAL "linux" OR NOT sdkArch STREQUAL "${arch}")
  message(FATAL_ERROR "[full_libmpv] SDK manifest mismatch: ${sdkPlatform}/${sdkArch}")
endif()

foreach(libDir IN LISTS runtimeDir bundleDir)
  if(NOT EXISTS "${libDir}")
    continue()
  endif()
  message(STATUS "[full_libmpv] Bundling pinned SDK closure into ${libDir}")
  execute_process(
    COMMAND dart run "${projectRoot}/scripts/linux/bundle_full_libmpv.dart" "${libDir}" "${sdkDir}/lib"
    WORKING_DIRECTORY "${projectRoot}"
    RESULT_VARIABLE bundleResult
  )
  if(NOT bundleResult EQUAL 0)
    message(FATAL_ERROR "[full_libmpv] bundle failed for ${libDir} (exit ${bundleResult})")
  endif()
endforeach()
