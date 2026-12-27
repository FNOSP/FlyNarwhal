#if defined(_WIN32) && !defined(_WIN32_WINNT)
#define _WIN32_WINNT 0x0601
#endif
#include "startup_coordinator.h"
#include "startup_identity.h"
#include <cwctype>
#include <cstdio>
#ifdef _WIN32
#include <commctrl.h>
#include <atomic>
#include <cstdint>
#include <string>
#include <thread>
#include <vector>
#include <cstdlib>

// TaskDialog requires common-controls v6. Keep the activation dependency in
// this Windows-only module rather than changing the application's manifest.
#ifdef _MSC_VER
#pragma comment(linker, "/manifestdependency:\"type='win32' name='Microsoft.Windows.Common-Controls' version='6.0.0.0' processorArchitecture='*' publicKeyToken='6595b64144ccf1df' language='*'\"")
#endif

namespace runner_startup {
namespace {
struct Handle {
  HANDLE value = nullptr;
  ~Handle() { if (value) CloseHandle(value); }
};
// Published once under the owned mutex, then state/window use interlocked access.
// Same executable path implies the same architecture/layout. Version rejects
// incompatible protocols after an in-place update.
struct Shared {
  LONG version;
  DWORD pid;
  FILETIME creation;
  volatile LONG state;
  alignas(8) volatile LONG64 window;
};
Shared* active = nullptr;  // UI thread only; never accessed by watchdog.
std::wstring ImagePath(HANDLE process) {
  std::vector<wchar_t> buffer(32768);
  DWORD size = static_cast<DWORD>(buffer.size());
  if (!QueryFullProcessImageNameW(process, 0, buffer.data(), &size)) return {};
  return std::wstring(buffer.data(), size);
}
void Explain(const wchar_t* text) {
  MessageBoxW(nullptr, text, L"FlyNarwhal", MB_OK | MB_ICONWARNING);
}
LONG ReadState(Shared* shared) {
  return InterlockedCompareExchange(&shared->state, 0, 0);
}
bool IsTerminal(Shared* shared) {
  const LONG state = ReadState(shared);
  return state == static_cast<LONG>(State::ready) ||
         state == static_cast<LONG>(State::failed);
}
struct WatchContext { std::atomic<bool> stop{false}; Shared* shared = nullptr; };
thread_local WatchContext* fallback_context = nullptr;
BOOL CALLBACK CloseFallback(HWND window, LPARAM) {
  wchar_t class_name[32] = {};
  if (GetClassNameW(window, class_name, 32) &&
      std::wstring(class_name) == L"#32770") {
    PostMessageW(window, WM_COMMAND, IDYES, 0);
  }
  return TRUE;
}
void CALLBACK FallbackTimer(HWND, UINT, UINT_PTR, DWORD) {
  if (fallback_context &&
      (fallback_context->stop.load() ||
       IsTerminal(fallback_context->shared))) {
    EnumThreadWindows(GetCurrentThreadId(), CloseFallback, 0);
  }
}
HRESULT CALLBACK DialogCallback(HWND dialog, UINT notification, WPARAM,
                                LPARAM, LONG_PTR data) {
  auto* context = reinterpret_cast<WatchContext*>(data);
  if (notification == TDN_TIMER &&
      (context->stop.load() || IsTerminal(context->shared))) {
    SendMessageW(dialog, TDM_CLICK_BUTTON, IDRETRY, 0);
  }
  return S_OK;
}
}  // namespace

struct Coordinator::Impl {
  Handle mutex;
  Handle mapping;
  Shared* shared = nullptr;
  bool owned = false;
  WatchContext watch;
  std::thread watchdog;
  ~Impl() {
    watch.stop = true;
    if (watchdog.joinable()) watchdog.join();
    if (active == shared) active = nullptr;
    if (shared) UnmapViewOfFile(shared);
    // Release only when successfully acquired, on the acquiring main thread.
    if (owned) ReleaseMutex(mutex.value);
  }
  void Watch() {
    // No COM or shell APIs on this thread; timer-enabled native task dialog
    // remains responsive even when the platform thread hangs inside Create.
    while (!watch.stop.load()) {
      for (int tick = 0; tick < 300 && !watch.stop.load(); ++tick) {
        if (IsTerminal(shared)) return;
        Sleep(100);
      }
      if (watch.stop.load() || IsTerminal(shared)) return;
      const TASKDIALOG_BUTTON buttons[] = {
          {IDRETRY, L"Continue waiting"}, {IDCANCEL, L"Exit this application"}};
      TASKDIALOGCONFIG config = {};
      config.cbSize = sizeof(config);
      config.dwFlags = TDF_CALLBACK_TIMER | TDF_SIZE_TO_CONTENT;
      config.pszWindowTitle = L"FlyNarwhal startup";
      config.pszMainInstruction = L"The application has not reported ready.";
      config.pszContent = L"Startup may be slow or blocked. You can keep waiting, or explicitly exit this application. No process will be stopped automatically.";
      config.cButtons = 2;
      config.pButtons = buttons;
      config.nDefaultButton = IDRETRY;
      config.pfCallback = DialogCallback;
      config.lpCallbackData = reinterpret_cast<LONG_PTR>(&watch);
      int button = IDRETRY;
      const HRESULT result = TaskDialogIndirect(&config, &button, nullptr, nullptr);
      if (watch.stop.load() || IsTerminal(shared)) return;
      if (SUCCEEDED(result) && button == IDCANCEL) {
        // User explicitly opted out; the UI thread may be deadlocked, so a
        // posted quit cannot guarantee exit. Never terminate another PID.
        ExitProcess(EXIT_FAILURE);
      }
      if (FAILED(result)) {
        // MessageBox runs its own modal pump on this watchdog thread. A thread
        // timer closes only this thread's dialog on stop/ready, never UI windows.
        fallback_context = &watch;
        const UINT_PTR timer = SetTimer(nullptr, 0, 100, FallbackTimer);
        if (!timer) {
          // Do not enter an uncloseable modal wait that would strand join.
          fallback_context = nullptr;
          OutputDebugStringW(L"FlyNarwhal: unable to create watchdog fallback timer.\n");
          continue;
        }
        const int fallback = MessageBoxW(nullptr,
            L"Startup has not completed. Continue waiting?\n\nYes: keep waiting. No: exit this application only.",
            L"FlyNarwhal startup", MB_YESNO | MB_DEFBUTTON1 | MB_ICONWARNING);
        KillTimer(nullptr, timer);
        fallback_context = nullptr;
        if (!watch.stop.load() &&
            !IsTerminal(shared) &&
            fallback == IDNO) ExitProcess(EXIT_FAILURE);
      }
    }
  }
};
Coordinator::Coordinator() : impl_(std::make_unique<Impl>()) {}
Coordinator::~Coordinator() = default;

int Coordinator::Start() {
  auto& impl = *impl_;
  const std::wstring path = ImagePath(GetCurrentProcess());
  if (path.empty()) { Explain(L"Cannot determine executable identity."); return -1; }
  // Preserve the shipped mutex name/seed/case folding, including the legacy
  // MAX_PATH buffer scope. The full path above is still used for PID identity.
  wchar_t legacy_path[MAX_PATH] = {};
  const DWORD legacy_length = GetModuleFileNameW(nullptr, legacy_path, MAX_PATH);
  if (!legacy_length) { Explain(L"Cannot determine mutex identity."); return -1; }
  std::wstring folded(legacy_path, legacy_length);
  for (wchar_t& ch : folded) ch = static_cast<wchar_t>(::towlower(ch));
  wchar_t mutex_name[96] = {};
  swprintf_s(mutex_name, L"Local\\FlyNarwhalSingleInstance_%016llx",
             static_cast<unsigned long long>(LegacyPathHash(folded)));
  const std::wstring name = std::wstring(mutex_name) + L"_startup_v1";
  impl.mutex.value = CreateMutexW(nullptr, FALSE, mutex_name);
  if (!impl.mutex.value) { Explain(L"Cannot create the single-instance mutex."); return -1; }
  DWORD wait = WaitForSingleObject(impl.mutex.value, 2000);
  if (wait == WAIT_FAILED) { Explain(L"Single-instance mutex wait failed."); return -1; }
  impl.owned = wait == WAIT_OBJECT_0 || wait == WAIT_ABANDONED;
  if (!impl.owned && wait != WAIT_TIMEOUT) { Explain(L"Unexpected mutex result."); return -1; }
  if (!impl.owned) {
    // A primary can be preempted between acquiring the mutex and publishing.
    // Retry publication for at most eight seconds, without blocking IPC calls.
    const ULONGLONG deadline = GetTickCount64() + 8000;
    while (GetTickCount64() < deadline) {
      Handle mapping;
      mapping.value = OpenFileMappingW(FILE_MAP_READ | FILE_MAP_WRITE, FALSE, (name + L"_state").c_str());
      if (mapping.value) {
        auto* shared = static_cast<Shared*>(MapViewOfFile(mapping.value, FILE_MAP_READ | FILE_MAP_WRITE, 0, 0, sizeof(Shared)));
        if (shared) {
          if (InterlockedCompareExchange(&shared->version, 0, 0) == 1) {
            Handle process;
            process.value = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION | SYNCHRONIZE, FALSE, shared->pid);
            FILETIME creation{}, exit{}, kernel{}, user{};
            const bool valid = process.value &&
                WaitForSingleObject(process.value, 0) == WAIT_TIMEOUT &&
                GetProcessTimes(process.value, &creation, &exit, &kernel, &user) &&
                CompareFileTime(&creation, &shared->creation) == 0 &&
                CompareStringOrdinal(ImagePath(process.value).c_str(), -1, path.c_str(), -1, TRUE) == CSTR_EQUAL;
            const LONG state = ReadState(shared);
            HWND window = reinterpret_cast<HWND>(static_cast<ULONG_PTR>(InterlockedCompareExchange64(&shared->window, 0, 0)));
            DWORD pid = 0;
            if (window) GetWindowThreadProcessId(window, &pid);
            const DWORD owner = shared->pid;
            UnmapViewOfFile(shared);
            if (!valid) { Explain(L"The existing instance identity could not be verified. No window was activated."); return -1; }
            if (state == static_cast<LONG>(State::failed)) { Explain(L"The existing instance reported startup failure. Close it before trying again."); return 1; }
            DWORD_PTR response = 0;
            if (window && pid == owner && SendMessageTimeoutW(window, WM_NULL, 0, 0, SMTO_ABORTIFHUNG | SMTO_BLOCK, 500, &response)) {
              AllowSetForegroundWindow(owner);
              if (PostMessageW(window, kActivateMessage, 0, 0)) return 1;
              Explain(L"Unable to request activation of the existing window.");
              return -1;
            }
          } else { UnmapViewOfFile(shared); }
        }
      }
      Sleep(100);
    }
    Explain(L"The existing instance is still starting, not responding, or is an older version without the startup handshake. No second instance was opened. Wait or manually close the existing/older application, then retry.");
    return 1;
  }
  impl.mapping.value = CreateFileMappingW(INVALID_HANDLE_VALUE, nullptr, PAGE_READWRITE, 0, sizeof(Shared), (name + L"_state").c_str());
  if (!impl.mapping.value) { Explain(L"Cannot create startup status mapping."); return -1; }
  impl.shared = static_cast<Shared*>(MapViewOfFile(impl.mapping.value, FILE_MAP_ALL_ACCESS, 0, 0, sizeof(Shared)));
  if (!impl.shared) { Explain(L"Cannot map startup status."); return -1; }
  auto* shared = impl.shared;
  InterlockedExchange(&shared->version, 0);
  shared->pid = GetCurrentProcessId();
  FILETIME exit{}, kernel{}, user{};
  if (!GetProcessTimes(GetCurrentProcess(), &shared->creation, &exit, &kernel, &user)) { Explain(L"Cannot read process identity."); return -1; }
  InterlockedExchange64(&shared->window, 0);
  InterlockedExchange(&shared->state, static_cast<LONG>(State::starting));
  InterlockedExchange(&shared->version, 1);
  active = shared;
  impl.watch.shared = shared;
  try { impl.watchdog = std::thread([&impl] { impl.Watch(); }); }
  catch (...) { Explain(L"Cannot start the startup watchdog."); return -1; }
  return 0;
}
bool ReportState(State state) {
  if (!active) return false;
  const LONG previous = ReadState(active);
  if (!CanTransition(static_cast<State>(previous), state)) return false;
  InterlockedExchange(&active->state, static_cast<LONG>(state));
  return true;
}
void ReportWindowVisible(HWND window) {
  if (!active) return;
  InterlockedExchange64(&active->window, static_cast<LONG64>(reinterpret_cast<ULONG_PTR>(window)));
  if (ReadState(active) == static_cast<LONG>(State::starting)) ReportState(State::window_visible);
}
}  // namespace runner_startup
#endif
