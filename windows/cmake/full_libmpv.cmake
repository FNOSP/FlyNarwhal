# Capture this module's directory at file scope: inside a function CMake's
# CMAKE_CURRENT_LIST_DIR points to the caller's directory, not this file.
set(_FULL_LIBMPV_MODULE_DIR "${CMAKE_CURRENT_LIST_DIR}")

function(ensure_full_libmpv_windows)
  # Pinned libmpv gpu-next (D3D11 render API, Client API >= 2.8) package built
  # and published by Jankin-Wu/fly-narwhal-libmpv CI.
  #
  # Single source of truth: scripts/libmpv/libmpv.lock.json. Both the CI
  # prefetch script (scripts/libmpv/fetch_libmpv.dart) and this CMake staging
  # function read the same tag/asset/archiveSha256, and CI additionally checks
  # the bundled libmpv-2.dll against dllSha256 from the same lock file.

  if(CMAKE_VERSION VERSION_LESS "3.19")
    message(FATAL_ERROR "[libmpv] CMake >= 3.19 is required to read libmpv.lock.json (found ${CMAKE_VERSION})")
  endif()

  set(MPV_LOCK_FILE "${_FULL_LIBMPV_MODULE_DIR}/../../scripts/libmpv/libmpv.lock.json")
  if(NOT EXISTS "${MPV_LOCK_FILE}")
    message(FATAL_ERROR "[libmpv] Lock file missing: ${MPV_LOCK_FILE}")
  endif()
  file(READ "${MPV_LOCK_FILE}" MPV_LOCK_JSON)

  if(FLUTTER_TARGET_PLATFORM STREQUAL "windows-arm64")
    set(MPV_ARCH "arm64")
  else()
    set(MPV_ARCH "x64")
  endif()

  string(JSON MPV_REPO GET "${MPV_LOCK_JSON}" release repo)
  string(JSON MPV_PIN_TAG GET "${MPV_LOCK_JSON}" release tag)
  string(JSON ARCHIVE_NAME GET "${MPV_LOCK_JSON}" windows targets "${MPV_ARCH}" asset)
  string(JSON ARCHIVE_SHA256_RAW GET "${MPV_LOCK_JSON}" windows targets "${MPV_ARCH}" archiveSha256)
  string(TOLOWER "${ARCHIVE_SHA256_RAW}" ARCHIVE_SHA256)

  string(LENGTH "${ARCHIVE_SHA256}" ARCHIVE_SHA_LEN)
  if(NOT ARCHIVE_SHA_LEN EQUAL 64 OR NOT ARCHIVE_SHA256 MATCHES "^[0-9a-f]+$")
    message(FATAL_ERROR "[libmpv] Invalid archiveSha256 in libmpv.lock.json for ${MPV_ARCH}: ${ARCHIVE_SHA256}")
  endif()

  set(MIRROR_BASE "https://github.com/${MPV_REPO}/releases/download/${MPV_PIN_TAG}")
  set(ARCHIVE_URL "${MIRROR_BASE}/${ARCHIVE_NAME}")

  set(LIBMPV_DIR     "${CMAKE_BINARY_DIR}/full_libmpv")
  set(LIBMPV_EXTRACT "${LIBMPV_DIR}/extracted-${ARCHIVE_SHA256}-${MPV_ARCH}")
  set(LIBMPV_ARCHIVE "${LIBMPV_DIR}/${ARCHIVE_NAME}")
  set(LIBMPV_STAGE   "${CMAKE_BINARY_DIR}/libmpv")
  file(MAKE_DIRECTORY "${LIBMPV_DIR}")

  # -- 1. Obtain the archive (local cache pre-seed, build cache, or network) --
  set(NEEDS_DOWNLOAD TRUE)
  if(EXISTS "${LIBMPV_ARCHIVE}")
    file(SHA256 "${LIBMPV_ARCHIVE}" CURRENT_ARCHIVE_SHA)
    string(TOLOWER "${CURRENT_ARCHIVE_SHA}" CURRENT_ARCHIVE_SHA)
    if(CURRENT_ARCHIVE_SHA STREQUAL ARCHIVE_SHA256)
      message(STATUS "[libmpv] Using verified build-cache archive")
      set(NEEDS_DOWNLOAD FALSE)
    else()
      message(STATUS "[libmpv] Removing stale build-cache archive with bad SHA256")
      file(REMOVE "${LIBMPV_ARCHIVE}")
    endif()
  endif()

  if(NEEDS_DOWNLOAD)
    # Pre-seeded by CI `fetch_libmpv.dart windows <arch>` (FLY_NARWHAL_LIBMPV_CACHE)
    # or supplied manually. Always verified against libmpv.lock.json SHA256.
    set(PRESEED_DIRS "")
    if(DEFINED FLY_NARWHAL_LIBMPV_CACHE)
      list(APPEND PRESEED_DIRS "${FLY_NARWHAL_LIBMPV_CACHE}")
    endif()
    if(DEFINED ENV{FLY_NARWHAL_LIBMPV_CACHE})
      list(APPEND PRESEED_DIRS "$ENV{FLY_NARWHAL_LIBMPV_CACHE}")
    endif()
    if(EXISTS "D:/.cache/fly-narwhal-archives")
      list(APPEND PRESEED_DIRS "D:/.cache/fly-narwhal-archives")
    endif()
    foreach(_dir IN LISTS PRESEED_DIRS)
      if(EXISTS "${_dir}/${ARCHIVE_NAME}")
        file(SHA256 "${_dir}/${ARCHIVE_NAME}" _pre_hash)
        string(TOLOWER "${_pre_hash}" _pre_hash)
        if(_pre_hash STREQUAL ARCHIVE_SHA256)
          file(COPY "${_dir}/${ARCHIVE_NAME}" DESTINATION "${LIBMPV_DIR}")
          message(STATUS "[libmpv] Used pre-seeded archive from ${_dir}")
          set(NEEDS_DOWNLOAD FALSE)
          break()
        endif()
      endif()
    endforeach()
  endif()

  if(NEEDS_DOWNLOAD)
    file(TO_NATIVE_PATH "${LIBMPV_ARCHIVE}" OUT_NATIVE)
    execute_process(
      COMMAND powershell -NoProfile -ExecutionPolicy Bypass -Command
        "Write-Host '[libmpv] Downloading pinned libmpv (~34 MB)...'; $orig = '${ARCHIVE_URL}'; $out = '${OUT_NATIVE}'; $urls = @($orig, \"https://gh-proxy.com/$orig\"); $ok = $false; foreach ($url in $urls) { Write-Host \"[libmpv] trying: $url\"; if (Test-Path $out) { Remove-Item $out -Force }; try { $job = Start-Job -ScriptBlock { param($u, $o) $ProgressPreference = 'SilentlyContinue'; Invoke-WebRequest -Uri $u -OutFile $o -MaximumRedirection 10 -UseBasicParsing -TimeoutSec 45 } -ArgumentList $url, $out; if (Wait-Job $job -Timeout 120) { Receive-Job $job -ErrorAction SilentlyContinue | Out-Null; Remove-Job $job -Force -ErrorAction SilentlyContinue; if ((Test-Path $out) -and ((Get-Item $out).Length -gt 0)) { $ok = $true; break } } else { Stop-Job $job -ErrorAction SilentlyContinue; Remove-Job $job -Force -ErrorAction SilentlyContinue } } catch {} }; if ($ok) { exit 0 } else { exit 1 }"
      RESULT_VARIABLE DL_RESULT
      ERROR_VARIABLE DL_ERROR
    )
    if(NOT DL_RESULT EQUAL 0)
      message(FATAL_ERROR "[libmpv] Failed to download pinned archive ${ARCHIVE_NAME}: ${DL_ERROR}")
    endif()
  endif()

  file(SHA256 "${LIBMPV_ARCHIVE}" ARCHIVE_HASH_CHECK)
  string(TOLOWER "${ARCHIVE_HASH_CHECK}" ARCHIVE_HASH_CHECK)
  if(NOT ARCHIVE_HASH_CHECK STREQUAL ARCHIVE_SHA256)
    message(FATAL_ERROR
      "[libmpv] SHA256 mismatch for ${ARCHIVE_NAME}: expected ${ARCHIVE_SHA256}, got ${ARCHIVE_HASH_CHECK}")
  endif()

  # -- 2. Extract and stage a single canonical libmpv directory --------------
  set(EXPECTED_STAMP "${MPV_PIN_TAG}|${ARCHIVE_SHA256}|${MPV_ARCH}")
  set(STAGE_STAMP "${LIBMPV_STAGE}/.full-libmpv-stamp")
  set(NEEDS_EXTRACT TRUE)
  if(EXISTS "${STAGE_STAMP}" AND EXISTS "${LIBMPV_STAGE}/libmpv-2.dll" AND EXISTS "${LIBMPV_STAGE}/libmpv.dll.a" AND EXISTS "${LIBMPV_STAGE}/include/client.h" AND EXISTS "${LIBMPV_STAGE}/include/render.h")
    file(READ "${STAGE_STAMP}" CURRENT_STAMP)
    string(STRIP "${CURRENT_STAMP}" CURRENT_STAMP)
    if(CURRENT_STAMP STREQUAL EXPECTED_STAMP)
      set(NEEDS_EXTRACT FALSE)
    endif()
  endif()

  if(NEEDS_EXTRACT)
    file(REMOVE_RECURSE "${LIBMPV_EXTRACT}" "${LIBMPV_STAGE}")
    file(MAKE_DIRECTORY "${LIBMPV_EXTRACT}")
    find_program(SEVENZ_EXE NAMES 7z 7za)
    foreach(TRY "C:/Program Files/7-Zip/7z.exe" "C:/Program Files (x86)/7-Zip/7z.exe")
      if(NOT SEVENZ_EXE AND EXISTS "${TRY}")
        set(SEVENZ_EXE "${TRY}")
      endif()
    endforeach()

    set(EXTRACTED_OK FALSE)
    if(SEVENZ_EXE)
      execute_process(
        COMMAND "${SEVENZ_EXE}" x "${LIBMPV_ARCHIVE}" "-o${LIBMPV_EXTRACT}" -y
        RESULT_VARIABLE EXTRACT_RESULT
      )
      if(EXTRACT_RESULT EQUAL 0)
        set(EXTRACTED_OK TRUE)
      endif()
    endif()
    if(NOT EXTRACTED_OK)
      # CMake bundles libarchive, which reads .7z archives directly.
      execute_process(
        COMMAND "${CMAKE_COMMAND}" -E tar xf "${LIBMPV_ARCHIVE}"
        WORKING_DIRECTORY "${LIBMPV_EXTRACT}"
        RESULT_VARIABLE TAR_RESULT
      )
      if(TAR_RESULT EQUAL 0)
        set(EXTRACTED_OK TRUE)
      endif()
    endif()
    if(NOT EXTRACTED_OK)
      message(FATAL_ERROR "[libmpv] Failed to extract ${LIBMPV_ARCHIVE}")
    endif()

    if(NOT EXISTS "${LIBMPV_EXTRACT}/include/mpv/client.h" OR NOT EXISTS "${LIBMPV_EXTRACT}/libmpv.dll.a" OR NOT EXISTS "${LIBMPV_EXTRACT}/libmpv-2.dll")
      message(FATAL_ERROR "[libmpv] Extracted archive is missing include/mpv/client.h, libmpv.dll.a or libmpv-2.dll")
    endif()

    # Guard against accidentally pointing an arch build at the other arch's bundle.
    if(EXISTS "${LIBMPV_EXTRACT}/manifest.json")
      file(READ "${LIBMPV_EXTRACT}/manifest.json" MPV_BUNDLE_MANIFEST)
      string(JSON BUNDLE_ARCH ERROR_VARIABLE BUNDLE_ARCH_ERR GET "${MPV_BUNDLE_MANIFEST}" arch)
      if(NOT BUNDLE_ARCH_ERR AND NOT BUNDLE_ARCH STREQUAL MPV_ARCH)
        message(FATAL_ERROR "[libmpv] Archive manifest arch ${BUNDLE_ARCH} does not match target ${MPV_ARCH}")
      endif()
    endif()

    file(MAKE_DIRECTORY "${LIBMPV_STAGE}/include")
    file(GLOB _mpv_headers "${LIBMPV_EXTRACT}/include/mpv/*.h")
    foreach(_h IN LISTS _mpv_headers)
      get_filename_component(_h_name "${_h}" NAME)
      file(COPY "${_h}" DESTINATION "${LIBMPV_STAGE}/include")
    endforeach()
    file(COPY "${LIBMPV_EXTRACT}/libmpv.dll.a" DESTINATION "${LIBMPV_STAGE}")
    file(COPY "${LIBMPV_EXTRACT}/libmpv-2.dll" DESTINATION "${LIBMPV_STAGE}")
    file(WRITE "${STAGE_STAMP}" "${EXPECTED_STAMP}\n")
  endif()

  message(STATUS "[libmpv] Staged unified libmpv at ${LIBMPV_STAGE} (from ${MPV_PIN_TAG}, ${MPV_ARCH})")
  # Single source of truth for media_kit_video includes/link and bundling.
  set(FULL_LIBMPV_DLL "${LIBMPV_STAGE}/libmpv-2.dll" PARENT_SCOPE)
  set(LIBMPV_SRC "${LIBMPV_STAGE}" PARENT_SCOPE)
  set(LIBMPV_SRC_VALID TRUE PARENT_SCOPE)
endfunction()
