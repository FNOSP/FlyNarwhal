"""Self-contained Mac-side helpers for yoga14s Windows HDR / native-underlay testing.

Transport uses the user's existing ssh2 node helpers (do NOT copy credentials into docs):
  /Users/jankinwu/.claude/scripts/yoga-ssh.js
  /Users/jankinwu/.claude/scripts/sftp-put.js
  /Users/jankinwu/.claude/scripts/sftp-get.js

Everything here was verified end-to-end against yoga14s (192.168.31.210, user 29385):
  - VM Service probe via D:\\work\\win-native-src\\probe.js batch (bypasses DTD/mcp-server)
  - Session-1 PowerShell/Python execution via Interactive scheduled task
  - desk_helper HTTP on 127.0.0.1:47920 (including /wbcap DXGI Duplication endpoint)
  - Raw float32 scRGB measurement (1.0 scRGB == 80 nits) and sips PNG preview rendering
"""

import array
import base64
import json
import math
import os
import struct
import subprocess
import time
import urllib.parse

NODE_HELPERS = '/Users/jankinwu/.claude/scripts'
REMOTE_WORK = r'D:\work\win-native-src'
REMOTE_ALPHA = r'D:\work\alpha-spike'
LOCAL_WORK = '/tmp/wb-hdr-skill-runs'
DESK_PORT = 47920
WB_CAP_EXE = r'D:\work\alpha-spike\wb_cap.exe'
# probe.js finds the VM URL from app_out.log / app_err.log by default. If the app was launched via
# run_fly_local.bat redirecting to fly_run.log, upload a copy named probe_fixed.js (with fly_run.log
# added to the candidate log list) and set wb_hdr_tools.PROBE_JS = 'probe_fixed.js', or use
# ws_bridge.js + hdr_compare.py which auto-pick the newest matching log across all four files.
PROBE_JS = os.environ.get('WB_PROBE_JS', 'probe.js')

MONITORS = {
    # Physical Win32 coordinates on yoga14s (verified via desk_helper /wins).
    'D1': (0, 0, 144),        # internal SDR panel: 2880x1800, 144 DPI (1.5x), non-PQ
    'D2': (2880, -694, 120),  # external HDR panel: [2880,-694,5760,1106], 120 DPI (1.25x), PQ, 417 nits
}


def _node_script(name, *args, retries=3):
    last = (1, '', 'not run')
    for attempt in range(retries):
        r = subprocess.run(['node', os.path.join(NODE_HELPERS, name), *[str(a) for a in args]],
                           capture_output=True, timeout=600)
        out = r.stdout.decode('utf-8', 'replace')
        err = r.stderr.decode('utf-8', 'replace')
        last = (r.returncode, out, err)
        if r.returncode == 0:
            return last
        transient = any(k in (out + err) for k in ('ECONNRESET', 'ETIMEDOUT', 'handshake', 'Connection reset', 'Timed out'))
        if not transient:
            break
        time.sleep(1.5 * (attempt + 1))
    return last


def ssh(cmd):
    return _node_script('yoga-ssh.js', cmd)


def ps(script):
    b64 = base64.b64encode(script.encode('utf-16-le')).decode('ascii')
    return ssh(f'powershell -NoProfile -ExecutionPolicy Bypass -EncodedCommand {b64}')


def put(local, remote):
    # sftp-put.js can print "uploaded ..." and then exit(2) with read ECONNRESET during
    # ssh2 teardown. Verify the uploaded marker (and remote file) instead of rc alone.
    rc, out, err = _node_script('sftp-put.js', local, remote)
    if rc != 0 and not ('uploaded ' in out and 'ECONNRESET' in err):
        raise RuntimeError(f'SFTP put failed: {local} -> {remote}: out={out} err={err}')
    return rc, out, err


def get(remote, local):
    rc, out, err = _node_script('sftp-get.js', remote, local)
    if rc != 0 and not ('downloaded ' in out and 'ECONNRESET' in err):
        raise RuntimeError(f'SFTP get failed: {remote} -> {local}: out={out} err={err}')
    return rc, out, err


def desk(path, timeout=30):
    """Call desk_helper HTTP in Session 1 from Mac (via SSH loopback curl)."""
    rc, out, err = ssh(f'curl.exe -s --max-time {timeout} "http://127.0.0.1:{DESK_PORT}{path}"')
    if not out.strip():
        raise RuntimeError(f'desk_helper {path} returned empty (err={err[-200:]})')
    return json.loads(out)


# ---------------- VM Service probe channel ----------------

def run_batch(steps, tag=None, timeout=120):
    """Run probe.js batch with a unique tag and pull result JSON via SFTP.

    Using SFTP for the result avoids PowerShell #< CLIXML wrappers and GBK garbling.
    """
    os.makedirs(LOCAL_WORK, exist_ok=True)
    tag = tag or f'wb{int(time.time() * 1000)}'
    local_steps = os.path.join(LOCAL_WORK, f'steps_{tag}.json')
    with open(local_steps, 'w', encoding='utf-8') as f:
        json.dump(steps, f, ensure_ascii=False)
    remote_steps = rf'{REMOTE_WORK}\steps_{tag}.json'
    remote_out = rf'{REMOTE_WORK}\res_{tag}.json'
    put(local_steps, remote_steps)
    rc, out, err = ssh(f'node {REMOTE_WORK}\\{PROBE_JS} batch {remote_steps} {remote_out}')
    if 'BATCH_SAVED' not in out:
        raise RuntimeError(f'probe batch failed tag={tag} rc={rc} out={out[-600:]} err={err[-300:]}')
    local_out = os.path.join(LOCAL_WORK, f'res_{tag}.json')
    get(remote_out, local_out)
    with open(local_out, 'r', encoding='utf-8') as f:
        return json.load(f)


def probe(name, command, args=None):
    r = run_batch([{'name': name, 'command': command, 'args': args or {}}])
    item = r[0]
    if not item.get('ok'):
        raise RuntimeError(f'probe {name}.{command} failed: {item}')
    return item['out']


def wo_diag():
    return probe('nativeOverlay', 'diagnostics', {})['data']


def mpv_props(keys):
    return probe('nativeOverlay', 'getMpvProps', {'keys': keys})['data']['values']


def set_mpv(props):
    return probe('nativeOverlay', 'setMpvProps', {'props': props})['data']


# ---------------- Session-1 script runner ----------------

def run_ps_in_s1(ps_body, tag=None, timeout=120, python_exe=None):
    """Run PowerShell (or a python script via it) inside interactive Session 1.

    Uses a scheduled task running as Interactive user 29385. Always writes its
    output to a file as UTF-8 so we SFTP it back cleanly.
    """
    os.makedirs(LOCAL_WORK, exist_ok=True)
    tag = tag or f'wb{int(time.time() * 1000)}'
    remote_ps1 = rf'{REMOTE_ALPHA}\s1_{tag}.ps1'
    remote_wrap = rf'{REMOTE_ALPHA}\s1_{tag}_wrap.ps1'
    out_file = rf'{REMOTE_ALPHA}\s1_{tag}_out.txt'

    local_ps1 = os.path.join(LOCAL_WORK, f's1_{tag}.ps1')
    with open(local_ps1, 'w', encoding='utf-8-sig') as f:
        f.write(ps_body)

    wrapper = f'''$ErrorActionPreference = "Continue"
try {{
  $r = & '{remote_ps1}' 2>&1 | Out-String
}} catch {{
  $r = "ERR: " + ($_ | Out-String)
}}
[IO.File]::WriteAllText('{out_file}', $r, [Text.Encoding]::UTF8)
'''
    local_wrap = os.path.join(LOCAL_WORK, f's1_{tag}_wrap.ps1')
    with open(local_wrap, 'w', encoding='utf-8-sig') as f:
        f.write(wrapper)
    put(local_ps1, remote_ps1)
    put(local_wrap, remote_wrap)

    task_name = f'WbSkill_{tag}'
    setup = f'''
Unregister-ScheduledTask -TaskName '{task_name}' -Confirm:$false -ErrorAction SilentlyContinue
Remove-Item '{out_file}' -Force -ErrorAction SilentlyContinue
$act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy Bypass -File {remote_wrap}'
$prin = New-ScheduledTaskPrincipal -UserId '29385' -LogonType Interactive -RunLevel Highest
Register-ScheduledTask -TaskName '{task_name}' -Action $act -Principal $prin -Force | Out-Null
Start-ScheduledTask -TaskName '{task_name}'
'''
    ps(setup)
    t0 = time.time()
    while time.time() - t0 < timeout:
        rc, out, _ = ps(f"if (Test-Path '{out_file}') {{ 'YES' }} else {{ 'NO' }}")
        if 'YES' in out:
            time.sleep(0.4)
            local_out = os.path.join(LOCAL_WORK, f's1_{tag}_out.txt')
            get(out_file, local_out)
            ps(f"Unregister-ScheduledTask -TaskName '{task_name}' -Confirm:$false -ErrorAction SilentlyContinue")
            return open(local_out, encoding='utf-8-sig').read()
        time.sleep(1.5)
    ps(f"Unregister-ScheduledTask -TaskName '{task_name}' -Confirm:$false -ErrorAction SilentlyContinue")
    raise TimeoutError(f'run_ps_in_s1 {tag} timed out after {timeout}s')


def run_s1_py(py_source, tag=None, timeout=120):
    """Upload and execute Python code in Session 1. Returns stdout text.

    Always invoke python from PowerShell (`& python.exe ...`) instead of making
    python.exe the scheduled task -Execute (WindowsApps execution alias fails).
    In your Python code, write structured results to a JSON file and SFTP it back
    rather than relying on console text (avoids NativeCommandError wrapping).
    """
    os.makedirs(LOCAL_WORK, exist_ok=True)
    tag = tag or f'wb{int(time.time() * 1000)}'
    local_py = os.path.join(LOCAL_WORK, f's1_{tag}.py')
    with open(local_py, 'w', encoding='utf-8') as f:
        f.write(py_source)
    remote_py = rf'{REMOTE_ALPHA}\s1_{tag}.py'
    put(local_py, remote_py)
    return run_ps_in_s1(f"& python.exe '{remote_py}' 2>&1 | Out-String", tag=tag, timeout=timeout)


# ---------------- DXGI Duplication float32 scRGB capture ----------------

def ensure_wbcap_endpoint():
    """Check desk_helper /wbcap exists; if missing, raise with deployment hint."""
    r = desk('/wbcap?a=' + f'{REMOTE_WORK}\\wbcap_probe~4200~100~3000~0~64~64')
    if r.get('exit') != 0:
        raise RuntimeError(f'/wbcap failed (needs desk_helper_wb with /wbcap route and wb_cap.exe): {r}')


def wbcap_via_desk(tag, mon='D2', crop=None):
    """Capture via desk_helper /wbcap (runs in Session 1; cannot be called mid-/drag because server is single-threaded)."""
    mx, my, _ = MONITORS[mon]
    if crop is None:
        crop = (mx + 40, my + 40, 1600, 1100)
    cx, cy, cw, ch = crop
    # clamp fully inside monitor
    if cx < mx:
        cw -= mx - cx
        cx = mx
    if cy < my:
        ch -= my - cy
        cy = my
    cw = max(16, min(cw, mx + 2880 - cx))
    ch = max(16, min(ch, my + 1800 - cy))
    ax = cx + cw // 2
    ay = cy + ch // 2
    rname = f'wbcap_{tag}'
    rprefix = rf'{REMOTE_WORK}\{rname}'
    a = f'{rprefix}~{ax}~{ay}~{cx}~{cy}~{cw}~{ch}'
    r = desk('/wbcap?a=' + urllib.parse.quote(a, safe=':,~'))
    if r.get('exit') != 0:
        raise RuntimeError(f'wb_cap failed: {r}')
    return _pull_frame(rprefix, rname)


def _pull_frame(rprefix, rname):
    lf32 = os.path.join(LOCAL_WORK, f'{rname}.f32')
    ljs = os.path.join(LOCAL_WORK, f'{rname}.json')
    get(rprefix + '.f32', lf32)
    get(rprefix + '.json', ljs)
    ssh(f'cmd /c del /q "{rprefix}.f32" "{rprefix}.json" "{rprefix}.log"')
    with open(ljs, 'r', encoding='utf-8') as f:
        meta = json.load(f)
    return Frame(lf32, meta)


class Frame:
    """Raw top-down float32 RGB (scRGB linear; 1.0 == 80 nits) plus nits stats and PNG preview."""

    def __init__(self, f32_path, meta):
        self.meta = meta
        self.crop = meta['crop']  # [absX, absY, w, h]
        self.W, self.H = meta['width'], meta['height']
        self.ox, self.oy = meta['origin']
        arr = array.array('f')
        with open(f32_path, 'rb') as f:
            arr.frombytes(f.read())
        self.arr = arr

    def px(self, x, y):
        x0, y0, w, h = self.crop
        lx, ly = int(x) - x0, int(y) - y0
        if lx < 0 or ly < 0 or lx >= w or ly >= h:
            return (0.0, 0.0, 0.0)
        i = (ly * w + lx) * 3
        a = self.arr
        return (a[i], a[i + 1], a[i + 2])

    def stats_box(self, x, y, w, h, step=3, peak_nits=417):
        n = 0
        sr = sg = sb = 0.0
        mx = 0.0
        over_peak = 0
        for yy in range(int(y), int(y + h), step):
            for xx in range(int(x), int(x + w), step):
                r, g, b = self.px(xx, yy)
                lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
                sr += r
                sg += g
                sb += b
                n += 1
                if lum > mx:
                    mx = lum
                if lum * 80 > peak_nits:
                    over_peak += 1
        n = max(1, n)
        return {
            'meanRgb': [round(sr / n, 4), round(sg / n, 4), round(sb / n, 4)],
            'meanNits': round((0.2126 * sr + 0.7152 * sg + 0.0722 * sb) / n * 80, 1),
            'maxNits': round(mx * 80, 1),
            'pctOverPeak': round(over_peak * 100.0 / n, 1),
        }

    def save_png(self, path, crop=None, scale_nits=156, soft=True, max_px=1400):
        """Render BMP -> PNG via macOS sips.

        scale_nits: reference white luminance mapped to 255 (preview scale only — always state it
        on comparison labels). Note the distinction on yoga14s D2 (Windows HDR on):
          - Windows desktop SDR white (e.g. Flutter title-bar text) measures ~240 nits (3.0 scRGB).
          - mpv forceSdr playback reference white measures ~130-156 nits (~1.6-1.95 scRGB).
        Use scale_nits=156 (or 200) with soft=True for comparison previews, and verify scale with
        SDR title text in the SAME capture. For positive-height BMP rows, rows are reversed bottom-up.
        """
        x0, y0, w, h = self.crop
        if crop:
            cx, cy, cw, ch = crop
            lx0 = max(0, cx - x0)
            ly0 = max(0, cy - y0)
            cw = min(cx - x0 + cw, w) - lx0
            ch = min(cy - y0 + ch, h) - ly0
            lx0, ly0 = lx0, ly0
        else:
            lx0, ly0, cw, ch = 0, 0, w, h
        scale = 80.0 / scale_nits

        def lin2srgb(v):
            if v <= 0:
                return 0.0
            if soft and v > 1.0:
                v = min(1.6, 1.0 + (1.0 - math.exp(-(v - 1.0) * 0.7)) * 0.6)
            v = min(1.0, v)
            return 12.92 * v if v <= 0.0031308 else 1.055 * (v ** (1 / 2.4)) - 0.055

        out_w, out_h = cw, ch
        rs = (out_w * 3 + 3) & ~3
        rows = []
        a = self.arr
        for yy in range(ly0, ly0 + ch):
            line = bytearray()
            for xx in range(lx0, lx0 + cw):
                i = (yy * w + xx) * 3
                b_v = int(lin2srgb(a[i + 2] * scale) * 255 + 0.5)
                g_v = int(lin2srgb(a[i + 1] * scale) * 255 + 0.5)
                r_v = int(lin2srgb(a[i] * scale) * 255 + 0.5)
                line.extend((min(255, b_v), min(255, g_v), min(255, r_v)))
            line.extend(b'\x00' * (rs - out_w * 3))
            rows.append(bytes(line))
        raw = b''.join(reversed(rows))
        bmp_path = path.replace('.png', '.bmp')
        bfh = b'BM' + struct.pack('<IHHI', 54 + len(raw), 0, 0, 54)
        bih = struct.pack('<IiiHHIIiiII', 40, out_w, out_h, 1, 24, 0, len(raw), 0, 0, 0, 0)
        with open(bmp_path, 'wb') as f:
            f.write(bfh + bih + raw)
        subprocess.run(['sips', '-s', 'format', 'png', '-Z', str(max_px), bmp_path, '--out', path],
                       check=True, capture_output=True)
        os.remove(bmp_path)
        return path


# ---------------- Clean player-state helpers (end-overlay trap) ----------------

def ensure_clean_paused_at(position_ms=270000, root_hwnd=None):
    """Guarantee paused, non-end-overlay fixed frame before UI/window tests.

    PlaybackEndOverlay ('重播'/'首页') covers title bar and transport buttons and
    cannot be cleared by seek/play/openMedia alone — click exact '重播' center
    via uiGeometry rect + real mouse click to reset _introSkipState.
    """
    for _ in range(4):
        d = wo_diag()
        if not d.get('isPlaybackEndVisible'):
            break
        r = probe('uiGeometry', 'rect', {'text': '重播'}).get('data', {}).get('rect')
        wo = d['windowsOverlay']
        vl = wo['flutterViewScreenRect']['left']
        vt = wo['flutterViewScreenRect']['top']
        sc = wo['backingScale']
        if r:
            cx = int(vl + r['centerX'] * sc)
            cy = int(vt + r['centerY'] * sc)
        else:
            fr = wo['flutterViewScreenRect']
            cx, cy = int(fr['left'] + fr['width'] * 0.4), int(fr['top'] + fr['height'] * 0.55)
        if root_hwnd:
            desk(f'/bring?hwnd={root_hwnd}')
        desk(f'/mouse?cmd=move&x={cx}&y={cy}')
        time.sleep(0.3)
        desk(f'/mouse?cmd=click&x={cx}&y={cy}')
        time.sleep(2.5)
    probe('nativeOverlay', 'pause', {})
    time.sleep(0.8)
    probe('nativeOverlay', 'seek', {'positionMs': int(position_ms)})
    time.sleep(2.5)
    probe('nativeOverlay', 'pause', {})
    time.sleep(2.0)
    d = wo_diag()
    return {
        'playing': d.get('playing'),
        'posMs': round(d.get('positionUs', 0) / 1000),
        'endVis': d.get('isPlaybackEndVisible'),
        'state': d['status']['state'],
        'outputTransfer': d['windowsOverlay'].get('outputTransfer'),
    }


# Verified ctypes SendInput drag runner for Session 1 (run via run_s1_py).
# Usage: .replace('__PID__', str(pid)) etc. Sends real mouse moves at ~25ms per step
# in ONE session-1 process with PerMonitorV2 so cursor coordinates are exact physical pixels.
S1_DRAG_RUNNER_PY = r'''
import ctypes, json, time
from ctypes import wintypes

u32 = ctypes.windll.user32
dwm = ctypes.windll.dwmapi
u32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))  # PerMonitorV2 BEFORE SendInput!

class RECT(ctypes.Structure):
    _fields_ = [('left', wintypes.LONG), ('top', wintypes.LONG), ('right', wintypes.LONG), ('bottom', wintypes.LONG)]
class POINT(ctypes.Structure):
    _fields_ = [('x', wintypes.LONG), ('y', wintypes.LONG)]
class MOUSEINPUT(ctypes.Structure):
    _fields_ = [('dx', wintypes.LONG), ('dy', wintypes.LONG), ('mouseData', wintypes.DWORD), ('dwFlags', wintypes.DWORD), ('time', wintypes.DWORD), ('dwExtraInfo', ctypes.c_void_p)]
class INPUT(ctypes.Structure):
    _fields_ = [('type', wintypes.DWORD), ('mi', MOUSEINPUT)]

u32.GetClassNameW.argtypes = [wintypes.HWND, wintypes.LPWSTR, ctypes.c_int]
u32.GetWindowRect.argtypes = [wintypes.HWND, ctypes.POINTER(RECT)]
u32.WindowFromPoint.argtypes = [POINT]
u32.WindowFromPoint.restype = wintypes.HWND
u32.GetAncestor.argtypes = [wintypes.HWND, wintypes.UINT]
u32.GetAncestor.restype = wintypes.HWND

def send_abs(flags, x, y):
    vx = u32.GetSystemMetrics(76); vy = u32.GetSystemMetrics(77)
    vw = u32.GetSystemMetrics(78); vh = u32.GetSystemMetrics(79)
    inp = INPUT(); inp.type = 0
    inp.mi.dx = int((x - vx) * 65535.0 / (vw - 1) + 0.5)
    inp.mi.dy = int((y - vy) * 65535.0 / (vh - 1) + 0.5)
    inp.mi.dwFlags = flags | 0x0001 | 0x4000 | 0x8000
    u32.SendInput(1, ctypes.byref(inp), ctypes.sizeof(INPUT))

def find_win(pid, prefix):
    found = []
    WNDENUMPROC = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def cb(h, l):
        p = wintypes.DWORD(); u32.GetWindowThreadProcessId(h, ctypes.byref(p))
        if p.value == pid and u32.IsWindowVisible(h):
            b = ctypes.create_unicode_buffer(256)
            u32.GetClassNameW(h, b, 256)  # ctypes LPWSTR handles Unicode natively (unlike C# default Ansi!)
            if b.value.startswith(prefix):
                found.append(h)
        return True
    u32.EnumWindows(WNDENUMPROC(cb), 0)
    return found[0] if found else None

def rect_of(h):
    r = RECT(); u32.GetWindowRect(h, ctypes.byref(r))
    return [r.left, r.top, r.right, r.bottom]

def hit_pid(x, y):
    h = u32.WindowFromPoint(POINT(int(x), int(y)))
    if not h:
        return 0
    ga = u32.GetAncestor(h, 2)
    p = wintypes.DWORD(); u32.GetWindowThreadProcessId(ga, ctypes.byref(p))
    return p.value

# Usage inside your script:
# send_abs(0, gx, gy); time.sleep(0.25)
# assert hit_pid(gx, gy) == PID  # NEVER mouse-down without verifying the grab point hits your window!
# send_abs(0x0002, gx, gy); time.sleep(0.15)
# for i in range(1, 41): send_abs(0, ...); time.sleep(0.025)
# send_abs(0x0004, tx, ty)  # LEFTUP
'''
