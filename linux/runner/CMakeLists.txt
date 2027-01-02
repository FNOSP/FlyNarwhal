cmake_minimum_required(VERSION 3.13)
project(runner LANGUAGES CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME}
  "main.cc"
  "my_application.cc"
  "hwdec_capability_probe.cpp"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
)

find_package(Threads REQUIRED)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the application ID.
add_definitions(-DAPPLICATION_ID="${APPLICATION_ID}")

# Add dependency libraries. Add any application-specific dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter)
target_link_libraries(${BINARY_NAME} PRIVATE ${CMAKE_DL_LIBS} Threads::Threads)

# Flutter 3.50's libflutter_linux_gtk.so exports its LLVM libunwind's
# _Unwind_* symbols (upstream flutter/flutter#196402, #197043). When media_kit
# dlopens the system libmpv — which links LuaJIT — LuaJIT's exception unwinding
# resolves _Unwind_RaiseException to Flutter's unwinder instead of libgcc_s's
# GNU unwinder. A routine JIT trace abort inside mpv's Lua scripts (lua/stats,
# lua/osc) then SIGSEGVs in lj_err_unwind_dwarf. Link libgcc_s before the
# engine and force it to survive --as-needed so the GNU unwinder wins the
# global symbol lookup again.
target_link_options(${BINARY_NAME} PRIVATE "LINKER:--push-state,--no-as-needed,-lgcc_s,--pop-state")

target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::GTK)

# XShape rounds the native window's corners on X11 (see my_application.cc).
pkg_check_modules(X11 REQUIRED IMPORTED_TARGET x11)
pkg_check_modules(XEXT REQUIRED IMPORTED_TARGET xext)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::X11 PkgConfig::XEXT)

target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")

# === Full libmpv bundling ===
# The SDK comes from scripts/libmpv/libmpv.lock.json; the host's system mpv is
# never a fallback. See linux/cmake/ensure_full_libmpv.cmake.
#
# This must live in the same directory scope as the target (`fly_narwhal` is
# created above), because add_custom_command(TARGET ... POST_BUILD) is rejected
# otherwise. Flutter's hot reload (`r`/`R`) only pushes a new Dart kernel and
# does not relink the ELF, so this hook only fires on actual C++ rebuilds.
add_custom_command(
  TARGET ${BINARY_NAME} POST_BUILD
  COMMAND ${CMAKE_COMMAND}
    -DFLY_NARWHAL_FETCH_FULL_LIBMPV=${FLY_NARWHAL_FETCH_FULL_LIBMPV}
    -DFLY_NARWHAL_SOURCE_DIR=${CMAKE_CURRENT_SOURCE_DIR}/../..
    -DFLY_NARWHAL_BUILD_DIR=${CMAKE_BINARY_DIR}
    -DCMAKE_SYSTEM_PROCESSOR=${CMAKE_SYSTEM_PROCESSOR}
    -DCMAKE_SOURCE_DIR=${CMAKE_SOURCE_DIR}
    -DCMAKE_BINARY_DIR=${CMAKE_BINARY_DIR}
    -P "${CMAKE_CURRENT_SOURCE_DIR}/../cmake/ensure_full_libmpv.cmake"
  COMMENT "Bundling pinned full libmpv SDK"
  VERBATIM
)
