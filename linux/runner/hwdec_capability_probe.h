#ifndef RUNNER_HW_DEC_CAPABILITY_PROBE_H_
#define RUNNER_HW_DEC_CAPABILITY_PROBE_H_

#include <string>
#include <vector>

namespace hwdec_capability {

// One mpv hwdec API name and the canonical codec families it can decode.
struct ApiCapability {
  std::string api;
  std::vector<std::string> codecs;
};

// Machine-level hardware decode capability snapshot. Pure STL data so the
// probe can also be exercised by a standalone native test executable.
struct HwdecCapabilitySnapshot {
  std::vector<ApiCapability> apis;  // ordered: vaapi, vdpau, nvdec (non-empty)
  std::vector<std::string> adapters;  // VA-API driver/vendor strings per node
  bool cuda_driver_initialized = false;
  bool nvcuvid_available = false;
};

// Probes VA-API (via dlopen, no libva headers/link-time dependency) and
// NVIDIA CUDA/nvcuvid/VDPAU runtimes without decoding any video stream.
// Safe to call from a non-UI worker thread.
HwdecCapabilitySnapshot ProbeHwdecCapabilities();

}  // namespace hwdec_capability

#endif  // RUNNER_HW_DEC_CAPABILITY_PROBE_H_
