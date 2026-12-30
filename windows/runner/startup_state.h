#ifndef RUNNER_STARTUP_STATE_H_
#define RUNNER_STARTUP_STATE_H_
#include <cstdint>
namespace runner_startup {
enum class State : int32_t { starting = 0, window_visible = 1, ready = 2, failed = 3 };
constexpr bool CanTransition(State from, State to) {
  if (from == to) return true;
  switch (from) {
    case State::starting:
      return to == State::window_visible || to == State::ready || to == State::failed;
    case State::window_visible:
      return to == State::ready || to == State::failed;
    case State::ready:
    case State::failed:
      return false;
  }
  return false;
}
}  // namespace runner_startup
#endif
