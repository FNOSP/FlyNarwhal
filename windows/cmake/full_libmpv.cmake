function(ensure_full_libmpv_windows)
  # Pinned libmpv gpu-next (D3D11 render API, Client API 2.8) package.
  #
  # Headers, import library and runtime DLL all come from ONE immutable
  # release asset verified by a hardcoded SHA256. Never fetch "latest" or
  # checksums from a mutable branch: a mismatched header/DLL pair breaks
  # MPV_RENDER_PARAM_RENDERER / MPV_RENDER_PARAM_D3D11_* silently.
  #
  # Archive source: zhongfly/mpv-winbuild tag 2026-12-30-26d96d4092
  # (mpv commit 26d96d4092fd89037b14eb8cf6d873bda23e0a05, Client API 2.8),
  # mirrored byte-identically on Jankin-Wu/fly-narwhal-libmpv.

  set(MPV_PIN_TAG "libmpv-gpunext-2026.12.30-26d96d4092")

  if(FLUTTER_TARGET_PLATFORM STREQUAL "windows-arm64")
    set(ARCHIVE_NAME "mpv-dev-aarch64-20261230-git-26d96d4092.7z")
    set(ARCHIVE_SHA256 "77f5b27f1d8a8726beea84f932af57941d55cff12f8fb9728188755b6d9def5b")
  else()
    set(ARCHIVE_NAME "mpv-dev-x86_64-20261230-git-26d96d4092.7z")
    set(ARCHIVE_SHA256 "1f418492202c4b0887e27ed0aa1c9416071d4c8632a89ae81067781b2bc7515f")
  endif()

  set(MIRROR_BASE "https://github.com/Jankin-Wu/fly-narwhal-libmpv/releases/download/${MPV_PIN_TAG}")
  set(ARCHIVE_URL "${MIRROR_BASE}/${ARCHIVE_NAME}")

  set(LIBMPV_DIR     "${CMAKE_BINARY_DIR}/full_libmpv")
  set(LIBMPV_EXTRACT "${LIBMPV_DIR}/extracted-${MPV_PIN_TAG}")
  set(LIBMPV_ARCHIVE "${LIBMPV_DIR}/${ARCHIVE_NAME}")
  set(LIBMPV_STAGE   "${CMAKE_BINARY_DIR}/libmpv")
  file(MAKE_DIRECTORY "${LIBMPV_DIR}")

  # -- 1. Obtain the archive (local cache pre-seed, build cache, or network) --
  set(NEEDS_DOWNLOAD TRUE)
  if(EXISTS "${LIBMPV_ARCHIVE}")
    file(SHA256 "${LIBMPV_ARCHIVE}" HASH_OUT)
    if(HASH_OUT STREQUAL ARCHIVE_SHA256)
      message(STATUS "[libmpv] Using verified build-cache archive")
      set(NEEDS_DOWNLOAD FALSE)
    else()
      message(STATUS "[libmpv] Removing stale build-cache archive with bad SHA256")
      file(REMOVE "${LIBMPV_ARCHIVE}")
    endif()
  endif()

  if(NEEDS_DOWNLOAD)
    # Optional pre-seeded cache directory (env FLY_NARWHAL_LIBMPV_CACHE or
    # -DFLY_NARWHAL_LIBMPV_CACHE=<dir>) so offline/LAN hosts can supply the
    # exact archive without contacting GitHub. Still verified by SHA256.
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
        "Write-Host '[libmpv] Downloading pinned libmpv (~34 MB)...'; $orig = '${ARCHIVE_URL}'; $out = '${OUT_NATIVE}'; $urls = @($orig, \"https://ghfast.top/$orig\", \"https://gh-proxy.com/$orig\"); $ok = $false; foreach ($url in $urls) { Write-Host \"[libmpv] trying: $url\"; if (Test-Path $out) { Remove-Item $out -Force }; try { $job = Start-Job -ScriptBlock { param($u, $o) $ProgressPreference = 'SilentlyContinue'; Invoke-WebRequest -Uri $u -OutFile $o -MaximumRedirection 10 -UseBasicParsing -TimeoutSec 45 } -ArgumentList $url, $out; if (Wait-Job $job -Timeout 120) { Receive-Job $job -ErrorAction SilentlyContinue | Out-Null; Remove-Job $job -Force -ErrorAction SilentlyContinue; if ((Test-Path $out) -and ((Get-Item $out).Length -gt 0)) { $ok = $true; break } } else { Stop-Job $job -ErrorAction SilentlyContinue; Remove-Job $job -Force -ErrorAction SilentlyContinue } } catch {} }; if ($ok) { exit 0 } else { exit 1 }"
      RESULT_VARIABLE DL_RESULT
      ERROR_VARIABLE DL_ERROR
    )
    if(NOT DL_RESULT EQUAL 0)
      message(FATAL_ERROR "[libmpv] Failed to download pinned archive ${ARCHIVE_NAME}: ${DL_ERROR}")
    endif()
  endif()

  file(SHA256 "${LIBMPV_ARCHIVE}" ARCHIVE_HASH_CHECK)
  if(NOT ARCHIVE_HASH_CHECK STREQUAL ARCHIVE_SHA256)
    message(FATAL_ERROR
      "[libmpv] SHA256 mismatch for ${ARCHIVE_NAME}: expected ${ARCHIVE_SHA256}, got ${ARCHIVE_HASH_CHECK}")
  endif()

  # -- 2. Extract and stage a single canonical libmpv directory --------------
  set(EXPECTED_STAMP "${MPV_PIN_TAG}|${ARCHIVE_SHA256}")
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

  message(STATUS "[libmpv] Staged unified libmpv at ${LIBMPV_STAGE}")
  # Single source of truth for media_kit_video includes/link and bundling.
  set(FULL_LIBMPV_DLL "${LIBMPV_STAGE}/libmpv-2.dll" PARENT_SCOPE)
  set(LIBMPV_SRC "${LIBMPV_STAGE}" PARENT_SCOPE)
  set(LIBMPV_SRC_VALID TRUE PARENT_SCOPE)
endfunction()
