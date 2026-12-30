#ifndef RUNNER_STARTUP_IDENTITY_H_
#define RUNNER_STARTUP_IDENTITY_H_
#include <cstdint>
#include <string_view>
namespace runner_startup {
// Preserve the historical mutex seed (not the standard FNV offset basis).
// Input must already be lowercased using the runner's historical towlower.
constexpr uint64_t LegacyPathHash(std::wstring_view folded) {
  uint64_t hash = 1469598103934665603ULL;
  for (wchar_t ch : folded) {
    hash ^= static_cast<uint64_t>(ch);
    hash *= 1099511628211ULL;
  }
  return hash;
}
}  // namespace runner_startup
#endif
