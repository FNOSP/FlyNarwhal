#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <cstdlib>
#include <string>
#include <vector>

#include "flutter_window.h"
#include "startup_coordinator.h"
#include "utils.h"

namespace {
class ComApartment {
 public:
  ComApartment() : result_(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED)) {}
  ~ComApartment() { if (SUCCEEDED(result_)) CoUninitialize(); }
  bool valid() const { return SUCCEEDED(result_); }
 private:
  HRESULT result_;
};
}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t* command_line, _In_ int show_command) {
  if (!AttachConsole(ATTACH_PARENT_PROCESS) && IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }
  // Acquire before COM/Flutter/plugins. Watchdog is independent of UI pumping.
  runner_startup::Coordinator startup;
  const int ownership = startup.Start();
  if (ownership != 0) return ownership > 0 ? EXIT_SUCCESS : EXIT_FAILURE;

  ComApartment com;
  if (!com.valid()) {
    runner_startup::ReportState(runner_startup::State::failed);
    MessageBoxW(nullptr, L"Unable to initialize Windows COM.", L"FlyNarwhal", MB_OK | MB_ICONERROR);
    return EXIT_FAILURE;
  }
  try {
    flutter::DartProject project(L"data");
    project.set_dart_entrypoint_arguments(GetCommandLineArguments());
    FlutterWindow window(project);
    if (!window.Create(L"fly_narwhal", Win32Window::Point(10, 10),
                       Win32Window::Size(1280, 720))) {
      runner_startup::ReportState(runner_startup::State::failed);
      MessageBoxW(nullptr, L"Unable to create the application window.", L"FlyNarwhal", MB_OK | MB_ICONERROR);
      return EXIT_FAILURE;
    }
    window.SetQuitOnClose(true);
    MSG message{};
    BOOL result;
    while ((result = GetMessageW(&message, nullptr, 0, 0)) > 0) {
      TranslateMessage(&message);
      DispatchMessageW(&message);
    }
    if (result == -1) {
      runner_startup::ReportState(runner_startup::State::failed);
      MessageBoxW(nullptr, L"The Windows message loop failed.", L"FlyNarwhal", MB_OK | MB_ICONERROR);
      return EXIT_FAILURE;
    }
  } catch (...) {
    runner_startup::ReportState(runner_startup::State::failed);
    MessageBoxW(nullptr, L"Native application startup failed.", L"FlyNarwhal", MB_OK | MB_ICONERROR);
    return EXIT_FAILURE;
  }
  return EXIT_SUCCESS;
}
