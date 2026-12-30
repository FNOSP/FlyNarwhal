// Standalone: clang++ -std=c++17 startup_state_test.cpp -o /tmp/startup_state_test
#include "startup_state.h"
#include "startup_identity.h"
static_assert(runner_startup::LegacyPathHash(L"") == 1469598103934665603ULL);
static_assert(runner_startup::LegacyPathHash(L"c:\\apps\\flynarwhal.exe") ==
              0x55d34837b5fc379cULL);
#include <cassert>
using runner_startup::CanTransition;
using runner_startup::State;
int main() {
  constexpr State states[] = {State::starting, State::window_visible,
                              State::ready, State::failed};
  constexpr bool expected[4][4] = {
      {true, true, true, true}, {false, true, true, true},
      {false, false, true, false}, {false, false, false, true}};
  for (int from = 0; from < 4; ++from) {
    for (int to = 0; to < 4; ++to) {
      assert(CanTransition(states[from], states[to]) == expected[from][to]);
    }
  }
  assert(!CanTransition(static_cast<State>(99), State::ready));
  assert(!CanTransition(State::starting, static_cast<State>(99)));
}
