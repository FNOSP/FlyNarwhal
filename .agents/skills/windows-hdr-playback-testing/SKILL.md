---
name: windows-hdr-playback-testing
description: Run and verify FlyNarwhal Windows native underlay composition (HDR/PQ brightness, tone mapping, peak luminance, rounded corners, cross-monitor drag, underlay Z-order/cutout) and cross-player HDR brightness benchmarks (vs PotPlayer on the external HDR monitor, in-app downloaded files) on the remote yoga14s Windows machine from macOS. Use for Windows HDR playback, native composition, tone-mapping/target-peak, window corner radius, cross-screen dragging, layered-video nesting, PotPlayer brightness comparison, or client video download verification tests.
metadata:
  version: "1.1.0"
  domain: windows-hdr-native-composition-testing
  scope: remote-real-device-verification
---

# Windows HDR / Native Underlay Playback Testing on yoga14s

## What This Skill Covers

Verified procedures for testing **FlyNarwhal's Windows native composition** on the real dual-monitor machine **yoga14s** (`192.168.31.210`, interactive Windows user `29385`), operated **from macOS**.

Use it when testing:

- HDR10 / PQ playback color (`target-trc`, `target-prim`, `target-peak`, `tone-mapping`, BT.2020)
- HDR brightness / overexposure / washed-out gray picture and display peak luminance adaptation
- Window rounded corners (`DWMWA_WINDOW_CORNER_PREFERENCE`) with native underlay popups
- Cross-screen dragging between SDR internal display and HDR external display (double UI / nested-layer desync, DPI changes, Z-order)

This skill focuses on **agent-executed real-machine tests with hard evidence** (VM probes + DXGI float pixel measurements + Win32 geometry). Do not hand the testing off to another agent blindly, and do not rely on DTD bridges or GDI screenshots on HDR monitors.

---

## 1. Architecture You Are Testing (Read This First)

Native underlay mode uses **three separate HWNDs**, not one embedded texture view:

1. **Root Flutter window** — class `FLUTTER_RUNNER_WIN32_WINDOW` (`WS_OVERLAPPEDWINDOW` style `0x14c70000`, `exstyle=0x100`).
2. **Flutter view child HWND** — class `FLUTTERVIEW`, child of root, fills the client area.
3. **Native video underlay popup** — class `MediaKitNativeUnderlayWindow`, a top-level `WS_POPUP` window (`style=0x94000000`, `exstyle=0x80000a0`, `HTTRANSPARENT`, `WS_EX_NOACTIVATE`), placed **directly below root in global Z-order** via `SetWindowPos(hwnd_, flutterRootHwnd_, ...)`.

Flutter punches a hole in its background using an even-odd path with `path.addRect(...)` (`NativeUnderlayBackground` in `lib/ui/features/player/widgets/native_underlay_background.dart`), revealed through `ACCENT_ENABLE_TRANSPARENTGRADIENT` (`SetWindowCompositionAttribute`) on the root HWND.

Key consequences:

- The underlay is **not a child window** of root, so it does not appear in `EnumChildWindows(root)` — find it via `EnumWindows` by PID + class `MediaKitNativeUnderlayWindow`.
- `window_manager` with `TitleBarStyle.hidden` on Windows 11 insets `WM_NCCALCSIZE` by **8 px left/right/bottom and 0 px top** (`sz->rgrc[0].right -= 8`, etc.). Therefore `GetWindowRect(root)` is ~`1164x655` while `FLUTTERVIEW`/client/underlay rect is ~`1148x646` (client origin offset `[8, 1]`). That difference is normal Win32 invisible resize borders, **not** underlay misplacement.
- `window_manager`'s `startDragging()` calls `SendMessage(WM_SYSCOMMAND, SC_MOVE | HTCAPTION, 0)` — a **Win32 modal move loop** that starves the Dart UI isolate. During modal drag, Dart VM Service probes (`ext.fly.probe`) stall or return delayed/stale responses (~6.5 s timeout), and Dart `setOverlayFrame` callbacks lag behind native window movement.
- Overlay positions in `windowsDiagnostics`:
  - `flutterViewScreenRect` = `GetWindowRect(viewHwnd_)`
  - `overlayWindowScreenRect` = `GetWindowRect(overlayHwnd)` — should equal `flutterViewScreenRect` in standard playback
  - `pixelWidth` / `pixelHeight` = actual underlay backbuffer pixel size — after the 2026-12-31 fix these equal `overlayWindowScreenRect` width/height 1:1.

---

## 2. Machine Layout, Paths and Build Rules on yoga14s

### 2.1 Monitors (Win32 physical pixels — verify each time with `desk_helper` `/wins`, do not trust Dart logs blindly)

| Monitor | Role | Physical rect | DPI / scale | HDR state | EDID MaxLuminance |
|---|---|---|---|---|---|
| `\\.\DISPLAY1` | Built-in | `[0, 0, 2880, 1800]` | DPI 144 / 1.50x | SDR (`ColorSpace=0`) | `270` (non-PQ, ignored for PQ) |
| `\\.\DISPLAY2` | External HDR | `[2880, -694, 5760, 1106]` (Y is negative!) | DPI 120 / 1.25x | PQ (`ColorSpace=12`) | `417` nits |

Important:

- Dart `[Window] Displays` logs print logical/DIP numbers (e.g. `1920x1200` or `2304x1440`, origin `1920,-463` or `2304,-555`). Never mix those with physical pixels for screenshots or sampling.
- `desk_helper.exe` is PerMonitorV2 and runs in Session 1 — its `/wins` `rect` and `/hdr` sample coordinates are physical pixels.

### 2.2 Source and binary paths (exact)

- **Correct running source copy**: `D:\work\win-native-src\client` (Flutter app, not a git repo).
- **Plugin C++ source**: `D:\work\win-native-src\media-kit\media_kit_video` (mapped in `client/pubspec_overrides.yaml`).
- **Built executable**: `D:\work\win-native-src\client\build\windows\x64\runner\Debug\FlyNarwhal.exe`.
- Plugin DLL: `...\runner\Debug\media_kit_video_plugin.dll` — **always check its `LastWriteTime` after building** to confirm your C++ change actually linked into the binary you launch.
- **Do not touch `D:\workspace\flutter\fly-narwhal-flutter`** on yoga14s — that directory is `dev-2.x` and has no Windows native composition (its exe is stale from Dec 30).

### 2.3 Building (avoid the slow `flutter clean` trap)

`D:\work\win-native-src\build_debug.bat` runs `flutter clean` every time **and** omits `--dart-define=FLY_NARWHAL_CONFIG_NAMESPACE=release` (without which a fresh build lands on `/login` because token prefs live under the `release` namespace).

For incremental C++/Dart changes use `D:\work\win-native-src\build_inc.bat` (already created on yoga14s, takes ~90 s instead of a full clean build):

```bat
cd /d D:\work\win-native-src\client
set TEMP=D:\work\temp
set TMP=D:\work\temp
set FLY_NARWHAL_ARCHIVE_CACHE=D:\.cache\fly-narwhal-archives
taskkill /F /IM FlyNarwhal.exe 2>nul
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
call D:\WorkTools\flutter-3.50.2\bin\flutter.bat build windows --debug -t lib/driver_main.dart ^
  --dart-define=NATIVE_COMPOSITION=auto ^
  --dart-define=FLY_NARWHAL_CONFIG_NAMESPACE=release ^
  "--dart-define=DRIVER_INITIAL_ROUTE=/player/local?path=..."
```

Notes:

- Use VS18 vcvars64 (`Microsoft Visual Studio\18\Community\...`) and Flutter `D:\WorkTools\flutter-3.50.2\bin\flutter.bat` (not `D:\WorkTools\flutter`).
- You **must** `taskkill /F /IM FlyNarwhal.exe` before linking, otherwise DLL link fails with `LNK1168`.
- `NATIVE_COMPOSITION` dart-define defaults to `off`; runtime `SharedPreferences` key `player_native_composition_mode` overrides build define and is read once per `Player` creation (switching mode requires recreating Player / relaunching).
- **Batch `%` expansion destroys URL-encoded `DRIVER_INITIAL_ROUTE`**: inside a `.bat` file `%3A%5C%20` is parsed as positional args `%3`, `%5`, `%20` (empty), silently stripping every backslash and colon so the route becomes `/player/local?path=C:Users...` (path invalid). In `.bat` `--dart-define=DRIVER_INITIAL_ROUTE=...` use **forward slashes and literal spaces** (`path=C:/Users/29385/Downloads/.../Peru 4K HDR 60FPS_fantav.com  - 4k.mkv`) plus `&item_guid=<item>&media_guid=<media>`, or write the batch arg with `%%` escaping. Verify `build_wrap.log` prints `BUILD_OK` and the process was fully killed before linking (`LNK1168` otherwise).
- The app initial route `/player/<media_guid>` for Peru can land on an error state (`Missing play info response` from `/play/info`). `/player/local?path=<local downloaded file>` boots straight into local playback via the normal `PlayerSessionCoordinator`.

### 2.4 Launching in interactive Session 1 (reliable non-blocking recipe)

`launch_app.bat` + `run_in_session1.ps1` (used earlier) works ONLY when PowerShell is allowed to exit while FlyNarwhal runs detached — but if `Start-Process -RedirectStandardOutput` is invoked inside a `run_ps_in_s1` script, PowerShell **holds the redirected pipe handles until FlyNarwhal exits**, so the outer wrapper never finishes and keeps an exclusive lock on `app_out.log` (subsequent launches then fail to redirect and die). Starting `FlyNarwhal.exe` directly via `subprocess.Popen` from `pythonw.exe` produced a running process with `MainWindowHandle == 0` (no GUI).

Verified reliable non-blocking launch (keeps VM URL log clean for probes):

1. Write `D:\work\win-native-src\run_fly_local.bat` (plain file redirection, NO PowerShell `Start-Process`):
   ```bat
   @echo off
   cd /d D:\work\win-native-src
   "D:\work\win-native-src\client\build\windows\x64\runner\Debug\FlyNarwhal.exe" > D:\work\win-native-src\fly_run.log 2>&1
   ```
2. From SSH, register an Interactive task whose action is `cmd.exe /c D:\work\win-native-src\run_fly_local.bat` and run it asynchronously:
   ```powershell
   Remove-Item D:\work\win-native-src\fly_run.log -Force -ErrorAction SilentlyContinue
   schtasks /create /tn WbFlyLocal /tr "cmd.exe /c D:\work\win-native-src\run_fly_local.bat" /sc once /st 23:59 /ru 29385 /it /f | Out-Null
   schtasks /run /tn WbFlyLocal | Out-Null
   ```
   `schtasks /run` returns immediately (unlike `run_ps_in_s1` waiting on `out_file` while `cmd /c` blocks until the GUI process exits — if reusing `run_ps_in_s1` for GUI apps, launch with `Start-Process -FilePath ... -WorkingDirectory ...` WITHOUT `-RedirectStandardOutput` so the child inherits no PowerShell stdout pipe).
3. Wait ~8 s and read the VM service URL from the newest line matching `http://127.0.0.1:\d+/[A-Za-z0-9_=-]+/` in `fly_run.log`. Passing `--vm-service-port=9242` did NOT reliably pin the port (it listened on a random port like `1226` or `5428`) — **never hardcode the port or assume the WS path without the token**. The WS URL is `http://.../` -> `ws://.../ws` (keep the token segment!).
4. `probe.js` `findVmUrl()` by default only reads `app_out.log` / `app_err.log` — it will NOT find URLs logged to `fly_run.log`. Either add `fly_run.log` to its log candidate list (e.g. deploy as `probe_fixed.js` and set `wb_hdr_tools.PROBE_JS = 'probe_fixed.js'`), or use bundled `ws_bridge.js` which automatically scans `fly_run.log`, `app_out.log`, `app_err.log`, `app_err2.log` sorted by file mtime and takes the last URL in the newest log.
5. Leftover background wrapper PowerShell processes holding `app_out.log` locks should be killed before relaunching; `taskkill /F /IM FlyNarwhal.exe` alone does not kill them.

---

## 3. Test Channels and When to Use Each

### Channel A: Direct VM Service probe (`probe.js`) — preferred over DTD / dart mcp-server

Never use `/tmp/formal-test/ui_ops.py` or `mcp_helper.py` (they bridge through DTD `mcp_probe`, where `mcp_daemon.js` fails with `Not connected` unless `dtd connect` + `vm_service connect` are called first). Use `D:\work\win-native-src\probe.js batch <steps.json> <out.json>` — it connects straight to the VM service WebSocket (`127.0.0.1` loopback works from SSH Session 0!).

Use `scripts/wb_hdr_tools.py` (self-contained, tested):

```python
import sys
sys.path.insert(0, '<repo>/.agents/skills/windows-hdr-playback-testing/scripts')
import wb_hdr_tools as t

d = t.wo_diag()                       # nativeOverlay diagnostics probe
props = t.mpv_props(['target-trc', 'target-prim', 'target-peak', 'tone-mapping'])
t.probe('nativeOverlay', 'setColor', {'range': 'auto', 'forceSdr': False,
                                      'sourceTransfer': 'pq', 'sourcePrimaries': 'bt.2020'})
```

`player_screen.dart` `_handleNativeOverlayProbe` commands:
`diagnostics`, `getMpvProps` (`keys`), `setMpvProps` (`props` dict of string->string), `openMedia` (`path`), `setSettings`, `setRate`, `replay`, `seek` (**`positionMs`** — passing `posMs` silently seeks to 0!), `loadDanmakuJson`, `showUi`, `fallbackToTexture`, `beginMedia`, `play`, `pause`, `frameTimings`, `windowsDiagnostics`, `setBlurPreview`, `setColor` (`range` `auto|forceSdr|preferHdr`, `forceSdr` bool, `sourceTransfer`, `sourcePrimaries`; probe auto-assigns monotonically increasing revision), `setViewport`, `pushSubtitle`, `openDetails`, `closeDetails`, `setLiquidGlass`.

Also available in `driver_main.dart`:
- `appPrefs` (`setString`/`getString`/`setBool`/`getBool`/`setDouble`/`exit`)
- `uiGeometry` (`rect` with `{'key': 'player-enter-pip'}` or `{'text': '重播'}` — returns **logical DIPs** relative to Flutter view; physical screen coords = `flutterViewScreenRect.left + r.left * backingScale`, etc.; does not deadlock on danmaku Tickers)
- `appRouter` (`go` with `{'location': ...}`)

**Critical rules for probes**:
1. After any `setMpvProps`, verify with `getMpvProps`. libplacebo caches tone mapping LUTs: setting `tone-mapping` to its current value is a no-op, and changing `target-peak` without toggling `tone-mapping` can leave stale mapping.
2. **Never use `setMpvProps` to change `target-trc` between `srgb` and `pq` directly.** Native swapchain format (`B8G8R8A8` vs `R10G10B10A2`) and colorspace stay on the old transfer, so mpv's sRGB signal gets presented on a PQ swapchain and renders at thousands of nits. Use `setColor` (which updates native `outputTransfer_`, swapchain format and mpv props coherently).
3. **Do not rely on VM probes mid-drag.** During Win32 `SC_MOVE` modal loop probes stall ~6 s or throw. Query geometry/HWND state via Win32 in Session 1 and capture via DXGI (`wb_cap`) during drag; run VM probes after drop/settle.
4. `appRouter` `go` between two `/player/<different-guid>` paths or from an error-state `/player/<guid>` may not recreate `PlayerScreen`. For a clean load, `go` to `/home`, sleep 2 s, then `go` to target. Note: library guid `d9650ff06224423289a77f532ae329de` for Peru can return `Missing play info response` from `/play/info`; the reliable direct route is `/player/local?path=<local path>`.
5. **NEVER call `ext.flutter.driver` commands (`get_text`, `waitFor`, etc.) through raw VM Service**: one timed-out `get_text` (90 s timeout) leaves Flutter's `BindingBase` service-extension serial lock held forever. Afterwards the app still renders and reports `Responding=True`, but VM WebSocket handshakes stall and VM HTTP requests connect TCP yet return 0 bytes — permanently wedging probes until the app process is restarted. `evaluate` is ALSO unavailable in `flutter build windows --debug` (`No compilation service available` — no kernel frontend server). Use `ext.fly.probe` `uiGeometry` (`{'key': ...}` or `{'text': ...}`) and `diagnostics` for UI state instead.
6. **VM Service can stop accepting new WebSocket connections late in a long session** (TCP port still `LISTENING` and `Get-Process.Responding=True`, while WS upgrade to `ws://127.0.0.1:<port>/<token>/ws` times out). Do NOT write scripts with bare `ws` open waits, un-timed `readline()` on child processes, or WebSocket `send` calls without timeouts — always wrap with hard timeouts (bundled `ws_bridge.js` enforces 10 s connect + 12 s per-call timeouts and exits on WS close). If it wedges, finish pixel-only work via Session-1 `wb_cap` + Win32 or restart the app cleanly for probe work.
7. Probe responses wrap payloads as `{"ok": true, "data": {...}}` (unwrap `['data']`, as `wb_hdr_tools.wo_diag()` and `ws_bridge.js` do; forgetting this made `positionUs` read as `null`). For many sequential `seek`+`pause` steps prefer a persistent WebSocket bridge (`scripts/ws_bridge.js`, spawned once from inside a Session-1 Python script) over `probe.js batch` per step — it removes per-call SSH/SFTP/process startup overhead and unwraps `data` consistently.
8. `probe('nativeOverlay', 'openMedia', {'path': ...})` calls `_player.open(Media(path), play: true)` directly, bypassing `PlayerSessionCoordinator`. On a broken initial route it opened a `C:` local file with `nativeFirstFrameReady=false` (pure black 0-nits underlay) and neither `_handleBack` nor `Alt+Left` could leave the route. Do not use `openMedia` to rescue a bad initial route — rebuild `DRIVER_INITIAL_ROUTE` to a valid `/player/local?path=...` route instead. Also: clicking `重播` clears the end overlay but resumes the **saved history position** (overwriting an immediate `seek`); after `replay` settles (2–3 s), issue your target `seek` + `pause` again.

### Channel B: Native Session-1 input & DXGI capture

SSH defaults to **Session 0**: no interactive desktop (`MonitorFromPoint` returns fake `WinDisc` monitor, DXGI `EnumAdapters1` outputs enumeration fails with `"No adapter/output found"` in `wb_cap`). **All GUI input (`SendInput`), `GetForegroundWindow`, and DXGI Duplication captures must run in Session 1.** TCP loopback (`127.0.0.1` VM WebSocket and `desk_helper` HTTP port 47920) IS reachable from Session-0 SSH.

Ways to run native code in Session 1:

- **`desk_helper` HTTP** (`http://127.0.0.1:47920`, persistent Session 1, PerMonitorV2):
  - `/wins?pid=<pid>&all=1` -> note the `pid` query parameter does NOT filter server-side in some builds; filter `w['pid'] == pid` in Python. Returns `hwnd`, `cls`, `rect`, `client`, `dpi`, `cp` (DWMWA_WINDOW_CORNER_PREFERENCE), `vis`, `cloaked`, `style`, `exstyle`, `mon`.
  - `/move?hwnd=<h>&x=..&y=..&w=..&ht=..` — `SetWindowPos` with exact params `x`, `y`, `w`, `ht` (verified in `desk_helper.cpp`: `ht = QInt(m, "ht")`). Pass root HWND; underlay tracks it.
  - `/mouse?cmd=move|down|up|click&x=..&y=..` — fine for single clicks; **do not** use one HTTP `/mouse` call per drag step (see pitfalls).
  - `/wbcap?a=<tilde-separated-args>` — added 2026-12-31 on yoga14s. Runs `wb_cap.exe` in Session 1 and returns `{"exit":0,"log":"... OK ..."}`. Arguments: `<outPrefix> <anchorX> <anchorY> <cropX> <cropY> <cropW> <cropH> [name:cx:cy:half ...]`, with `~` instead of spaces, URL-encoded. Writes `<outPrefix>.f32` (top-down float32 RGB scRGB) and `<outPrefix>.json` (`origin`, `width`, `height`, `crop`, `samples`).
  - `/hdr?s=name:x:y:h~...` — runs `hdr_probe2.exe` and writes `desk_hp.bmp` + `desk_hp.json`.
- **Session-1 Python via `wb_hdr_tools.run_s1_py(py_source)`** (recommended for drags and custom measurements):
  - Uploads your Python script and executes `& python.exe <path>` inside an Interactive scheduled task (`29385`, `RunLevel Highest`).
  - Writes structured results to a JSON file on `D:\work\...` and pulls it back with `wb_hdr_tools.get(...)` — do not parse console stdout text.

### Channel B-2: Persistent Session-1 HTTP Python agent (`s1_agent.py` + `hdr_compare.S1AgentClient`) — fastest for frame loops

When a test needs dozens of `wb_cap` captures + mouse/keyboard actions in tight loops, scheduled-task-per-step (`run_s1_py`) plus SFTP-pulling multi-MB `.f32` files from Mac costs **~40 s per iteration**. Also, `desk_helper` on port 47920 can die mid-session (`/wins` and `/wbcap` start returning empty). Deploy the bundled persistent Session-1 agent instead (runs in interactive user `29385`, PerMonitorV2):

```python
import sys
sys.path.insert(0, '<repo>/.agents/skills/windows-hdr-playback-testing/scripts')
import wb_hdr_tools as t
import hdr_compare as hc

client = hc.S1AgentClient()          # http://127.0.0.1:47931/exec
hc.deploy_s1_agent(client)           # uploads s1_agent.py to D:\work\alpha-spike\s1_agent.py, restarts task WbS1Agent
frame = client.cap('tag', cx, cy, cw, ch)  # runs wb_cap.exe IN Session 1, pulls Frame, deletes remote .f32/.json
```

Key facts:

- `deploy_s1_agent()` launches the full real interpreter `pythonw.exe` (`C:\Users\29385\AppData\Roaming\uv\python\cpython-3.12.12-windows-x86_64-none\pythonw.exe`) directly as `-Execute` in Task Scheduler — bare `python.exe` resolves to the broken `WindowsApps` Store execution alias (hangs forever with zero listener).
- Call `wb_cap.exe` directly as `subprocess.run([WB_CAP_EXE, outPrefix, str(anchorX), str(anchorY), str(cx), str(cy), str(cw), str(ch)])` with **7 separate argv items**. The `~`-joined single-argument syntax is ONLY for `desk_helper` HTTP `/wbcap?a=...`; passing `~` to `wb_cap.exe` gives usage error `rc=1`, and running `wb_cap.exe` in Session 0 fails with DXGI error (`rc=3`). `s1_agent.py` exposes `wbcap_s1()` already doing the right call.
- Compute correlations and row profiles **in S1 Python** and return small JSON via `_ret` — never pull every intermediate `.f32` over SFTP.
- Server-side safety built into bundled `s1_agent.py` (keep these properties if you edit it):
  - **Fresh globals dict per request** (`ns = dict(BASE_GLOBALS)`). An earlier shared-`G` version allowed one script that assigned `open = ...` to break every subsequent script.
  - **`ThreadingHTTPServer` + non-blocking `EXEC_LOCK`** with `409 S1_AGENT_BUSY` and a lock-free `GET /` health endpoint — a stuck request must never block liveness checks or subsequent requests forever.
  - `wScan = u32.MapVirtualKeyW(vk, 0)` in `key_ev`/`key_tap`/`combo` — mandatory for PotPlayer shortcuts.
  - 64-bit `u32.SendMessageW.argtypes` (`c_ssize_t` for `lParam`) so `WM_GETTEXT` buffers aren't corrupted by pointer truncation.

---

## 4. HDR Brightness Measurement Protocol (Ground Truth)

### Never use GDI `BitBlt` screenshots on the HDR monitor

`desk_helper` `/snap` uses `BitBlt(GetDC(nullptr), ..., SRCCOPY | CAPTUREBLT)`. On yoga14s's HDR external display, BitBlt captured a **vertically shifted/half-height illusion**: a 646 px tall video appeared only ~318 px tall in the bitmap while `GetWindowRect` and DXGI Duplication proved the video was full-height. BitBlt also tone-maps scRGB to 8-bit sRGB unpredictably. Use BitBlt only on SDR screens.

Also avoid judging HDR from `hdr_probe2.exe`'s `desk_hp.bmp` — its preview hardcodes `scale = 1.0/2.5` (200 nits -> pure white), blowing out all highlights above 200 nits into flat white.

### Use `wb_cap` (DXGI Desktop Duplication, `R16G16B16A16_FLOAT`)

- Captures the real composed desktop (including HDR swapchains) on the adapter that owns the target output (matched by `DesktopCoordinates`, not HMONITOR handles).
- Pixel values are **linear scRGB**: **`scRGB 1.0 = 80 nits`**; luminance `L = 0.2126R + 0.7152G + 0.0722B`, `nits = L * 80`.
- `Frame.stats_box(x, y, w, h, peak_nits=displayPeak)` returns `meanNits`, `maxNits` and `pctOverPeak` (percentage of sampled pixels above display peak).
- For visual comparison previews, render at **matched SDR white reference** with soft shoulder above reference (`save_png(..., scale_nits=156, soft=True)` or `hdr_compare.render_comparison(..., scale_nits=156)`; on SDR D1 use `scale_nits=80`).
- **Calibrate nits scale with SDR white text in the SAME capture**: on yoga14s D2 with Windows HDR on, Flutter's SDR white title-bar text measures **`3.0` scRGB = 240 nits** (verified in both scene captures). Distinguish this OS desktop SDR white from mpv's `forceSdr` reference white (`~130–156 nits`); they are different pipeline states. Always print the `scale_nits` used on comparison charts and verify SDR title text max nits in every capture (should read ~240 nits).
- **Paused top/bottom scrims do NOT reliably fade away** — and the user explicitly asked to use **middle unoccluded picture** for brightness comparisons. Don't rely on "wait 4 s for overlays to hide" when player UI is kept visible or paused: restrict measurements to the **middle band `nb=(0.08, 0.28, 0.92, 0.70)`** (normalized `[u0, v0, u1, v1]` of the video picture rect) and PROVE it is scrim-free with `hdr_compare.row_ratio_profile(fr, rectA, rectB)`: unoccluded dark rows have Fly/Pot mean ratio ≈ `1.00`, whereas scrim rows collapse sharply. Verified on Peru 16:9 video: `v=0.78` dark water ratio `1.001` (`40.84` vs `40.80` nits), bottom scrim starts at `v≈0.81` (`v=0.82` ratio `0.69`, `v=0.86` ratio `0.63`), top scrim influences rows above `v≈0.20`. A middle band `v∈[0.28, 0.70]` stays well inside clean picture for both scene types.
- Always check `wo_diag()['isPlaybackEndVisible'] == False` and visually check for dimming modals before measuring: a leftover `PlaybackEndOverlay` dims the ENTIRE picture including the middle band and silently ruins brightness readings.

### Reproducible fixed-frame protocol

1. Pause player (`probe('nativeOverlay', 'pause', {})`), wait 1 s.
2. Seek while **already paused**: `seek` with `positionMs` (e.g. `270000` for Peru sail scene). Seeking while playing and pausing after a 3 s sleep lands ~4–5 s later on a completely different scene!
3. Pause again, verify `isPlaybackEndVisible == False` (if `True`, clear `重播` first via `ensure_clean_paused_at` and seek again afterwards). Note: `positionUs` after seek/pause quantizes to ~16.7 ms mpv clock steps with a ~+7 ms offset; for cross-player same-frame comparisons a `0.1 s` position tolerance is NOT tight enough (at 23.976 fps one frame is 41.7 ms, so 0.1 s spans 2.4 frames) — verify frame identity with `block_mean_pearson` (§6.4).
4. Move mouse away (e.g. `(50, 900)` on D1), `bring` root window, wait 3.5–4 s so transient overlays settle. **Do not assume paused top/bottom scrims are gone**: restrict measurements to the middle unoccluded band `nb=(0.08, 0.28, 0.92, 0.70)` and verify it via `row_ratio_profile`.
5. Measure the same relative `contentRect` boxes across variants; verify `pixelWidth/pixelHeight` and `flutterViewScreenRect` and `overlayWindowScreenRect` all match.

### Verified baseline numbers on yoga14s D2 (`Peru` at `270.003 s`, EDID peak `417` nits)

Before fix (PQ `tone-mapping=clip`, hardcoded in `ApplyColorOnMainThread`, HDR10 metadata advertising source `max-luma=1000`/`max-cll=1100` while mpv output capped at 417):
- Sky box mean **396.0 nits**, max **539.8 nits**, **51.5% pixels > 417 nits** -> flat blown-out white sky, bleached sail ("发灰且过曝").

After fix (`tone-mapping=bt.2390` for PQ + HDR10 swapchain metadata capped to mapped display peak + `SetColorSpace1`/`SetHDRMetaData` only on change):
- Sky box mean **~217.6 nits**, max **~329.7 nits**, **0% pixels > 417 nits**; rock midtones unchanged (~32.9 nits vs 32.5). Sky gradient and sail detail restored, no clipping above panel peak.
- `target-peak` stays dynamic from EDID (`min`/`GetDesc1().MaxLuminance` via `QueryDisplayCapability`): policy unit check confirmed `270 -> "270"`, `417 -> "417"`, `600 -> "600"`, `1000 -> "1000"`, `0 -> "auto"`; non-HDR D1 falls back to `srgb`/`bt.709`/`target-peak=auto`/`tone-mapping=auto`. Render loop also refreshes `target-peak` when `peakNits` changes (not only when `hmon` or `ColorSpace` enum changes).

---

## 5. Regression Checklists for the Three Target Bugs

### 5.1 HDR gray / overexposure & non-hardcoded peak

- Check `getMpvProps` and `wo_diag()` on D2 PQ:
  - `target-trc == 'pq'`, `target-prim == 'bt.2020'`, `tone-mapping == 'bt.2390'` (or intended roll-off, **not `clip`**), `target-peak == str(int(round(monitorMaxLum)))`.
  - `status.surfaceFormat == 'R10G10B10A2'`, `appliedColorSpace == 12`, `hdrMetaSetHr == 0`, `setColorSpaceHr == 0`.
- Switch window to D1 (`/move`): must fall back to `srgb`, `target-peak == 'auto'`, `displayColorSpace == 0` (non-PQ monitor not forced into PQ). Move back to D2: must return to `pq` with `bt.2390` and EDID `target-peak`.
- Roundtrip `setColor` `forceSdr` <-> `auto` at least twice: `tone-mapping` must stay `bt.2390` on PQ return and measured sky stats must be repeatable (`pq1 == pq2` to the decimal in fixed paused frame).

### 5.2 Window square corners

- Never trust `DWMWA_WINDOW_CORNER_PREFERENCE` (`cp` in `/wins`, attribute **33**) alone — inspect actual pixels of all 4 corners from the `wb_cap` float32 capture around `(L, T)`, `(R, T)`, `(L, B)`, `(R, B)` of `GetWindowRect(root)` and compare with adjacent wallpaper.
- Expected: `cp == 2` (`DWMWCP_ROUND`) on both root and underlay after native transparent presentation activates (immediately after boot before first frame accent may read `cp=0`; after `nativeReady` + accent active it should be pinned to 2 and restored to original on native presentation teardown).
- Check `clientOffsetFromWindow` (`ClientToScreen` minus `GetWindowRect` origin):
  - normal windowed `[8, 1]`; pseudo-fullscreen `[0, 0]` filling monitor; maximized `[9, 9]`.
  - Test: windowed on D2 -> maximize -> restore -> cross-DPI drag D1<->D2 -> pseudo-fullscreen enter/exit (via clicking fullscreen button found via `uiGeometry` key `player-enter-pip` + offset `(6+15)` logical px to its right, not keyboard `F` unless window has OS focus — keyboard `SendInput` goes to whichever HWND has focus, which is often a background console window!).

### 5.3 Cross-screen "double-layer nested player UI"

- Use **one Session-1 Python process doing ctypes `SendInput` directly** with `SetProcessDpiAwarenessContext(-4)` (PerMonitorV2) called at process start. Use `S1_DRAG_RUNNER_PY` from `wb_hdr_tools.py` as the base.
- Always verify `WindowFromPoint(gx, gy)` -> `GetAncestor(..., GA_ROOT)` belongs to your app's PID before mouse-down (otherwise another overlapping app receives your drag!). Grab title bar at `(rootLeft + 250, rootTop + 22)` physical px (between back button and centered title, inside `topBarDragHeight` ~63 px at 1.5x).
- Typical sequence: 40 steps at 20–30 ms per step (real ~1 s human drag), then hold mouse button down without moving or release at target on the other monitor. Capture mid-drag on **both** D1 and D2 sides when straddling (run `wb_cap.exe` directly via `subprocess.run` inside your Session-1 Python script — this bypasses `desk_helper`'s single-threaded HTTP lock).
- Acceptance criteria:
  - Mid-drag images show one coherent picture + UI with no inner smaller/blurred player rectangle nested next to the native underlay picture.
  - After drop/settle (2 s): `nativeOverlayActive=True`, `activeHost='native'`, `textureFallback=False`, `status.state='nativeReady'`, `pixelWidth/Height == overlayWindowScreenRect == flutterViewScreenRect`, `cp_root == cp_ov == 2`.
  - Test both paused and actively **playing** video, and 4+ rapid back-and-forth cycles.

---

## 6. Cross-Player HDR Brightness Benchmark (FlyNarwhal vs PotPlayer on D2) & Client-Downloaded Files

End-to-end procedure verified on 2026-12-31 comparing FlyNarwhal native `gpu-next` PQ output against local PotPlayer rendering the **same locally downloaded HDR sample** on external 417-nit HDR monitor D2.

### 6.1 Obtaining the local file through FlyNarwhal's own Download UI (not manual copy)

- Sample item in library 「示例视频」: `Peru 4K HDR 60FPS_fantav.com .mkv`, item guid `83a23cbc952945aaa4a4c62fe9ca12c3`, `media_guid` `d9650ff06224423289a77f532ae329de` (`parent_guid` `fv_b3f70d2b1542486ebec27de10c14d0a0`).
- UI flow:
  1. Navigate to detail route `/movie/83a23cbc952945aaa4a4c62fe9ca12c3` (via `appRouter` `go`).
  2. Locate download button via `uiGeometry` `rect` with `{'key': 'movie-detail-download'}` (logical DIPs -> physical px via `flutterViewScreenRect` + `backingScale`), click with real mouse in Session 1.
  3. In the `下载视频` dialog (`video_download_dialog.dart`), select `原画` (`4k · 原画`) and default save directory (input key `inputKey` `video-download-path`); click start button key `video-download-start` (and `video-download-agree` if a consent prompt appears).
- Download lifecycle (`lib/providers/video_downloads.dart`): writes into a staging `.video-*` directory as `download.part`, then `_publish` renames it to its final filename and marks `VideoStatus.completed`, removing staging. Do NOT judge completion by watching `.part` or assume a fixed filename — `_publish` uses the item title verbatim.
- **Filename spacing trap**: the published file for this sample is:
  `C:\Users\29385\Downloads\Peru 4K HDR 60FPS_fantav.com\Peru 4K HDR 60FPS_fantav.com  - 4k.mkv`
  Notice **TWO spaces between `com` and `-`**, and ONE space between `Peru` and `4K`, and a trailing `.com` in the parent folder name. Hand-typing a single space produces `FileNotFoundException`. Always enumerate `Get-ChildItem` to get `FullName` / `Length` programmatically.
- Completion proof: poll file `Length` and `LastWriteTime` 5 times (~10 s apart) until unchanged; file size should be `1,269,455,069` bytes (`1.18 GiB`), accompanied by `poster.webp`; confirm in FlyNarwhal 下载任务 → 已下载 tab (`4k · 1.18 GB`). Keep this file when cleaning temporary test artifacts.

### 6.2 PotPlayer HDR setup on D2 and what to expect from its renderer

- Launch local PotPlayer (`PotPlayer64.exe`, verified version `261021 (1.7.23172)`) opening the exact downloaded path; it opens on D1 by default — move it to D2 with `SetWindowPos` (`x >= 2880`). `Escape` inside PotPlayer **minimizes the main window** — recover with `ShowWindow(hwnd, 9)` (SW_RESTORE).
- Confirm it is really outputting HDR (not tone-mapped to SDR): click PotPlayer title bar with real mouse to focus, tap `Tab` via `key_tap` (scan-code enabled), and verify OSD shows:
  `内置 FFmpeg 解码器 (hevc)`、`Built-in Direct3D11 Video Renderer`、`输出: Direct P010`、`P010 (Input) -> RGB10A2 -> BGRA`，and the yellow **`HDR` badge at bottom-left is lit**.
  **Press `Tab` once more to turn OSD OFF before measuring** (otherwise OSD text overlays the upper video area).
- Verified behavior of PotPlayer's default built-in D3D11 renderer vs FlyNarwhal (`target-peak=417`, `tone-mapping=bt.2390`):
  - Dark regions and normal midtones match closely (dark water `40.84` vs `40.80` nits; dark slope `5.75` vs `6.27` nits; stone arch midtones `20.75` vs `18.98` nits).
  - **PotPlayer rolls highlights off aggressively below SDR white (240 nits)**: sail/sky p95 `120–152 nits`, peak `159–184 nits`, making white sails look dull gray. FlyNarwhal retains HDR highlights (p95 `183–273 nits`, peak `284–385 nits`) with 0% pixels above the 417-nit panel peak.
  - Therefore **never judge brightness only by whole-band mean**: report midtones/darks (`p50`/`p75` or midtone sub-boxes) separately from highlight roll-off (`p95`/`p99`/`max` and highlight sub-boxes).

### 6.3 Locking PotPlayer to an exact frame (keyboard & dialog reliability rules)

All PotPlayer UI operations must run inside **one Session-1 process** (`S1AgentClient.run`), using `POTPLAYER_S1_HELPERS_PY` from `hdr_compare.py`:

1. **Always send hardware scan codes**: pure `VK`-only `SendInput` keystrokes were silently ignored by PotPlayer (`G`, `Tab`, `F`, `D`). Use `s1_agent`'s `key_tap`/`tap_scan` which sets `wScan = MapVirtualKeyW(vk, 0)` (with `wVk` also set).
2. **Focus via real mouse click on title bar**: `SetForegroundWindow` from background `pythonw.exe` often fails due to Windows foreground lock. Call `pot_focus(hwnd)` (real `click` on `y = top + 14`, away from video center and buttons; clicking the video toggles pause!) and check `GetForegroundWindow() == hwnd`.
3. **`G` opens `直接输入移动位置`; `Ctrl+G` opens `连续截取画面` (continuous screenshots) — never press `Ctrl+G`.**
4. **Read exact time via `WM_GETTEXT` on the `Edit` child control** (`pot_g_read_time`). It returns exact timestamps like `00:04:28.244` and tells you the exact current frame — far more reliable than OCR or estimating frame counts. Always declare `u32.SendMessageW.argtypes` with 64-bit `c_ssize_t` LPARAM.
5. **Use real mouse clicks inside `G`, never `WM_SETTEXT`/`BM_CLICK`** (unreliable on PotPlayer's custom dialog). `pot_g_jump(hwnd, 'HH:MM:SS.mmm')` clicks the actual `Edit` rect, `Ctrl+A`, pastes via clipboard, clicks `定位` (or geometric fallback `x = dlg.left + 0.84*w, y = editCenterY`), then clicks `关闭` (geometric fallback `x = dlg.left + 0.50*w, y = dlg.bottom - 25`) — **never `Escape`** (minimizes main window).
6. **Verify PotPlayer is actually paused**: read `G` time twice 0.8 s apart and require `t1 == t2` (`pot_g_jump` does this check). A seek while playing advances continuously and ruins frame stepping.
7. `F` (next frame) and `D` (previous frame) **drop keystrokes under 4K HEVC decode load** — pressing `D` 22 times can advance fewer than 22 frames, and stepping backward across a hard cut jumps to an unrelated shot. If you use `F`/`D`, verify a pixel-diff change after EVERY single press (with retries) and count only confirmed frame changes. Prefer `G` + FlyNarwhal `seek` alignment.

### 6.4 Same-frame alignment and matching metric (the non-obvious math)

- **The `Peru 4K HDR 60FPS` file's video stream is actually 23.976 fps (~41.73 ms/frame)** — e.g. PotPlayer `G` showed frame 6431 at `00:04:28.244`! Do NOT trust `60FPS` in the filename. Check `mpv_props(['container-fps', 'estimated-vf-fps'])` or PotPlayer `G` first. FlyNarwhal's `positionUs` after `seek`+`pause` snaps to its mpv display clock in **~16.67 ms steps with a ~+7 ms offset** from the requested `positionMs`.
- **Alignment workflow**:
  1. Arrange windows on D2 so their video rects DO NOT overlap — e.g. FlyNarwhal root at `[2884, -180, 4330, 633]` (video `fly_vid ≈ (2892, -179, 1430, 804)`) and PotPlayer root at `[4340, -640, 5730, 220]` (video `pot_vid ≈ (4344, -507, 985, 554)`). Determine exact video rects from fresh captures, never blindly hardcode across runs.
  2. Lock PotPlayer at an exact time via `pot_g_jump(hwnd, t_str)` and verify `paused == True` (close OSD via `Tab` beforehand). Read the exact timestamp back with `pot_g_read_time`.
  3. Seek FlyNarwhal via `ws_bridge.js` / `make_bridge_runner(targets, fly_vid=..., pot_vid=...)` with `pause` while paused, moving mouse off the picture afterwards.
  4. Capture both windows **in one `wb_cap` frame** (e.g. combined crop `box = (2880, -530, 2480, 1170)` covers both video rects simultaneously — eliminates DWM composition time differences between separate grabs).
- **Matching metric**:
  - Point-sampled linear Pearson correlation on this HDR film-grain footage **saturates around ~0.975 even when the exact frame is displayed** (different window resolutions -> different resampling phase on grain; plus nonlinear highlight compression on white sails penalizes linear correlation). Single-pixel or 24×24 patch matching is also dominated by grain noise. Spearman rank on point samples also suffers grain reordering.
  - Use **`hdr_compare.block_mean_pearson(fr_a, rect_a, fr_b, rect_b, nb=(0.12,0.28,0.88,0.70), ni=40, nj=25)`** (averaging hundreds of pixels per block). Verified on the exact same frame: **`blockPearson = 0.99594`**, compared with point-sampled Pearson `0.975` on the same capture. Also cross-check:
    - visual feature positions (sail edges, rigging lines, rock contours must coincide in rendered comparison panels);
    - dark-row luminance ratio ≈ `1.0` (`row_ratio_profile`);
    - beware fast pan/zoom shots: in the Peru sail shot the camera pans fast, so a 0.5–1 s offset drives correlation down to ~0 or negative — always align by time/block-mean correlation, never eyeball a camera pan.

### 6.5 Verified baseline numbers (same-frame, scrim-free mid-band `u∈[0.08,0.92], v∈[0.28,0.70]`, SDR white = 240 nits)

Use as sanity reference when re-running after color-pipeline changes (`Peru` local file, D2 417-nit panel, FlyNarwhal `gpu-next` `target-peak=417` `bt.2390`):

| Scene & alignment | Region | FlyNarwhal mean | PotPlayer mean | Mean diff | p95 (Fly / Pot) | Peak (Fly / Pot) |
|---|---|---|---|---|---|---|
| Scene 1 stone arch (~04:30, point Pearson 0.9912) | Middle band | 40.52 nits | 30.42 nits | Fly +33.2% | 183.2 / 119.5 nits | 284.1 / 158.6 nits |
| Scene 1 | Sky/cloud highlights | 162.63 nits | 109.07 nits | Fly +49.1% | 233.4 / 140.3 nits | 284.1 / 158.6 nits |
| Scene 1 | Stone midtones / dark slope | 20.75 / 5.75 nits | 18.98 / 6.27 nits | ~equal | — | — |
| Scene 2 white sail (`00:04:28.244`, block Pearson 0.9959) | Middle band | 69.26 nits | 46.53 nits | Fly +48.9% | 273.4 / 152.0 nits | 385.4 / 183.9 nits |
| Scene 2 | Sail region | 70.26 nits | 47.80 nits | Fly +47.0% | 274.3 / 152.2 nits | 341.3 / 181.5 nits |

Both scenes had 0% pixels above 417 nits in FlyNarwhal (Scene 2 max 385.4 nits, Scene 1 max 284.1 nits).

---

## 7. Pitfall Catalog (All Verified the Hard Way)

1. **Session 0 vs Session 1**: SSH runs in Session 0 (`WinDisc` fake monitor, DXGI Duplication fails). VM WebSocket and `desk_helper` HTTP work over `127.0.0.1` from SSH; `wb_cap` and `SendInput` must run in Session 1.
2. **PowerShell over SSH encoding & CLIXML**: inline `-Command` mangles `$variables` and Chinese GBK characters; add `[Console]::OutputEncoding=[Text.Encoding]::UTF8` or use `-EncodedCommand` with UTF-16LE base64. Write JSON results to files and SFTP them back — never parse PowerShell stdout for JSON (`#< CLIXML` / `<Objs>` wrappers and progress records pollute it).
3. **PowerShell stderr from native python**: `& python ... 2>&1` wraps Python tracebacks in `NativeCommandError` text. Write JSON output to a file inside Python instead of parsing console text.
4. **SFTP helper false-negative exit code**: `/Users/jankinwu/.claude/scripts/sftp-put.js` and `sftp-get.js` sometimes print `uploaded ...` / `downloaded ...` and **then exit with code 2 and `read ECONNRESET` during SSH teardown**. `wb_hdr_tools.py` handles this by accepting the success marker when stderr is only teardown `ECONNRESET`. Transient SSH handshakes can also reset — `_node_script` retries up to 3 times.
5. **C# P/Invoke `GetClassNameW` missing `CharSet.Unicode`**: default DllImport CharSet is ANSI, so `"FLUTTER_RUNNER_WIN32_WINDOW"` reads back as `"F"` — every `StartsWith("FLUTTER_")` filter silently finds nothing. Prefer Python `ctypes.create_unicode_buffer` (or specify `CharSet=CharSet.Unicode` in C#). Also in Python `ctypes` use `ctypes.c_int`, not `wintypes.c_int` (AttributeError).
6. **Scheduled task `python.exe` alias & command length limits**: bare `python.exe` resolves to the broken `WindowsApps` Store alias (hangs forever, listens on nothing even when passed as `-Execute` to Task Scheduler). Use full path to the real interpreter `C:\Users\29385\AppData\Roaming\uv\python\cpython-3.12.12-windows-x86_64-none\pythonw.exe` for persistent background HTTP servers, or `-Execute 'powershell.exe'` with a wrapper `.ps1` calling `& <full-python-path> script.py` for one-shot scripts. `run_ps_in_s1` writes `.ps1` files as **UTF-8 with BOM (`utf-8-sig`)** so PowerShell 5.1 parses Chinese correctly. Also keep inline command strings passed through `ps()` / `Invoke-RestMethod` small — over ~1800 chars risks Windows command-line limits (`Unable to exec`); SFTP the script body and `curl.exe --data-binary '@file'` for larger payloads.
7. **Modal drag blocks Dart probes and Dart frame callbacks**: `startDragging()` -> `WM_SYSCOMMAND SC_MOVE` loop starves Dart UI isolate; `probe` calls time out (~6.5 s) and `overlayFrameDips` updates lag. Use Win32 queries + `wb_cap` DXGI captures mid-drag and probes only after settle.
8. **`desk_helper` HTTP server is single-threaded and `/drag` locks `g_inputMutex`**:
   - `/drag` with `holdMs` runs `Sleep(holdMs)` **before** writing `drag_midpoint.txt` — polling that file during the hold always finds nothing. Also calling `/hdr` from HTTP during `/drag` blocks until drag finishes.
   - Per-move HTTP `/mouse` from a loopback Python loop using `curl.exe` had coordinates land at 1.2x DPI-scaled positions and jitter (`GetCursorPos` != requested). Direct ctypes `SendInput` in one Session-1 process is exact.
9. **Overlaying apps steal clicks and `/bring` fails silently**: `desk_helper` `/bring` (`SetForegroundWindow` from background process) often fails because of Windows foreground lock (`GetForegroundWindow()` remained a `ConsoleWindowClass`). `/move` only temporarily sets `HWND_TOP`; clicking a covering app (e.g. WorkBuddy on yoga14s, Chrome, `desk_helper.exe` console window) brings that app forward over your player. Minimize overlapping windows (`ShowWindowAsync(h, 6)`) and assert `WindowFromPoint(gx,gy)` hits your player PID before every mouse-down. Scheduled tasks and rebuilding/restarting `desk_helper` re-open console windows — minimize them again.
10. **Playback-end overlay silently breaks UI and drag tests**: Peru is 5m37s. If unpaused during multi-minute experiments it reaches `05:37` and shows `PlaybackEndOverlay` (`重播` / `首页`, dim background). Then title-bar drags and fullscreen button clicks do nothing, even though native diagnostics still say `nativeReady`. **Blind `seek`, `play`, `replay`, or `openMedia` probes did not clear `_introSkipState.isPlaybackEndVisible`** (`endVis` stayed `True`). Verified fix: query `uiGeometry` `rect` with `{'text': '重播'}`, convert `centerX/centerY` to physical screen coordinates via `flutterViewScreenRect` + `backingScale`, and real-mouse click that exact point — `endVis` becomes `False` and playback restarts, then pause+seek to target frame. Use `wb_hdr_tools.ensure_clean_paused_at()`.
11. **Probe `positionUs` vs Dart position**: after `seek` while playing, position advances during sleep before `pause` takes effect. Always pause first, seek while paused, verify `positionUs` exact before measuring.
12. **C++ `SetColorSpace1` / `SetHDRMetaData` churn**: calling these on every render tick on the underlay swapchain repeatedly perturbs DWM's HDR pipeline. Only call on change or after swapchain creation/`ResizeBuffers`, and match `SetHDRMetaData` `MaxMasteringLuminance`/`MaxContentLightLevel` to the post-tone-map signal peak (not raw stream 1000/1100 nits on a 417-nit tone-mapped output).
13. **SSH helpers contain plaintext credentials**: `yoga-ssh.js` / `sftp-*.js` contain the yoga14s password. Invoke them via subprocess in scripts; never copy their contents or password into `SKILL.md`, commit messages or chat logs.
14. **`ext.flutter.driver` `get_text` deadlocks the VM Service permanently**: 90 s timeout on the call, then `BindingBase` extension lock never releases. App stays `Responding=True` but every VM WS/HTTP connection hangs or returns 0 bytes. Restart the app to recover; use `ext.fly.probe` `uiGeometry` instead.
15. **Persistent HTTP helpers must isolate per-request state and bound concurrency**: an S1 `exec` server sharing one global dict `G` broke later calls when a script shadowed builtin `open`. Use a fresh dict per request. Also a single-threaded `HTTPServer` blocked behind one stuck request makes every subsequent call time out — use `ThreadingHTTPServer` with a non-blocking execution lock (return `409 busy`) and a lock-free `GET` health endpoint.
16. **Never block indefinitely on subprocess pipes or WebSocket `send`/`open`**: `p.stdout.readline()` without a reader thread + `queue.get(timeout=...)` hangs forever if `node ws_bridge.js` fails to connect and never prints a line. Similarly WS `open` and `call()` need explicit timeouts. We verified our hardened bridge returns a clean error in ~26 s against a wedged VM service instead of hanging.
17. **ctypes default int marshaling truncates 64-bit pointers**: calling `u32.SendMessageW(h, WM_GETTEXT, 255, ctypes.addressof(buf))` without `argtypes` passes `lParam` as 32-bit `int` — corrupting or crashing. Always declare `u32.SendMessageW.argtypes = [wintypes.HWND, wintypes.UINT, ctypes.c_size_t, ctypes.c_ssize_t]`. Same class of bug as C# `GetClassNameW` missing `CharSet.Unicode`.
18. **PotPlayer input/dialog traps**: VK-only keystrokes ignored (need `wScan`); `SetForegroundWindow` from `pythonw` fails under foreground lock (click title bar with real mouse); `Ctrl+G` is continuous screenshot capture (use `G`); `Escape` minimizes main window instead of just closing `G` (click `关闭`); `WM_SETTEXT`/`BM_CLICK` unreliable (real click + Ctrl+A + clipboard paste + click buttons); `F`/`D` drop keystrokes (verify pixel diff per press); `Tab` toggles OSD (leave OSD OFF during pixel capture).
19. **Batch `%` mangling and filename double spaces**: `%3A%5C` inside `.bat` becomes positional args (use `/` and literal spaces in `DRIVER_INITIAL_ROUTE` inside `.bat`); downloaded `Peru ...` file has **two spaces** before `- 4k.mkv` — always read exact paths from directory listings, never hand-type.
20. **Video filename says `60FPS` but stream is 23.976 fps (~41.73 ms/frame)**: scanning FlyNarwhal `seek` offsets assuming 16.67 ms source-frame spacing wastes iterations. Check real stream fps (`mpv_props` or PotPlayer `G`) first; FlyNarwhal seek output clock itself quantizes to ~16.67 ms with ~+7 ms offset.
21. **Single-point Pearson ≠ same-frame proof on grainy HDR video**: point sampling saturates ~0.975 across different window resolutions due to grain/resampling phase. Use 40×25 block-mean Pearson (`~0.996` = same frame) plus visual feature alignment and dark-row ratio ~1.0. Watch out for fast pans (huge correlation drop for tiny time offsets).
22. **Paused UI scrims and EOF overlay corrupt brightness numbers**: top/bottom gradient scrims don't always fade when paused, and `PlaybackEndOverlay` dims even the middle band. Verify `isPlaybackEndVisible == False` and restrict stats to verified middle band (`v∈[0.28,0.70]`), proven clean via `row_ratio_profile` (ratio ~1.0 on dark rows outside scrim).
23. **Image rendering orientation and font glyph coverage**: positive-height BMP requires **bottom-up rows** (`b''.join(reversed(topdown_rows))`); writing top-down rows flips the whole image and its text upside down (looks deceptively plausible at thumbnail scale). Bitmap fonts missing glyphs like `'X'` silently drop letters from labels — use a complete A–Z font table, auto-shrink labels wider than the panel so they don't clip, and **always view the rendered PNG** with an image viewer before presenting it.

---

## 8. Bundled Files and Deployment Notes on yoga14s

Bundled with this skill (`scripts/`):

- `wb_hdr_tools.py` — tested Mac-side library (probe batch over SFTP honoring `wb_hdr_tools.PROBE_JS`, Session-1 scheduled task runner, DXGI float32 `Frame` reader/stats/PNG, `ensure_clean_paused_at`, `S1_DRAG_RUNNER_PY` template). `PROBE_JS` defaults to `'probe.js'` (override via Python variable or env `WB_PROBE_JS`).
- `wb_cap.cpp` — clean C++ source of the verified `wb_cap.exe` (compile with `cl.exe /nologo /std:c++17 /EHsc /O2 wb_cap.cpp /Fe:wb_cap.exe /link d3d11.lib dxgi.lib d3dcompiler.lib user32.lib` under VS18 vcvars64; place at `D:\work\alpha-spike\wb_cap.exe`).
- `s1_agent.py` — persistent Session-1 HTTP Python server (port `47931`): fresh namespace per request, `ThreadingHTTPServer` + non-blocking `EXEC_LOCK`, hardware-scan-code keyboard input, `paste_text`, `wbcap_s1` (7-argv `wb_cap.exe` runner).
- `ws_bridge.js` — persistent VM Service WebSocket bridge for `seek`/`pause`/`diagnostics` loops; auto-discovers newest VM URL across `fly_run.log`/`app_out.log`/`app_err.log`/`app_err2.log`, 10 s connect + 12 s per-call timeouts, clean exit on WS close. Spawned from S1 Python via `make_bridge_runner` (which enforces reader-thread `queue.get` timeouts and always kills node in `finally`).
- `hdr_compare.py` — Mac-side toolkit (tested live on yoga14s):
  - `S1AgentClient.run(code)` / `.cap(tag, cx, cy, cw, ch)` and `deploy_s1_agent(client)`;
  - `deploy_ws_bridge()` and `make_bridge_runner(targets_ms, settle_ms, fly_vid, pot_vid, nb)` for fast multi-seek alignment;
  - `stats_norm(fr, vid_rect, nb)` (`mean`, `p5..p99`, `max`, `%>300`, `%>peak` nits), `row_ratio_profile(...)` (scrim boundary detector), `block_mean_pearson(...)` (~0.01 s in Python on 40×25 blocks);
  - `render_comparison(fr, vid_a, vid_b, out_png, nb=..., label_a=..., label_b=..., scale_nits=156)` (stacked A/B comparison PNG with 2-line labels, identical tone scale and no font/row-order pitfalls);
  - `POTPLAYER_S1_HELPERS_PY` string to execute inside `S1AgentClient.run()`: `pot_find_main`, `pot_focus`, `pot_g_jump`, `pot_g_read_time`, `pot_g_close`, etc.

Typical two-player comparison recipe (after both players are playing the same local file on D2 and windows are placed side-by-side non-overlapping):

```python
import hdr_compare as hc
hc.deploy_s1_agent()
hc.deploy_ws_bridge()
client = hc.S1AgentClient()
# Lock PotPlayer at target time and verify paused (close OSD via Tab first if open):
pot_code = hc.POTPLAYER_S1_HELPERS_PY + '''
r = pot_g_jump(POT_HWND, "00:04:28.244")
_ret = r
'''
print(client.run(pot_code)[0])
# Seek FlyNarwhal to same ms and verify block-mean Pearson (run inside S1):
res, _ = client.run(hc.make_bridge_runner([268251], 1500, fly_vid, pot_vid))
print(res)
# One simultaneous capture of both windows + comparison image:
fr = client.cap('pair_same_frame', 2880, -530, 2480, 1170)  # adjust crop to cover both video rects
stats = hc.render_comparison(fr, fly_vid, pot_vid, '/tmp/pair_midband.png', nb=hc.MID_BAND)
```

Already deployed on yoga14s (2026-12-31):

- `D:\work\alpha-spike\wb_cap.exe` (and `wb_cap.cpp`) compiled and verified.
- `desk_helper.exe` running in Session 1 (task `FlyDeskHelper`) includes `/wbcap` endpoint (source `D:\work\alpha-spike\desk_helper.cpp` updated to match; backup of previous binary at `D:\work\alpha-spike\desk_helper_backup.exe`).
- `D:\work\win-native-src\build_inc.bat` — incremental build script without `flutter clean` and with correct dart-defines (`build_inc_local.bat` is a test-only variant that changed `DRIVER_INITIAL_ROUTE` to the local downloaded file; do not commit test-only route overrides into source).
- `D:\work\alpha-spike\s1_agent.py` and scheduled task `WbS1Agent` (listening on `127.0.0.1:47931` in Session 1) — deployed and live-tested.

Code fixes made in Mac worktrees (synced to yoga14s and verified on real hardware):

- `/Users/jankinwu/Desktop/workspace/github/media-kit-win-native` (`media_kit_video/windows/composition/`, branch `feat/windows-native-composition`, commit `00339eea` — verified byte-identical SHA256 to the 6 tested files on yoga14s; the Flutter worktree `/Users/jankinwu/Desktop/workspace/flutter/fly-narwhal-win-native` has matching committed `player_screen.dart`/`driver_main.dart` on `feat/windows-native-composition`):
  - `windows_composition_session.cc` / `.h`: PQ `tone-mapping` `bt.2390` instead of hardcoded `clip`; `target-peak` re-applied when display peak nits change; HDR10 swapchain metadata capped to mapped display peak (no hardcoded `1000`/`400` CLL/FALL fallbacks for known displays); swapchain/backbuffer `pixelW/pixelH` read from placed native rect and applied to `videoTexture_` and `Blit`; `pixelWidth/pixelHeight` diagnostics report real backbuffer size.
  - `overlay_host_window.cc` / `.h`: native view physical rect placement option (`preferNativeViewRect`) for full-view playback so underlay placement and swapchain size track `FLUTTERVIEW` immediately during DPI transitions and modal drag without waiting for Dart `setOverlayFrame`; explicit `DWMWA_WINDOW_CORNER_PREFERENCE = DWMWCP_ROUND` (2) on underlay at creation and drift guard on resize; cached `SetColorSpace1`/`SetHDRMetaData`.
  - `windows_composition_registry.cc` / `.h`: set `DWMWA_WINDOW_CORNER_PREFERENCE = 2` on root when applying native transparent accent and restore original preference on disable.

Do not leave temporary screenshots or `.f32` test captures inside git repositories. Keep run outputs in `/tmp/...` on Mac and clean large remote `.f32`/`.bmp` files after pulling and analyzing them.
