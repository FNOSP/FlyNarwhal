#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <cwctype>
#include <cstdio>
#include <string>
#include <vector>

#include "flutter_window.h"
#include "utils.h"

namespace {

// Class name Win32Window registers (win32_window.cpp). Used to find the
// window of an already running instance.
constexpr const wchar_t kRunnerWindowClassName[] =
    L"FLUTTER_RUNNER_WIN32_WINDOW";

// How long a launching instance waits for the mutex before deciding another
// instance owns the app. The update helpers relaunch the executable once the
// previous process has gone; this window covers the tail of that shutdown so
// an update never ends up with no window at all.
constexpr DWORD kInstanceMutexWaitMs = 2000;

// Scoped to this executable's path so two different installs (e.g. a local
// development build next to the installed release) do not block each other.
std::wstring BuildInstanceMutexName() {
  wchar_t path[MAX_PATH] = {};
  const DWORD length = ::GetModuleFileNameW(nullptr, path, MAX_PATH);

  // FNV-1a over the lower-cased path.
  unsigned long long hash = 1469598103934665603ULL;
  for (DWORD i = 0; i < length; ++i) {
    hash ^= static_cast<unsigned long long>(::towlower(path[i]));
    hash *= 1099511628211ULL;
  }

  wchar_t name[96] = {};
  swprintf_s(name, L"Local\\FlyNarwhalSingleInstance_%016llx", hash);
  return name;
}

// Brings the already running instance to the front. SetForegroundWindow is
// subject to the foreground lock, so attach to the target thread first.
void ActivateExistingInstance() {
  HWND existing = ::FindWindowW(kRunnerWindowClassName, nullptr);
  if (existing == nullptr) {
    return;
  }
  if (::IsIconic(existing)) {
    ::ShowWindow(existing, SW_RESTORE);
  } else {
    ::ShowWindow(existing, SW_SHOW);
  }

  const DWORD target_thread = ::GetWindowThreadProcessId(existing, nullptr);
  const DWORD current_thread = ::GetCurrentThreadId();
  if (target_thread != 0 && target_thread != current_thread) {
    ::AttachThreadInput(current_thread, target_thread, TRUE);
    ::SetForegroundWindow(existing);
    ::AttachThreadInput(current_thread, target_thread, FALSE);
  } else {
    ::SetForegroundWindow(existing);
  }
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  // Single instance: without this every launch opens another full window,
  // and an instance still loading its home page reads as a blank, unusable
  // window sitting behind the real one.
  const std::wstring mutex_name = BuildInstanceMutexName();
  HANDLE instance_mutex = ::CreateMutexW(nullptr, FALSE, mutex_name.c_str());
  if (instance_mutex != nullptr) {
    const DWORD wait = ::WaitForSingleObject(instance_mutex,
                                             kInstanceMutexWaitMs);
    // WAIT_ABANDONED means the previous owner died without releasing; the
    // mutex is ours either way.
    if (wait != WAIT_OBJECT_0 && wait != WAIT_ABANDONED) {
      ::CloseHandle(instance_mutex);
      ActivateExistingInstance();
      ::CoUninitialize();
      return EXIT_SUCCESS;
    }
    // Keep the handle open for the process lifetime so the mutex stays owned.
  }

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"fly_narwhal", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
