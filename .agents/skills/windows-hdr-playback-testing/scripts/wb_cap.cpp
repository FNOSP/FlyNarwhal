#define NOMINMAX
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <dxgi1_2.h>
#include <dxgi1_5.h>
#include <wrl/client.h>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>

using Microsoft::WRL::ComPtr;

static const char* kVS = "void VSMain(uint id: SV_VertexID, out float4 pos: SV_POSITION, out float2 uv: TEXCOORD0) { float2 p = float2((id<<1)&2, id&2); pos = float4(p.x*2-1, 1-p.y*2, 0, 1); uv = p; }";
static const char* kPS = "cbuffer Cb : register(b0) { float4 g_off; }; Texture2D<float4> tex0 : register(t0); float4 PSMain(float4 pos: SV_POSITION, float2 uv: TEXCOORD0) : SV_TARGET { return tex0.Load(int3(int2(pos.xy) + int2(g_off.xy), 0)); }";

struct SampleReq { std::string name; int cx, cy, half; };

int main(int argc, char** argv) {
  setvbuf(stdout, nullptr, _IONBF, 0);
  SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
  if (argc < 8) { printf("usage: wb_cap outPrefix anchorX anchorY cropX cropY cropW cropH [name:x:y:h ...]\n"); return 1; }
  std::string outPrefix = argv[1];
  int anchorX = atoi(argv[2]), anchorY = atoi(argv[3]);
  int cropX = atoi(argv[4]), cropY = atoi(argv[5]), cropW = atoi(argv[6]), cropH = atoi(argv[7]);
  std::vector<SampleReq> reqs;
  for (int i = 8; i < argc; ++i) {
    std::string s = argv[i];
    std::vector<std::string> parts; size_t pos = 0;
    while (true) { size_t c = s.find(':', pos); if (c == std::string::npos) { parts.push_back(s.substr(pos)); break; } parts.push_back(s.substr(pos, c - pos)); pos = c + 1; }
    if (parts.size() == 4) reqs.push_back({parts[0], atoi(parts[1].c_str()), atoi(parts[2].c_str()), atoi(parts[3].c_str())});
  }
  POINT loc{anchorX, anchorY};
  ComPtr<IDXGIFactory1> fac1;
  CreateDXGIFactory1(IID_PPV_ARGS(&fac1));
  ComPtr<IDXGIAdapter1> targetAdapter;
  ComPtr<IDXGIOutput> foundOut;
  double bestDist = 1e30;
  for (UINT ai = 0; ; ++ai) {
    ComPtr<IDXGIAdapter1> ad;
    if (fac1->EnumAdapters1(ai, &ad) != S_OK) break;
    for (UINT oi = 0; ; ++oi) {
      ComPtr<IDXGIOutput> o;
      if (ad->EnumOutputs(oi, &o) != S_OK) break;
      DXGI_OUTPUT_DESC d{}; o->GetDesc(&d);
      RECT r = d.DesktopCoordinates;
      bool inside = (anchorX >= r.left && anchorX < r.right && anchorY >= r.top && anchorY < r.bottom);
      double cx = (r.left + r.right)*0.5, cy = (r.top + r.bottom)*0.5;
      double dist = (anchorX-cx)*(anchorX-cx) + (anchorY-cy)*(anchorY-cy);
      if (inside) dist = -1e12 + (r.right-r.left);
      if (dist < bestDist) {
        bestDist = dist;
        targetAdapter = ad;
        foundOut = o;
      }
    }
  }
  if (!targetAdapter || !foundOut) { printf("No adapter/output found\n"); return 3; }

  ComPtr<ID3D11Device> device;
  ComPtr<ID3D11DeviceContext> ctx;
  D3D_FEATURE_LEVEL fl;
  HRESULT hr = D3D11CreateDevice(targetAdapter.Get(), D3D_DRIVER_TYPE_UNKNOWN, nullptr,
                                 D3D11_CREATE_DEVICE_BGRA_SUPPORT, nullptr, 0,
                                 D3D11_SDK_VERSION, &device, &fl, &ctx);
  if (FAILED(hr)) { printf("D3D11CreateDevice failed 0x%lx\n", hr); return 2; }

  ComPtr<IDXGIOutput1> out1;
  foundOut->QueryInterface(IID_PPV_ARGS(&out1));
  DXGI_OUTPUT_DESC od{}; foundOut->GetDesc(&od);

  ComPtr<IDXGIOutputDuplication> dupl;
  bool usedDup1 = false;
  ComPtr<IDXGIOutput5> out5;
  if (SUCCEEDED(foundOut->QueryInterface(IID_PPV_ARGS(&out5))) && out5) {
    DXGI_FORMAT fmts[1] = { DXGI_FORMAT_R16G16B16A16_FLOAT };
    hr = out5->DuplicateOutput1(device.Get(), 0, 1, fmts, &dupl);
    if (SUCCEEDED(hr)) usedDup1 = true;
  }
  if (!dupl) {
    hr = out1->DuplicateOutput(device.Get(), &dupl);
    if (FAILED(hr)) { printf("DuplicateOutput failed 0x%lx\n", hr); return 4; }
  }

  ComPtr<IDXGIResource> res;
  DXGI_OUTDUPL_FRAME_INFO fi{};
  for (int k = 0; k < 2; ++k) {
    ComPtr<IDXGIResource> r;
    for (int attempt = 0; attempt < 25; ++attempt) {
      HRESULT ahr = dupl->AcquireNextFrame(1000, &fi, &r);
      if (SUCCEEDED(ahr)) break;
      if (ahr == DXGI_ERROR_ACCESS_LOST) {
        dupl.Reset();
        if (usedDup1 && out5) { DXGI_FORMAT fmts[1] = { DXGI_FORMAT_R16G16B16A16_FLOAT }; out5->DuplicateOutput1(device.Get(), 0, 1, fmts, &dupl); }
        else out1->DuplicateOutput(device.Get(), &dupl);
      }
      Sleep(30);
    }
    if (!r) { printf("Acquire failed\n"); return 5; }
    if (k == 1) res = r;
    else dupl->ReleaseFrame();
  }
  ComPtr<ID3D11Texture2D> tex;
  hr = res->QueryInterface(IID_PPV_ARGS(&tex)); printf("QITex hr=0x%lx\n", hr); if(FAILED(hr)) return 14;
  D3D11_TEXTURE2D_DESC td{}; tex->GetDesc(&td);
  int W = td.Width, H = td.Height;
  int ox = od.DesktopCoordinates.left, oy = od.DesktopCoordinates.top;

  // Full size staging copy once so we can compute arbitrary sample rects and crop freely in C++
  D3D11_TEXTURE2D_DESC rd{};
  rd.Width = W; rd.Height = H; rd.MipLevels = 1; rd.ArraySize = 1;
  rd.Format = DXGI_FORMAT_R32G32B32A32_FLOAT; rd.SampleDesc = {1, 0};
  rd.Usage = D3D11_USAGE_DEFAULT; rd.BindFlags = D3D11_BIND_RENDER_TARGET;
  ComPtr<ID3D11Texture2D> rt;
  hr = device->CreateTexture2D(&rd, nullptr, &rt); printf("Create rt hr=0x%lx\n", hr); if(FAILED(hr)) return 10;
  ComPtr<ID3D11RenderTargetView> rtv;
  hr = device->CreateRenderTargetView(rt.Get(), nullptr, &rtv); printf("Create rtv hr=0x%lx\n", hr); if(FAILED(hr)) return 11;
  rd.Usage = D3D11_USAGE_STAGING; rd.BindFlags = 0; rd.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
  ComPtr<ID3D11Texture2D> staging;
  hr = device->CreateTexture2D(&rd, nullptr, &staging); printf("Create staging hr=0x%lx\n", hr); if(FAILED(hr)) return 12;

  ComPtr<ID3DBlob> vsB, psB;
  ComPtr<ID3DBlob> e1,e2; HRESULT ch1 = D3DCompile(kVS, strlen(kVS), nullptr, nullptr, nullptr, "VSMain", "vs_4_0", 0, 0, &vsB, &e1); printf("compile VS hr=0x%lx %s\n", ch1, e1?(char*)e1->GetBufferPointer():"");
  HRESULT ch2 = D3DCompile(kPS, strlen(kPS), nullptr, nullptr, nullptr, "PSMain", "ps_4_0", 0, 0, &psB, &e2); printf("compile PS hr=0x%lx %s\n", ch2, e2?(char*)e2->GetBufferPointer():""); if(FAILED(ch1)||FAILED(ch2)) return 15;
  printf("before VS create\n"); ComPtr<ID3D11VertexShader> vs; device->CreateVertexShader(vsB->GetBufferPointer(), vsB->GetBufferSize(), nullptr, &vs);
  ComPtr<ID3D11PixelShader> ps; device->CreatePixelShader(psB->GetBufferPointer(), psB->GetBufferSize(), nullptr, &ps);
  printf("after VS/PS create\n"); ComPtr<ID3D11SamplerState> samp;
  D3D11_SAMPLER_DESC sd{}; sd.Filter = D3D11_FILTER_MIN_MAG_MIP_POINT; sd.AddressU = sd.AddressV = sd.AddressW = D3D11_TEXTURE_ADDRESS_CLAMP;
  device->CreateSamplerState(&sd, &samp);
  ComPtr<ID3D11RasterizerState> rs;
  D3D11_RASTERIZER_DESC rast{}; rast.FillMode = D3D11_FILL_SOLID; rast.CullMode = D3D11_CULL_NONE;
  device->CreateRasterizerState(&rast, &rs);

  printf("after rs create\n"); struct { float off[4]; } cbv = {{0, 0, 0, 0}};
  D3D11_BUFFER_DESC cbd{}; cbd.ByteWidth = 16; cbd.Usage = D3D11_USAGE_DEFAULT; cbd.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
  D3D11_SUBRESOURCE_DATA cbdat{}; cbdat.pSysMem = &cbv;
  ComPtr<ID3D11Buffer> cb; device->CreateBuffer(&cbd, &cbdat, &cb);

  ComPtr<ID3D11ShaderResourceView> srv;
  D3D11_SHADER_RESOURCE_VIEW_DESC srvd{}; srvd.Format = td.Format; srvd.ViewDimension = D3D11_SRV_DIMENSION_TEXTURE2D; srvd.Texture2D.MipLevels = 1;
  hr = device->CreateShaderResourceView(tex.Get(), &srvd, &srv); printf("Create srv hr=0x%lx fmt=%d W=%u H=%u\n", hr, (int)td.Format, td.Width, td.Height); if(FAILED(hr)) return 13;

  ctx->OMSetRenderTargets(1, rtv.GetAddressOf(), nullptr);
  D3D11_VIEWPORT vp{0, 0, (float)W, (float)H, 0, 1}; ctx->RSSetViewports(1, &vp);
  ctx->RSSetState(rs.Get());
  ctx->IASetInputLayout(nullptr); ctx->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
  ctx->VSSetShader(vs.Get(), nullptr, 0); ctx->PSSetShader(ps.Get(), nullptr, 0);
  ctx->PSSetConstantBuffers(0, 1, cb.GetAddressOf());
  ctx->PSSetShaderResources(0, 1, srv.GetAddressOf());
  ctx->PSSetSamplers(0, 1, samp.GetAddressOf());
  ctx->Draw(3, 0);
  ctx->CopyResource(staging.Get(), rt.Get());
  ctx->Flush();

  D3D11_MAPPED_SUBRESOURCE map{};
  hr = ctx->Map(staging.Get(), 0, D3D11_MAP_READ, 0, &map);
  if (FAILED(hr)) { printf("Map failed 0x%lx\n", hr); return 7; }
  auto readPx = [&](int px, int py, double& r, double& g, double& b) {
    r = g = b = 0;
    if (px < 0 || py < 0 || px >= W || py >= H) return;
    const float* p = reinterpret_cast<const float*>(static_cast<const uint8_t*>(map.pData) + py*map.RowPitch) + px*4;
    r = p[0]; g = p[1]; b = p[2];
  };

  // Write cropped float32 RGB (top-down) to .f32
  std::vector<float> fbuf((size_t)cropW * cropH * 3, 0);
  for (int y = 0; y < cropH; ++y) {
    for (int x = 0; x < cropW; ++x) {
      double r,g,b; readPx(cropX - ox + x, cropY - oy + y, r, g, b);
      size_t i = ((size_t)y * cropW + x) * 3;
      fbuf[i] = (float)r; fbuf[i+1] = (float)g; fbuf[i+2] = (float)b;
    }
  }
  std::ofstream bf(outPrefix + ".f32", std::ios::binary);
  bf.write((const char*)fbuf.data(), (std::streamsize)(fbuf.size()*sizeof(float)));
  bf.close();

  std::ostringstream js;
  js << "{\"origin\":[" << ox << "," << oy << "],\"width\":" << W << ",\"height\":" << H
     << ",\"crop\":[" << cropX << "," << cropY << "," << cropW << "," << cropH << "],\"format\":" << (int)td.Format << ",\"samples\":{";
  for (size_t i = 0; i < reqs.size(); ++i) {
    auto& rq = reqs[i];
    double sr=0, sg=0, sb=0, mx=0; int cnt = 0;
    for (int yy = rq.cy - rq.half; yy <= rq.cy + rq.half; ++yy) {
      for (int xx = rq.cx - rq.half; xx <= rq.cx + rq.half; ++xx) {
        double r,g,b; readPx(xx - ox, yy - oy, r, g, b);
        sr += r; sg += g; sb += b; cnt++;
        if (r+g+b > mx) mx = r+g+b;
      }
    }
    if (!cnt) cnt = 1;
    char buf[256];
    snprintf(buf, sizeof(buf), "%s\"%s\":{\"mean\":[%.6f,%.6f,%.6f],\"maxSumRGB\":%.5f}", i?",":"", rq.name.c_str(), sr/cnt, sg/cnt, sb/cnt, mx);
    js << buf;
  }
  js << "}}\n";
  std::ofstream jf(outPrefix + ".json", std::ios::binary);
  jf << js.str(); jf.close();

  ctx->Unmap(staging.Get(), 0);
  dupl->ReleaseFrame();
  fflush(stdout); printf("OK %dx%d crop %d,%d %dx%d\n", W, H, cropX, cropY, cropW, cropH);
  return 0;
}
