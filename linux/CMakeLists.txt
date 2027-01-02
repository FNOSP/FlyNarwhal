# Project-level configuration.
cmake_minimum_required(VERSION 3.13)
project(runner LANGUAGES CXX)

# The name of the executable created for the application. Change this to change
# the on-disk name of your application.
set(BINARY_NAME "fly_narwhal")
# The unique GTK application identifier for this application. See:
# https://wiki.gnome.org/HowDoI/ChooseApplicationID
set(APPLICATION_ID "com.jankinwu.fly_narwhal")

# Explicitly opt in to modern CMake behaviors to avoid warnings with recent
# versions of CMake.
cmake_policy(SET CMP0063 NEW)

# Load bundled libraries from the lib/ directory relative to the binary.
set(CMAKE_INSTALL_RPATH "$ORIGIN/lib")

# Root filesystem for cross-building.
if(FLUTTER_TARGET_PLATFORM_SYSROOT)
  set(CMAKE_SYSROOT ${FLUTTER_TARGET_PLATFORM_SYSROOT})
  set(CMAKE_FIND_ROOT_PATH ${CMAKE_SYSROOT})
  set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
  set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
  set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
  set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
endif()

# Define build configuration options.
if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE "Debug" CACHE
    STRING "Flutter build mode" FORCE)
  set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS
    "Debug" "Profile" "Release")
endif()

# Bundle the pinned full libmpv SDK and runtime closure into every Linux
# build type. The source archive is fetched and verified by
# scripts/libmpv/fetch_libmpv.dart from one immutable libmpv release. Set
# FLY_NARWHAL_FETCH_FULL_LIBMPV=OFF only for an intentional unbundled local
# experiment; release builds keep the default ON.
option(FLY_NARWHAL_FETCH_FULL_LIBMPV
  "Bundle the pinned full libmpv SDK into the Linux application" ON)

# Compilation settings that should be applied to most targets.
#
# Be cautious about adding new options here, as plugins use this function by
# default. In most cases, you should add new options to specific targets instead
# of modifying this function.
function(APPLY_STANDARD_SETTINGS TARGET)
  target_compile_features(${TARGET} PUBLIC cxx_std_14)
  target_compile_options(${TARGET} PRIVATE -Wall -Werror)
  target_compile_options(${TARGET} PRIVATE "$<$<NOT:$<CONFIG:Debug>>:-O3>")
  target_compile_definitions(${TARGET} PRIVATE "$<$<NOT:$<CONFIG:Debug>>:NDEBUG>")
endfunction()

# Flutter library and tool build rules.
set(FLUTTER_MANAGED_DIR "${CMAKE_CURRENT_SOURCE_DIR}/flutter")
add_subdirectory(${FLUTTER_MANAGED_DIR})

# The pinned full libmpv SDK is the sole source of mpv headers and runtime;
# fetch it before media_kit_video's pkg-config check in generated_plugins.cmake.
set(FLY_NARWHAL_PROJECT_ROOT "${CMAKE_CURRENT_LIST_DIR}/..")
if(FLY_NARWHAL_FETCH_FULL_LIBMPV)
  if(CMAKE_SYSTEM_PROCESSOR MATCHES "(aarch64|arm64)")
    set(_libmpv_arch "arm64")
    set(_libmpv_arch_dir "aarch64")
  else()
    set(_libmpv_arch "x64")
    set(_libmpv_arch_dir "x86_64")
  endif()
  set(_libmpv_sdk "${PROJECT_BINARY_DIR}/libmpv-sdk")
  if(NOT DEFINED ENV{FLY_NARWHAL_LIBMPV_CACHE})
    set(ENV{FLY_NARWHAL_LIBMPV_CACHE} "${FLY_NARWHAL_PROJECT_ROOT}/build/linux/libmpv_cache/${_libmpv_arch_dir}")
  endif()
  execute_process(
    COMMAND dart run "${FLY_NARWHAL_PROJECT_ROOT}/scripts/libmpv/fetch_libmpv.dart" linux "${_libmpv_arch}"
    WORKING_DIRECTORY "${FLY_NARWHAL_PROJECT_ROOT}"
    RESULT_VARIABLE _libmpv_fetch
  )
  if(NOT _libmpv_fetch EQUAL 0)
    message(FATAL_ERROR "Pinned libmpv SDK fetch failed before plugin configuration")
  endif()
  set(_libmpv_current "$ENV{FLY_NARWHAL_LIBMPV_CACHE}/current-linux-${_libmpv_arch}")
  set(_libmpv_selected "")
  if(EXISTS "${_libmpv_current}")
    file(STRINGS "${_libmpv_current}" _libmpv_candidate LIMIT_COUNT 1)
    if(EXISTS "${_libmpv_candidate}/.verified")
      set(_libmpv_selected "${_libmpv_candidate}")
    endif()
  endif()
  if(_libmpv_selected STREQUAL "")
    message(FATAL_ERROR "No verified pinned libmpv SDK found")
  endif()
  file(REMOVE_RECURSE "${_libmpv_sdk}")
  file(COPY "${_libmpv_selected}/include" DESTINATION "${_libmpv_sdk}")
  file(COPY "${_libmpv_selected}/lib" DESTINATION "${_libmpv_sdk}")
  file(WRITE "${_libmpv_sdk}/mpv.pc"
    "Name: mpv\nDescription: pinned libmpv\nVersion: 2.8\nCflags: -I\${pcfiledir}/include\nLibs: -L\${pcfiledir}/lib -l:libmpv.so.2\n")
  set(ENV{PKG_CONFIG_PATH} "${_libmpv_sdk}${CMAKE_HOST_SYSTEM_PATH_SEPARATOR}$ENV{PKG_CONFIG_PATH}")
endif()

# System-level dependencies.
find_package(PkgConfig REQUIRED)
pkg_check_modules(GTK REQUIRED IMPORTED_TARGET gtk+-3.0)

# Application build; see runner/CMakeLists.txt.
add_subdirectory("runner")

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)

# Only the install-generated bundle's copy of the executable will launch
# correctly, since the resources must in the right relative locations. To avoid
# people trying to run the unbundled copy, put it in a subdirectory instead of
# the default top-level location.
set_target_properties(${BINARY_NAME}
  PROPERTIES
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/intermediates_do_not_run"
)

# === Full libmpv bundling =================================================
# The POST_BUILD hook for bundling full libmpv lives in runner/CMakeLists.txt:
# add_custom_command(TARGET ...) must be declared in the same directory scope
# where the target is created (the runner subdirectory), otherwise CMake
# rejects it with "TARGET was not created in this directory".


# Generated plugin build rules, which manage building the plugins and adding
# them to the application.
include(flutter/generated_plugins.cmake)


# === Installation ===
# By default, "installing" just makes a relocatable bundle in the build
# directory.
set(BUILD_BUNDLE_DIR "${PROJECT_BINARY_DIR}/bundle")
if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
  set(CMAKE_INSTALL_PREFIX "${BUILD_BUNDLE_DIR}" CACHE PATH "..." FORCE)
endif()

# Start with a clean build bundle directory every time.
install(CODE "
  file(REMOVE_RECURSE \"${BUILD_BUNDLE_DIR}/\")
  " COMPONENT Runtime)

set(INSTALL_BUNDLE_DATA_DIR "${CMAKE_INSTALL_PREFIX}/data")
set(INSTALL_BUNDLE_LIB_DIR "${CMAKE_INSTALL_PREFIX}/lib")

install(TARGETS ${BINARY_NAME} RUNTIME DESTINATION "${CMAKE_INSTALL_PREFIX}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_ICU_DATA_FILE}" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
  COMPONENT Runtime)

foreach(bundled_library ${PLUGIN_BUNDLED_LIBRARIES})
  install(FILES "${bundled_library}"
    DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
    COMPONENT Runtime)
endforeach(bundled_library)

# Copy the native assets provided by the build.dart from all packages.
set(NATIVE_ASSETS_DIR "${PROJECT_BUILD_DIR}native_assets/linux/")
install(DIRECTORY "${NATIVE_ASSETS_DIR}"
   DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
   COMPONENT Runtime)

# Fully re-copy the assets directory on each build to avoid having stale files
# from a previous install.
set(FLUTTER_ASSET_DIR_NAME "flutter_assets")
install(CODE "
  file(REMOVE_RECURSE \"${INSTALL_BUNDLE_DATA_DIR}/${FLUTTER_ASSET_DIR_NAME}\")
  " COMPONENT Runtime)
install(DIRECTORY "${PROJECT_BUILD_DIR}/${FLUTTER_ASSET_DIR_NAME}"
  DESTINATION "${INSTALL_BUNDLE_DATA_DIR}" COMPONENT Runtime)

# Install the AOT library on non-Debug builds only.
if(NOT CMAKE_BUILD_TYPE MATCHES "Debug")
  install(FILES "${AOT_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
    COMPONENT Runtime)
endif()

# Install the libmpv runtime closure into the installed bundle after every
# install rule. The runner's POST_BUILD hook runs before the install cleanup
# above, so copy it again here with relocatable $ORIGIN runpaths.
if(FLY_NARWHAL_FETCH_FULL_LIBMPV)
  install(CODE "
    execute_process(
      COMMAND dart run \"${FLY_NARWHAL_PROJECT_ROOT}/scripts/linux/bundle_full_libmpv.dart\"
        \"${CMAKE_INSTALL_PREFIX}\" \"${PROJECT_BINARY_DIR}/libmpv-sdk/lib\"
      WORKING_DIRECTORY \"${FLY_NARWHAL_PROJECT_ROOT}\"
      RESULT_VARIABLE libmpv_bundle_result
    )
    if(NOT libmpv_bundle_result EQUAL 0)
      message(FATAL_ERROR \"libmpv runtime bundle failed for ${CMAKE_INSTALL_PREFIX}\")
    endif()
  " COMPONENT Runtime)
endif()
