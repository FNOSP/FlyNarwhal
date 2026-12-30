#ifndef RUNNER_STARTUP_COORDINATOR_H_
#define RUNNER_STARTUP_COORDINATOR_H_
#ifdef _WIN32
#include <windows.h>
#include <memory>
#include "startup_state.h"

namespace runner_startup {
constexpr UINT kActivateMessage = WM_APP + 42;
constexpr UINT kFirstFrameMessage = WM_APP + 43;
// UI-thread API. ready means Dart initialization has completed, NOT first frame.
// Channel: fly_narwhal/startup; method: setState; arguments: string "ready"
// or "failed". Native owns starting/window-visible. Returns bool accepted.
bool ReportState(State state);
void ReportWindowVisible(HWND window);
class Coordinator {
 public:
  Coordinator();
  ~Coordinator();
  Coordinator(const Coordinator&) = delete;
  Coordinator& operator=(const Coordinator&) = delete;
  // 0: primary; 1: existing instance handled; -1: error (already explained).
  int Start();
 private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
};
}  // namespace runner_startup
#endif
#endif
