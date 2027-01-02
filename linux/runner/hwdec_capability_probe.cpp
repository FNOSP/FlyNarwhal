#include "hwdec_capability_probe.h"

#include <dlfcn.h>
#include <fcntl.h>
#include <glob.h>
#include <unistd.h>

#include <algorithm>
#include <set>
#include <vector>

namespace hwdec_capability {
namespace {

// Minimal libva ABI declarations. Declared locally so building the runner does
// not require libva-dev headers or link-time libva libraries; only the runtime
// libva.so.2 and libva-drm.so.2 shared objects are dlopen'ed when present.
using VADisplay = void*;
using VAStatus = int;
using VAProfile = int;
using VAEntrypoint = int;
using VAConfigID = unsigned int;

constexpr VAStatus kVAStatusSuccess = 0x00000000;
constexpr VAEntrypoint kVAEntrypointVLD = 1;

using PFN_vaGetDisplayDRM = VADisplay (*)(int fd);
using PFN_vaInitialize = VAStatus (*)(VADisplay, int* major, int* minor);
using PFN_vaTerminate = VAStatus (*)(VADisplay);
using PFN_vaMaxNumProfiles = int (*)(VADisplay);
using PFN_vaMaxNumEntrypoints = int (*)(VADisplay);
using PFN_vaQueryConfigProfiles =
    VAStatus (*)(VADisplay, VAProfile*, int* num_profiles);
using PFN_vaQueryConfigEntrypoints =
    VAStatus (*)(VADisplay, VAProfile, VAEntrypoint*, int* num_entrypoints);
using PFN_vaCreateConfig =
    VAStatus (*)(VADisplay, VAProfile, VAEntrypoint, void* attrib_list,
                 int num_attribs, VAConfigID* config_id);
using PFN_vaDestroyConfig = VAStatus (*)(VADisplay, VAConfigID);
using PFN_vaQueryVendorString = const char* (*)(VADisplay);

const char* CodecFamilyForProfile(VAProfile profile) {
  switch (profile) {
    case 0:   // VAProfileMPEG2Simple
    case 1:   // VAProfileMPEG2Main
      return "mpeg2video";
    case 6:   // VAProfileH264Main
    case 7:   // VAProfileH264High
    case 13:  // VAProfileH264ConstrainedBaseline
      return "h264";
    case 8:   // VAProfileVC1Simple
    case 9:   // VAProfileVC1Main
    case 10:  // VAProfileVC1Advanced
      return "vc1";
    case 17:  // VAProfileHEVCMain
    case 18:  // VAProfileHEVCMain10
      return "hevc";
    case 19:  // VAProfileVP9Profile0
    case 20:  // VAProfileVP9Profile1
    case 21:  // VAProfileVP9Profile2
    case 22:  // VAProfileVP9Profile3
      return "vp9";
    case 32:  // VAProfileAV1Profile0
    case 33:  // VAProfileAV1Profile1 (reserved/extension in newer headers)
    case 39:  // VAProfileAV1Profile2 (extension)
      return "av1";
    default:
      return nullptr;
  }
}

std::vector<std::string> OrderedCodecList(
    const std::set<std::string>& codecs) {
  static const char* kOrder[] = {"h264",     "hevc", "vp9",
                                 "av1",      "mpeg2video", "vc1"};
  std::vector<std::string> ordered;
  for (const char* family : kOrder) {
    if (codecs.count(family) > 0) {
      ordered.emplace_back(family);
    }
  }
  return ordered;
}

void ProbeVaapi(std::set<std::string>* vaapi_codecs,
                std::vector<std::string>* adapters) {
  void* va_handle = dlopen("libva.so.2", RTLD_LAZY | RTLD_LOCAL);
  if (va_handle == nullptr) {
    return;
  }
  void* va_drm_handle = dlopen("libva-drm.so.2", RTLD_LAZY | RTLD_LOCAL);
  if (va_drm_handle == nullptr) {
    dlclose(va_handle);
    return;
  }

  auto va_get_display_drm = reinterpret_cast<PFN_vaGetDisplayDRM>(
      dlsym(va_drm_handle, "vaGetDisplayDRM"));
  auto va_initialize = reinterpret_cast<PFN_vaInitialize>(
      dlsym(va_handle, "vaInitialize"));
  auto va_terminate = reinterpret_cast<PFN_vaTerminate>(
      dlsym(va_handle, "vaTerminate"));
  auto va_max_num_profiles = reinterpret_cast<PFN_vaMaxNumProfiles>(
      dlsym(va_handle, "vaMaxNumProfiles"));
  auto va_max_num_entrypoints = reinterpret_cast<PFN_vaMaxNumEntrypoints>(
      dlsym(va_handle, "vaMaxNumEntrypoints"));
  auto va_query_config_profiles = reinterpret_cast<PFN_vaQueryConfigProfiles>(
      dlsym(va_handle, "vaQueryConfigProfiles"));
  auto va_query_config_entrypoints =
      reinterpret_cast<PFN_vaQueryConfigEntrypoints>(
          dlsym(va_handle, "vaQueryConfigEntrypoints"));
  auto va_create_config = reinterpret_cast<PFN_vaCreateConfig>(
      dlsym(va_handle, "vaCreateConfig"));
  auto va_destroy_config = reinterpret_cast<PFN_vaDestroyConfig>(
      dlsym(va_handle, "vaDestroyConfig"));
  auto va_query_vendor_string = reinterpret_cast<PFN_vaQueryVendorString>(
      dlsym(va_handle, "vaQueryVendorString"));

  const bool symbols_ok =
      va_get_display_drm != nullptr && va_initialize != nullptr &&
      va_terminate != nullptr && va_max_num_profiles != nullptr &&
      va_max_num_entrypoints != nullptr && va_query_config_profiles != nullptr &&
      va_query_config_entrypoints != nullptr && va_create_config != nullptr &&
      va_destroy_config != nullptr;

  if (symbols_ok) {
    glob_t glob_result{};
    if (glob("/dev/dri/renderD*", 0, nullptr, &glob_result) == 0) {
      for (size_t i = 0; i < glob_result.gl_pathc; ++i) {
        const char* path = glob_result.gl_pathv[i];
        const int fd = open(path, O_RDWR | O_CLOEXEC);
        if (fd < 0) {
          // Permission denied or busy node: keep probing the remaining GPUs.
          continue;
        }

        VADisplay display = va_get_display_drm(fd);
        if (display == nullptr) {
          close(fd);
          continue;
        }

        int major_version = 0;
        int minor_version = 0;
        if (va_initialize(display, &major_version, &minor_version) !=
            kVAStatusSuccess) {
          // Driverless or unsupported render node (e.g. simpledrm / virtio
          // without a VA driver): vaTerminate is still safe after failed init
          // only when a display was returned, but libva documents terminate
          // for initialized displays, so just close the fd here.
          close(fd);
          continue;
        }

        if (va_query_vendor_string != nullptr) {
          const char* vendor = va_query_vendor_string(display);
          if (vendor != nullptr && vendor[0] != '\0') {
            adapters->emplace_back(std::string(path) + ": " + vendor);
          } else {
            adapters->emplace_back(path);
          }
        } else {
          adapters->emplace_back(path);
        }

        int max_profiles = va_max_num_profiles(display);
        if (max_profiles <= 0) {
          max_profiles = 64;
        }
        max_profiles = std::min(max_profiles, 256);
        std::vector<VAProfile> profiles(static_cast<size_t>(max_profiles));
        int num_profiles = max_profiles;
        if (va_query_config_profiles(display, profiles.data(), &num_profiles) ==
                kVAStatusSuccess &&
            num_profiles > 0) {
          num_profiles = std::min(num_profiles, max_profiles);

          int max_entrypoints = va_max_num_entrypoints(display);
          if (max_entrypoints <= 0) {
            max_entrypoints = 32;
          }
          max_entrypoints = std::min(max_entrypoints, 128);
          std::vector<VAEntrypoint> entrypoints(
              static_cast<size_t>(max_entrypoints));

          std::set<std::string> node_codecs;
          for (int p = 0; p < num_profiles; ++p) {
            const char* family = CodecFamilyForProfile(profiles[p]);
            if (family == nullptr || node_codecs.count(family) > 0) {
              continue;
            }
            int num_entrypoints = max_entrypoints;
            if (va_query_config_entrypoints(display, profiles[p],
                                            entrypoints.data(),
                                            &num_entrypoints) !=
                kVAStatusSuccess) {
              continue;
            }
            if (num_entrypoints <= 0) {
              continue;
            }
            num_entrypoints = std::min(num_entrypoints, max_entrypoints);

            bool has_vld = false;
            for (int e = 0; e < num_entrypoints; ++e) {
              if (entrypoints[e] == kVAEntrypointVLD) {
                has_vld = true;
                break;
              }
            }
            if (!has_vld) {
              continue;
            }

            // Confirm a real VLD decode config can be created (filters out
            // profiles advertised in the table but rejected by the driver).
            VAConfigID config_id = 0;
            if (va_create_config(display, profiles[p], kVAEntrypointVLD,
                                 nullptr, 0, &config_id) ==
                kVAStatusSuccess) {
              node_codecs.insert(family);
              va_destroy_config(display, config_id);
            }
          }

          // Union across render nodes so multi-GPU machines do not lose
          // codecs present on only one of the adapters.
          vaapi_codecs->insert(node_codecs.begin(), node_codecs.end());
        }

        va_terminate(display);
        close(fd);
      }
    }
    globfree(&glob_result);
  }

  dlclose(va_drm_handle);
  dlclose(va_handle);
}

void ProbeNvidiaRuntimes(bool* cuda_driver_initialized,
                         bool* nvcuvid_available,
                         bool* nvdec_supported,
                         bool* vdpau_supported) {
  *cuda_driver_initialized = false;
  *nvcuvid_available = false;
  *nvdec_supported = false;
  *vdpau_supported = false;

  using PFN_cuInit = int (*)(unsigned int);
  using PFN_cuDeviceGetCount = int (*)(int*);

  void* libcuda = dlopen("libcuda.so.1", RTLD_LAZY | RTLD_LOCAL);
  if (libcuda != nullptr) {
    auto cu_init =
        reinterpret_cast<PFN_cuInit>(dlsym(libcuda, "cuInit"));
    if (cu_init != nullptr && cu_init(0) == 0) {
      bool has_device = true;
      auto cu_device_get_count =
          reinterpret_cast<PFN_cuDeviceGetCount>(
              dlsym(libcuda, "cuDeviceGetCount"));
      if (cu_device_get_count != nullptr) {
        int device_count = 0;
        if (cu_device_get_count(&device_count) == 0) {
          has_device = device_count > 0;
        }
      }
      *cuda_driver_initialized = has_device;
    }
    dlclose(libcuda);
  }

  void* nvcuvid =
      dlopen("libnvcuvid.so.1", RTLD_LAZY | RTLD_LOCAL);
  if (nvcuvid == nullptr) {
    nvcuvid = dlopen("libnvcuvid.so", RTLD_LAZY | RTLD_LOCAL);
  }
  if (nvcuvid != nullptr) {
    *nvcuvid_available = true;
    dlclose(nvcuvid);
  }

  *nvdec_supported = *cuda_driver_initialized && *nvcuvid_available;

  // Report VDPAU only when the NVIDIA proprietary VDPAU backend is loadable;
  // generic libvdpau.so.1 alone only dispatches backends and is not proof of
  // a working hardware VDPAU decoder.
  void* vdpau_nvidia =
      dlopen("libvdpau_nvidia.so.1", RTLD_LAZY | RTLD_LOCAL);
  if (vdpau_nvidia == nullptr) {
    vdpau_nvidia = dlopen("libvdpau_nvidia.so", RTLD_LAZY | RTLD_LOCAL);
  }
  if (vdpau_nvidia != nullptr) {
    *vdpau_supported = true;
    dlclose(vdpau_nvidia);
  }
}

}  // namespace

HwdecCapabilitySnapshot ProbeHwdecCapabilities() {
  HwdecCapabilitySnapshot snapshot;

  std::set<std::string> vaapi_codecs;
  ProbeVaapi(&vaapi_codecs, &snapshot.adapters);
  if (!vaapi_codecs.empty()) {
    snapshot.apis.push_back({"vaapi", OrderedCodecList(vaapi_codecs)});
  }

  bool nvdec_supported = false;
  bool vdpau_supported = false;
  ProbeNvidiaRuntimes(&snapshot.cuda_driver_initialized,
                      &snapshot.nvcuvid_available, &nvdec_supported,
                      &vdpau_supported);

  if (vdpau_supported) {
    // Conservative NVIDIA VDPAU baseline; VP9 support varies across cards.
    snapshot.apis.push_back(
        {"vdpau", {"h264", "hevc", "mpeg2video", "vc1"}});
  }

  if (nvdec_supported) {
    // Conservative NVDEC baseline without calling the version-fragile
    // cuvidGetDecoderCaps ABI or claiming AV1 before checking compute
    // capability / driver decode caps (CC >= 8.6 for NVDEC AV1). Order matches
    // the canonical codec family order.
    snapshot.apis.push_back(
        {"nvdec", {"h264", "hevc", "vp9", "mpeg2video", "vc1"}});
  }

  return snapshot;
}

}  // namespace hwdec_capability
