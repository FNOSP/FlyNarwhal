#ifndef RUNNER_HW_DEC_CAPABILITY_PROBE_H_
#define RUNNER_HW_DEC_CAPABILITY_PROBE_H_

#include <string>
#include <vector>

namespace hwdec_capability {

// Canonical codec families returned by the probe.
// One entry: an mpv hwdec API name and the codec families it can decode.
struct ApiCapability {
  std::string api;
  std::vector<std::string> codecs;
};

// One non-software hardware D3D11 adapter and its decoder codec families.
struct AdapterCapability {
  std::string name;
  unsigned int vendor_id = 0;
  std::vector<std::string> codecs;
};

// Machine-level hardware decode capability snapshot. Pure STL data so the
// probe can also be exercised by a standalone native test executable.
struct HwdecCapabilitySnapshot {
  std::vector<ApiCapability> apis;  // ordered: d3d11va, nvdec, cuda
  std::vector<AdapterCapability> adapters;  // non-software hardware adapters
  bool cuda_driver_initialized = false;
  bool nvcuvid_available = false;
};

// Queries D3D11 video decoder profiles + output formats + decoder config
// counts on real hardware adapters, and cross-checks CUDA/NVDEC runtimes.
// Never opens a window, creates a swapchain, or decodes a video stream.
HwdecCapabilitySnapshot ProbeHwdecCapabilities();

}  // namespace hwdec_capability

#endif  // RUNNER_HW_DEC_CAPABILITY_PROBE_H_
