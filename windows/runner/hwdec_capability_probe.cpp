#include "hwdec_capability_probe.h"

#include <windows.h>

#include <d3d11.h>
#include <dxgi1_2.h>
#include <wrl/client.h>

#include <algorithm>
#include <set>

namespace hwdec_capability {
namespace {

using Microsoft::WRL::ComPtr;

// Profile GUIDs are declared locally (rather than relying on SDK-version
// specific macros in d3d11.h) and match Windows Kits um/d3d11.h.
const GUID kH264VldNoFgt = {
    0x1b81be68, 0xa0c7, 0x11d3,
    {0xb9, 0x84, 0x00, 0xc0, 0x4f, 0x2e, 0x73, 0xc5}};
const GUID kH264VldFgt = {
    0x1b81be69, 0xa0c7, 0x11d3,
    {0xb9, 0x84, 0x00, 0xc0, 0x4f, 0x2e, 0x73, 0xc5}};
const GUID kHevcVldMain = {
    0x5b11d51b, 0x2f4c, 0x4452,
    {0xbc, 0xc3, 0x09, 0xf2, 0xa1, 0x16, 0x0c, 0xc0}};
const GUID kHevcVldMain10 = {
    0x107af0e0, 0xef1a, 0x4d19,
    {0xab, 0xa8, 0x67, 0xa1, 0x63, 0x07, 0x3d, 0x13}};
const GUID kVp9VldProfile0 = {
    0x463707f8, 0xa1d0, 0x4585,
    {0x87, 0x6d, 0x83, 0xaa, 0x6d, 0x60, 0xb8, 0x9e}};
const GUID kVp9Vld10BitProfile2 = {
    0xa4c749ef, 0x6ecf, 0x48aa,
    {0x84, 0x48, 0x50, 0xa7, 0xa1, 0x16, 0x5f, 0xf7}};
const GUID kAv1VldProfile0 = {
    0xb8be4ccb, 0xcf53, 0x46ba,
    {0x8d, 0x59, 0xd6, 0xb8, 0xa6, 0xda, 0x5d, 0x2a}};
const GUID kAv1VldProfile1 = {
    0x6936ff0f, 0x45b1, 0x4163,
    {0x9c, 0xc1, 0x64, 0x6e, 0xf6, 0x94, 0x61, 0x08}};
const GUID kAv1VldProfile2 = {
    0x0c5f2aa1, 0xe541, 0x4089,
    {0xbb, 0x7b, 0x98, 0x11, 0x0a, 0x19, 0xd7, 0xc8}};
const GUID kMpeg2Vld = {
    0xee27417f, 0x5e28, 0x4e65,
    {0xbe, 0xea, 0x1d, 0x26, 0xb5, 0x08, 0xad, 0xc9}};
const GUID kVc1Vld = {
    0x1b81bea3, 0xa0c7, 0x11d3,
    {0xb9, 0x84, 0x00, 0xc0, 0x4f, 0x2e, 0x73, 0xc5}};

constexpr unsigned int kNvidiaVendorId = 0x10DE;

struct ProfileCodecEntry {
  const GUID* guid;
  const char* family;
};

const char* CodecFamilyForProfile(const GUID& profile_guid) {
  static const ProfileCodecEntry kEntries[] = {
      {&kH264VldNoFgt, "h264"},
      {&kH264VldFgt, "h264"},
      {&kHevcVldMain, "hevc"},
      {&kHevcVldMain10, "hevc"},
      {&kVp9VldProfile0, "vp9"},
      {&kVp9Vld10BitProfile2, "vp9"},
      {&kAv1VldProfile0, "av1"},
      {&kAv1VldProfile1, "av1"},
      {&kAv1VldProfile2, "av1"},
      {&kMpeg2Vld, "mpeg2video"},
      {&kVc1Vld, "vc1"},
  };
  for (const auto& entry : kEntries) {
    if (IsEqualGUID(profile_guid, *entry.guid)) {
      return entry.family;
    }
  }
  return nullptr;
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

std::string WideToUtf8(const wchar_t* wide) {
  if (wide == nullptr || wide[0] == L'\0') {
    return "";
  }
  const int size = WideCharToMultiByte(CP_UTF8, 0, wide, -1, nullptr, 0,
                                       nullptr, nullptr);
  if (size <= 1) {
    return "";
  }
  std::string result(static_cast<size_t>(size), '\0');
  WideCharToMultiByte(CP_UTF8, 0, wide, -1, result.data(), size, nullptr,
                      nullptr);
  result.resize(static_cast<size_t>(size - 1));
  return result;
}

bool IsProfileDecodable(const ComPtr<ID3D11VideoDevice>& video_device,
                        const GUID& profile_guid) {
  // 8-bit decode surfaces use NV12; 10-bit profiles (HEVC Main10, VP9 10bit,
  // AV1 10bit) report P010 (or NV12 on some drivers).
  const DXGI_FORMAT formats[] = {DXGI_FORMAT_NV12, DXGI_FORMAT_P010};
  for (const DXGI_FORMAT format : formats) {
    BOOL supported = FALSE;
    if (FAILED(video_device->CheckVideoDecoderFormat(&profile_guid, format,
                                                     &supported)) ||
        supported == FALSE) {
      continue;
    }
    D3D11_VIDEO_DECODER_DESC desc = {};
    desc.Guid = profile_guid;
    desc.SampleWidth = 1920;
    desc.SampleHeight = 1080;
    desc.OutputFormat = format;
    UINT config_count = 0;
    if (SUCCEEDED(
            video_device->GetVideoDecoderConfigCount(&desc, &config_count)) &&
        config_count > 0) {
      return true;
    }
  }
  return false;
}

std::vector<std::string> ProbeAdapterCodecFamilies(
    const ComPtr<IDXGIAdapter1>& adapter) {
  ComPtr<ID3D11Device> device;
  ComPtr<ID3D11DeviceContext> context;
  D3D_FEATURE_LEVEL feature_level = D3D_FEATURE_LEVEL_11_0;
  const D3D_FEATURE_LEVEL feature_levels[] = {
      D3D_FEATURE_LEVEL_11_1, D3D_FEATURE_LEVEL_11_0,
      D3D_FEATURE_LEVEL_10_1, D3D_FEATURE_LEVEL_10_0};

  HRESULT hr = D3D11CreateDevice(
      adapter.Get(), D3D_DRIVER_TYPE_UNKNOWN, nullptr,
      D3D11_CREATE_DEVICE_VIDEO_SUPPORT, feature_levels,
      static_cast<UINT>(ARRAYSIZE(feature_levels)), D3D11_SDK_VERSION,
      device.GetAddressOf(), &feature_level, context.GetAddressOf());
  if (FAILED(hr)) {
    hr = D3D11CreateDevice(
        adapter.Get(), D3D_DRIVER_TYPE_UNKNOWN, nullptr, 0, feature_levels,
        static_cast<UINT>(ARRAYSIZE(feature_levels)), D3D11_SDK_VERSION,
        device.GetAddressOf(), &feature_level, context.GetAddressOf());
  }
  if (FAILED(hr) || !device) {
    return {};
  }

  ComPtr<ID3D11VideoDevice> video_device;
  if (FAILED(device.As(&video_device)) || !video_device) {
    return {};
  }

  std::set<std::string> families;
  const UINT profile_count = video_device->GetVideoDecoderProfileCount();
  for (UINT i = 0; i < profile_count; ++i) {
    GUID profile_guid = {};
    if (FAILED(video_device->GetVideoDecoderProfile(i, &profile_guid))) {
      continue;
    }
    const char* family = CodecFamilyForProfile(profile_guid);
    if (family == nullptr || families.count(family) > 0) {
      continue;
    }
    if (IsProfileDecodable(video_device, profile_guid)) {
      families.insert(family);
    }
  }
  return OrderedCodecList(families);
}

HMODULE LoadSystemLibrary(const wchar_t* name) {
  HMODULE module = LoadLibraryExW(name, nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
  if (module == nullptr) {
    module = LoadLibraryW(name);
  }
  return module;
}

void ProbeCudaRuntimes(bool* cuda_driver_initialized,
                      bool* nvcuvid_available) {
  *cuda_driver_initialized = false;
  *nvcuvid_available = false;

  using CuInitFn = int(__cdecl*)(unsigned int);
  HMODULE nvcuda = LoadSystemLibrary(L"nvcuda.dll");
  if (nvcuda != nullptr) {
    auto cu_init = reinterpret_cast<CuInitFn>(
        reinterpret_cast<void*>(GetProcAddress(nvcuda, "cuInit")));
    if (cu_init != nullptr) {
      *cuda_driver_initialized = (cu_init(0) == 0);
    }
    FreeLibrary(nvcuda);
  }

  HMODULE nvcuvid = LoadSystemLibrary(L"nvcuvid.dll");
  if (nvcuvid != nullptr) {
    *nvcuvid_available = true;
    FreeLibrary(nvcuvid);
  }
}

}  // namespace

HwdecCapabilitySnapshot ProbeHwdecCapabilities() {
  HwdecCapabilitySnapshot snapshot;

  ComPtr<IDXGIFactory1> factory;
  if (FAILED(CreateDXGIFactory1(IID_PPV_ARGS(factory.GetAddressOf()))) ||
      !factory) {
    return snapshot;
  }

  for (UINT index = 0;; ++index) {
    ComPtr<IDXGIAdapter1> adapter;
    if (factory->EnumAdapters1(index, adapter.GetAddressOf()) ==
            DXGI_ERROR_NOT_FOUND ||
        !adapter) {
      break;
    }
    DXGI_ADAPTER_DESC1 desc = {};
    if (FAILED(adapter->GetDesc1(&desc))) {
      continue;
    }
    if ((desc.Flags & DXGI_ADAPTER_FLAG_SOFTWARE) != 0) {
      continue;
    }

    AdapterCapability info;
    info.name = WideToUtf8(desc.Description);
    info.vendor_id = static_cast<unsigned int>(desc.VendorId);
    info.codecs = ProbeAdapterCodecFamilies(adapter);
    snapshot.adapters.push_back(info);
  }

  // d3d11va: capabilities of the default (first non-software) hardware
  // adapter, matching DXGI / mpv default adapter ordering.
  if (!snapshot.adapters.empty() && !snapshot.adapters[0].codecs.empty()) {
    snapshot.apis.push_back(
        {"d3d11va", snapshot.adapters[0].codecs});
  }

  // NVDEC and CUDA (ffmpeg's CUDA hwaccel / NVDEC backend) decode on the
  // NVIDIA GPU's NVDEC engine. On NVIDIA GPUs, D3D11VA profiles come from the
  // exact same hardware decode engine, so the NVIDIA adapter's verified
  // D3D11VA codec set also describes NVDEC codec support without calling into
  // the version-fragile CUVIDDECODECAPS ABI.
  bool cuda_driver_initialized = false;
  bool nvcuvid_available = false;
  ProbeCudaRuntimes(&cuda_driver_initialized, &nvcuvid_available);
  snapshot.cuda_driver_initialized = cuda_driver_initialized;
  snapshot.nvcuvid_available = nvcuvid_available;

  if (cuda_driver_initialized && nvcuvid_available) {
    for (const auto& adapter : snapshot.adapters) {
      if (adapter.vendor_id == kNvidiaVendorId && !adapter.codecs.empty()) {
        snapshot.apis.push_back({"nvdec", adapter.codecs});
        snapshot.apis.push_back({"cuda", adapter.codecs});
        break;
      }
    }
  }

  return snapshot;
}

}  // namespace hwdec_capability
