"""Cross-player HDR brightness comparison helpers for yoga14s (FlyNarwhal vs PotPlayer, etc.).

All pixel measurements come from wb_cap DXGI Duplication float32 scRGB captures
(1.0 scRGB == 80 nits). Never use GDI BitBlt screenshots on the HDR monitor.

Core lessons baked in here (verified 2026-12-31 on yoga14s D2 417-nit PQ panel):
  - Measure via a persistent Session-1 Python HTTP agent (S1AgentClient, port 47931)
    instead of creating a scheduled task + SFTP roundtrip per frame (~40s -> ~2-3s).
  - Paused FlyNarwhal keeps top/bottom gradient scrims even after overlays settle.
    Use the middle unoccluded band (default nb=(0.08, 0.28, 0.92, 0.70)) and verify
    it is scrim-free with row_ratio_profile() (dark rows outside scrim have ratio ~1.0;
    bottom scrim starts around v~0.81 on 16:9 video, top scrim around v~0.20).
  - Point-sampled linear Pearson between two players at different window resolutions is
    degraded by film grain, resampling phase and non-linear tone curves (~0.975 ceiling
    even on the same frame). Use block_mean_pearson() (40x25 block averages), which hit
    0.9959 on the verified identical frame. Always ALSO verify visually and via row ratios.
  - Report midtones/darks separately from highlight p95/peak: PotPlayer's default D3D11
    renderer compresses highlights below SDR white while darks match FlyNarwhal.

Dependencies: wb_hdr_tools.py in the same directory (uses its ssh/ps/put/get/Frame).
"""

import base64
import json
import math
import os
import struct
import subprocess
import time

import wb_hdr_tools as t

AGENT_PORT = 47931
AGENT_REMOTE_PY = r'D:\work\alpha-spike\s1_agent.py'
AGENT_TASK = 'WbS1Agent'
# Full path to real Python interpreter (WindowsApps python.exe alias hangs under Task Scheduler).
PYTHONW_FULL = r'C:\Users\29385\AppData\Roaming\uv\python\cpython-3.12.12-windows-x86_64-none\pythonw.exe'
SCRIPTS_DIR = os.path.dirname(os.path.abspath(__file__))

MID_BAND = (0.08, 0.28, 0.92, 0.70)


# ---------------- Persistent Session-1 agent (Mac client) ----------------

class S1AgentClient:
    def __init__(self, port=AGENT_PORT):
        self.port = port
        self._seq = 0

    def run(self, code, timeout=240):
        """Execute Python source inside Session 1. `code` sets `_ret` to a JSON-serializable value."""
        code = code.rstrip() + '\n'
        if len(code.encode('utf-8')) < 1700:
            b64 = base64.b64encode(code.encode('utf-8')).decode('ascii')
            ps_script = (
                f"$b=[Convert]::FromBase64String('{b64}'); "
                f"$r = Invoke-RestMethod -Uri 'http://127.0.0.1:{self.port}/exec' -Method Post "
                f"-Body $b -TimeoutSec {timeout}; $r | ConvertTo-Json -Compress -Depth 6"
            )
            rc, out, err = t.ps(ps_script)
        else:
            # Large payloads go via SFTP + curl.exe --data-binary (Windows command line length limit!).
            os.makedirs(t.LOCAL_WORK, exist_ok=True)
            self._seq += 1
            suffix = self._seq % 4
            lreq = os.path.join(t.LOCAL_WORK, f's1_req_{suffix}.py')
            rreq = rf'{t.REMOTE_WORK}\s1_agent_req_{suffix}.py'
            lres = os.path.join(t.LOCAL_WORK, f's1_res_{suffix}.json')
            rres = rf'{t.REMOTE_WORK}\s1_agent_res_{suffix}.json'
            with open(lreq, 'w', encoding='utf-8') as f:
                f.write(code)
            t.put(lreq, rreq)
            ps_script = (
                f"curl.exe -s --max-time {timeout - 10} -X POST --data-binary '@{rreq}' "
                f"'http://127.0.0.1:{self.port}/exec' -o '{rres}'; 'CURL_DONE'"
            )
            rc, out, err = t.ps(ps_script)
            if 'CURL_DONE' not in out:
                raise RuntimeError(f's1_agent curl failed: out={out} err={err}')
            t.get(rres, lres)
            with open(lres, encoding='utf-8') as f:
                out = f.read()
        out = out.strip()
        idx = out.find('{"ok"')
        if idx < 0:
            idx = out.find('{')
        if idx < 0:
            raise RuntimeError(f'bad s1_agent response: rc={rc} out={out[-400:]} err={err[-300:]}')
        r = json.loads(out[idx:])
        if not r.get('ok'):
            raise RuntimeError(f's1_agent exec error:\n{r.get("err")}\nstdout={r.get("out")}')
        return r.get('result'), r.get('out')

    def cap(self, tag, cx, cy, cw, ch, pull=True):
        """Run wb_cap.exe in Session 1 for rect (cx, cy, cw, ch). Pull .f32/.json to Mac and clean remote files."""
        rprefix = rf'{t.REMOTE_WORK}\s1cap_{tag}'
        safe_tag = ''.join(ch_ for ch_ in tag if ch_.isalnum() or ch_ == '_')[-40:]
        rprefix = rf'{t.REMOTE_WORK}\s1cap_{safe_tag}'
        res, _ = self.run(f'_ret = wbcap_s1(r"{rprefix}", {int(cx)}, {int(cy)}, {int(cw)}, {int(ch)})')
        if not res or res.get('rc') != 0:
            raise RuntimeError(f'wb_cap failed in Session 1: {res}')
        if not pull:
            return res
        os.makedirs(t.LOCAL_WORK, exist_ok=True)
        lf32 = os.path.join(t.LOCAL_WORK, f'{safe_tag}.f32')
        ljs = os.path.join(t.LOCAL_WORK, f'{safe_tag}.json')
        t.get(rprefix + '.f32', lf32)
        t.get(rprefix + '.json', ljs)
        self.run(
            f'import os\nfor ext in (".f32", ".json", ".log"):\n'
            f'    p = r"{rprefix}" + ext\n'
            f'    if os.path.exists(p): os.remove(p)\n_ret = True'
        )
        with open(ljs, encoding='utf-8') as f:
            meta = json.load(f)
        return t.Frame(lf32, meta)


def deploy_s1_agent(client=None):
    """Upload scripts/s1_agent.py to yoga14s and (re)start it via Interactive task WbS1Agent."""
    t.put(os.path.join(SCRIPTS_DIR, 's1_agent.py'), AGENT_REMOTE_PY)
    ps_script = f'''
Get-CimInstance Win32_Process -Filter "Name='pythonw.exe' or Name='python.exe'" |
  Where-Object {{$_.CommandLine -like '*s1_agent.py*'}} |
  ForEach-Object {{ Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }}
Start-Sleep -Seconds 1
$act = New-ScheduledTaskAction -Execute '{PYTHONW_FULL}' -Argument '"{AGENT_REMOTE_PY}"'
$prin = New-ScheduledTaskPrincipal -UserId '29385' -LogonType Interactive -RunLevel Highest
Register-ScheduledTask -TaskName '{AGENT_TASK}' -Action $act -Principal $prin -Force | Out-Null
Start-ScheduledTask -TaskName '{AGENT_TASK}'
Start-Sleep -Seconds 3
'''
    t.ps(ps_script)
    client = client or S1AgentClient()
    res, _ = client.run('_ret = {"hwndTest": 1, "dpiAware": True}')
    return res


# ---------------- WebSocket seek bridge (avoids per-seek SSH/process overhead) ----------------

def deploy_ws_bridge():
    t.put(os.path.join(SCRIPTS_DIR, 'ws_bridge.js'), rf'{t.REMOTE_WORK}\ws_bridge.js')


# Snippet to run INSIDE S1AgentClient.run(). Requires deploy_ws_bridge() once.
# Usage:
#   ns = bridge_loop_s1([268250, 268240, 268262], fv_rect, u0..)
# Simpler: use make_bridge_runner() helper below which returns Python source string.
def make_bridge_runner(targets_ms, settle_ms=1300, fly_vid=None, pot_vid=None, nb=(0.12, 0.28, 0.88, 0.70)):
    """Generate Python source to run via S1AgentClient.run() that seeks FlyNarwhal to each target_ms,
    pauses, and (if pot_vid given) captures both windows in S1 and returns block-mean correlation
    plus mid-band mean nits (PotPlayer crop captured fresh per step if pot_vid given, or once if frozen).
    """
    return f'''
import builtins, array, subprocess, json, os, threading, queue

fly_vid = {tuple(fly_vid) if fly_vid else None}
pot_vid = {tuple(pot_vid) if pot_vid else None}
targets = {list(targets_ms)}

def _grab_arr(prefix, r):
    p = r"D:\\work\\win-native-src\\\\" + prefix
    res = wbcap_s1(p, r[0], r[1], r[2], r[3])
    if res.get("rc") != 0:
        raise RuntimeError("wb_cap failed: " + str(res))
    arr = array.array("f")
    with builtins.open(p + ".f32", "rb") as f:
        arr.frombytes(f.read())
    for ext in (".f32", ".json", ".log"):
        try:
            os.remove(p + ext)
        except Exception:
            pass
    return arr

def _blocks(arr, r, nb, ni=40, nj=25):
    u0, v0, u1, v1 = nb
    out = []
    x0, y0, w, h = r
    for j in range(nj):
        ya0 = int(y0 + (v0 + (v1 - v0) * j / nj) * h)
        ya1 = max(ya0 + 1, int(y0 + (v0 + (v1 - v0) * (j + 1) / nj) * h))
        for i in range(ni):
            xa0 = int(x0 + (u0 + (u1 - u0) * i / ni) * w)
            xa1 = max(xa0 + 1, int(x0 + (u0 + (u1 - u0) * (i + 1) / ni) * w))
            s = 0.0
            cnt = 0
            for yy in range(ya0, ya1, 2):
                row = (yy - y0) * w * 3
                for xx in range(xa0, xa1, 2):
                    k = row + (xx - x0) * 3
                    s += 0.2126 * arr[k] + 0.7152 * arr[k + 1] + 0.0722 * arr[k + 2]
                    cnt += 1
            out.append(s / max(1, cnt))
    return out

def _corr(a, b):
    n = len(a)
    ma = sum(a) / n
    mb = sum(b) / n
    num = da = db = 0.0
    for x, y in zip(a, b):
        dx = x - ma
        dy = y - mb
        num += dx * dy
        da += dx * dx
        db += dy * dy
    return num / ((da * db) ** 0.5) if da > 0 and db > 0 else -1.0

nb = {tuple(nb)}
ref_b = None
if fly_vid and pot_vid:
    pa = _grab_arr("bridge_pot_ref", pot_vid)
    ref_b = _blocks(pa, pot_vid, nb)
    pm = sum(ref_b) / len(ref_b) * 80.0

p = subprocess.Popen(["node", r"{t.REMOTE_WORK}\\ws_bridge.js"],
                     stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, bufsize=1)
q = queue.Queue()

def _reader():
    try:
        for ln in p.stdout:
            q.put(ln.rstrip("\\r\\n"))
    finally:
        q.put("__EOF__")

threading.Thread(target=_reader, daemon=True).start()

def _next_line(timeout_s):
    try:
        v = q.get(timeout=timeout_s)
        return "" if v == "__EOF__" else v
    except queue.Empty:
        return "__TIMEOUT__"

ready = _next_line(25)
results = []
try:
    if ready == "READY":
        for target in targets:
            p.stdin.write(f"seek {{int(target)}} {{int(settle_ms)}}\\n")
            p.stdin.flush()
            line = _next_line(45)
            if not line.startswith("OK "):
                results.append({{"targetMs": target, "error": line or "bridge closed"}})
                break
            info = json.loads(line[3:])
            row = {{"targetMs": target, **info}}
            if fly_vid:
                fa = _grab_arr("bridge_fly_cur", fly_vid)
                fb = _blocks(fa, fly_vid, nb)
                row["flyMeanNits"] = round(sum(fb) / len(fb) * 80.0, 2)
                if ref_b is not None:
                    row["blockPearsonVsPot"] = round(_corr(fb, ref_b), 6)
                    row["potMeanNits"] = round(pm, 2)
            results.append(row)
finally:
    try:
        p.kill()
        p.wait(timeout=5)
    except Exception:
        pass
_ret = {{"ready": ready, "results": results}}
'''


# ---------------- Luminance statistics & alignment metrics (Mac-side, fast array indexing) ----------------

def _lum(arr, idx):
    return 0.2126 * arr[idx] + 0.7152 * arr[idx + 1] + 0.0722 * arr[idx + 2]


def _lum_grid(fr, rect, nx, ny, u0=0.0, u1=1.0, v0=0.0, v1=1.0, box=1):
    """Return (values_nits, n_cols, n_rows) sampled on a grid inside rect (x, y, w, h).
    Each sample averages a (2*box+1)^2 pixel neighborhood to suppress grain aliasing.
    """
    a = fr.arr
    wcap = fr.crop[2]
    rw, rh = rect[2], rect[3]
    out = []
    for j in range(ny):
        v = v0 + (v1 - v0) * j / max(1, ny - 1)
        cy = int(rect[1] + v * rh)
        for i in range(nx):
            u = u0 + (u1 - u0) * i / max(1, nx - 1)
            cx = int(rect[0] + u * rw)
            s = 0.0
            cnt = 0
            for dy in range(-box, box + 1):
                yy = min(max(cy + dy - fr.crop[1], 0), fr.H - 1)
                row = yy * wcap
                for dx in range(-box, box + 1):
                    xx = min(max(cx + dx - fr.crop[0], 0), wcap - 1)
                    s += _lum(a, (row + xx) * 3)
                    cnt += 1
            out.append(s / cnt * 80.0)
    return out


def stats_norm(fr, vid_rect, nb=MID_BAND, peak_nits=417, step=2):
    """Luminance percentiles and highlight-clipping percentages inside normalized box nb."""
    x = int(vid_rect[0] + nb[0] * vid_rect[2])
    y = int(vid_rect[1] + nb[1] * vid_rect[3])
    w = int((nb[2] - nb[0]) * vid_rect[2])
    h = int((nb[3] - nb[1]) * vid_rect[3])
    lx0 = max(0, x - fr.crop[0])
    ly0 = max(0, y - fr.crop[1])
    lx1 = min(fr.crop[2], x - fr.crop[0] + w)
    ly1 = min(fr.crop[3], y - fr.crop[1] + h)
    a = fr.arr
    lums = []
    for yy in range(ly0, ly1, step):
        row = yy * fr.crop[2]
        for xx in range(lx0, lx1, step):
            i = (row + xx) * 3
            lums.append(max(0.0, _lum(a, i)) * 80.0)
    lums.sort()
    n = max(1, len(lums))

    def pct(p):
        return round(lums[min(len(lums) - 1, int(p * len(lums)))], 1) if lums else 0.0

    over300 = sum(1 for v in lums if v > 300) * 100.0 / n
    overp = sum(1 for v in lums if v > peak_nits) * 100.0 / n
    return {
        'meanNits': round(sum(lums) / n, 2),
        'p5': pct(0.05), 'p50': pct(0.50), 'p75': pct(0.75), 'p95': pct(0.95), 'p99': pct(0.99),
        'maxNits': round(lums[-1], 1) if lums else 0.0,
        'pctOver300nits': round(over300, 2),
        f'pctOver{int(peak_nits)}nits': round(overp, 2),
    }


def row_ratio_profile(fr, rect_a, rect_b, u0=0.12, u1=0.88, v0=0.06, v1=0.96, dv=0.02, cols=120):
    """Vertical mean-luminance ratio A/B per row. Use to locate scrim boundaries objectively:
    rows outside scrim on dark content have ratio ~1.0; scrimmed rows drop sharply (e.g. 0.4-0.7).
    Returns list of dicts {v, meanA_nits, meanB_nits, ratio}.
    """
    out = []
    steps = int(round((v1 - v0) / dv)) + 1
    for k in range(steps):
        v = round(v0 + k * dv, 4)
        a_vals = _lum_grid(fr, rect_a, cols, 1, u0, u1, v, v, box=1)
        b_vals = _lum_grid(fr, rect_b, cols, 1, u0, u1, v, v, box=1)
        ma = sum(a_vals) / len(a_vals)
        mb = sum(b_vals) / len(b_vals)
        out.append({
            'v': v, 'meanA_nits': round(ma, 2), 'meanB_nits': round(mb, 2),
            'ratio': round(ma / mb, 3) if mb > 0 else None,
        })
    return out


def block_mean_pearson(fr_a, rect_a, fr_b, rect_b, nb=(0.12, 0.28, 0.88, 0.70), ni=40, nj=25):
    """Pearson correlation on ni x nj non-overlapping block-average luminances inside nb.
    Immune to single-pixel film-grain phase differences and tolerates mild tone-curve differences.
    Verified 0.9959 for identical frame (vs 0.975 ceiling for point-sampled Pearson).
    """
    u0, v0, u1, v1 = nb

    def block_means(fr, rect):
        a = fr.arr
        cw, ch = fr.crop[2], fr.crop[3]
        ox, oy = fr.crop[0], fr.crop[1]
        out = []
        for j in range(nj):
            ya0 = int(rect[1] + (v0 + (v1 - v0) * j / nj) * rect[3]) - oy
            ya1 = max(ya0 + 1, int(rect[1] + (v0 + (v1 - v0) * (j + 1) / nj) * rect[3]) - oy)
            for i in range(ni):
                xa0 = int(rect[0] + (u0 + (u1 - u0) * i / ni) * rect[2]) - ox
                xa1 = max(xa0 + 1, int(rect[0] + (u0 + (u1 - u0) * (i + 1) / ni) * rect[2]) - ox)
                s = 0.0
                cnt = 0
                for yy in range(max(0, ya0), min(ch, ya1), 2):
                    row = yy * cw
                    for xx in range(max(0, xa0), min(cw, xa1), 2):
                        s += _lum(a, (row + xx) * 3)
                        cnt += 1
                out.append(s / max(1, cnt))
        return out

    ba = block_means(fr_a, rect_a)
    bb = block_means(fr_b, rect_b)
    n = len(ba)
    ma = sum(ba) / n
    mb = sum(bb) / n
    num = da = db = 0.0
    for x, y in zip(ba, bb):
        dx, dy = x - ma, y - mb
        num += dx * dy
        da += dx * dx
        db += dy * dy
    return {
        'blockPearson': round(num / math.sqrt(da * db), 6) if da > 0 and db > 0 else -1.0,
        'meanA_nits': round(ma * 80.0, 2),
        'meanB_nits': round(mb * 80.0, 2),
        'blocks': [ni, nj],
    }


# ---------------- Labeled side-by-side comparison image ----------------

FONT = {
    'A': ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    'B': ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
    'C': ["01111", "10000", "10000", "10000", "10000", "10000", "01111"],
    'D': ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    'E': ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    'F': ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
    'G': ["01111", "10000", "10000", "10111", "10001", "10001", "01111"],
    'H': ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
    'I': ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
    'J': ["00111", "00010", "00010", "00010", "10010", "10010", "01100"],
    'K': ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
    'L': ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    'M': ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    'N': ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    'O': ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    'P': ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
    'Q': ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
    'R': ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    'S': ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    'T': ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    'U': ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    'V': ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
    'W': ["10001", "10001", "10001", "10101", "10101", "10101", "01010"],
    'X': ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
    'Y': ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
    'Z': ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
    '0': ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
    '1': ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    '2': ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
    '3': ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
    '4': ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    '5': ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
    '6': ["01110", "10000", "11110", "10001", "10001", "10001", "01110"],
    '7': ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    '8': ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    '9': ["01110", "10001", "10001", "01111", "00001", "00001", "01110"],
    ' ': ["00000"] * 7,
    '-': ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
    '+': ["00000", "00100", "00100", "11111", "00100", "00100", "00000"],
    '.': ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
    ':': ["00000", "01100", "01100", "00000", "01100", "01100", "00000"],
    '/': ["00001", "00010", "00010", "00100", "01000", "01000", "10000"],
    '%': ["11001", "11010", "00100", "01000", "10110", "00110", "00000"],
    '(': ["00010", "00100", "01000", "01000", "01000", "00100", "00010"],
    ')': ["01000", "00100", "00010", "00010", "00010", "00100", "01000"],
}


def _panel_rows(fr, vid, nb, out_w, out_h, scale_nits):
    x0 = int(vid[0] + nb[0] * vid[2])
    y0 = int(vid[1] + nb[1] * vid[3])
    rw = int((nb[2] - nb[0]) * vid[2])
    rh = int((nb[3] - nb[1]) * vid[3])
    a = fr.arr
    cw, ch, ox, oy = fr.crop[2], fr.crop[3], fr.crop[0], fr.crop[1]
    scale = 80.0 / scale_nits

    def tonemap(c):
        v = max(0.0, c * scale)
        if v > 1.0:
            v = min(1.6, 1.0 + (1.0 - math.exp(-(v - 1.0) * 0.7)) * 0.6)
        v = min(1.0, v)
        return int((12.92 * v if v <= 0.0031308 else 1.055 * (v ** (1 / 2.4)) - 0.055) * 255 + 0.5)

    rows = []
    for j in range(out_h):
        sy = (j + 0.5) * rh / out_h
        line = bytearray()
        for i in range(out_w):
            sx = (i + 0.5) * rw / out_w
            fx = sx - int(sx)
            fy = sy - int(sy)
            ix = min(max(int(sx) + x0 - ox, 0), cw - 2)
            iy = min(max(int(sy) + y0 - oy, 0), ch - 2)
            k00 = (iy * cw + ix) * 3
            k10 = k00 + 3
            k01 = k00 + cw * 3
            k11 = k01 + 3
            b = (a[k00] * (1 - fx) * (1 - fy) + a[k10] * fx * (1 - fy) + a[k01] * (1 - fx) * fy + a[k11] * fx * fy)
            r = (a[k00 + 2] * (1 - fx) * (1 - fy) + a[k10 + 2] * fx * (1 - fy) + a[k01 + 2] * (1 - fx) * fy + a[k11 + 2] * fx * fy)
            g = (a[k00 + 1] * (1 - fx) * (1 - fy) + a[k10 + 1] * fx * (1 - fy) + a[k01 + 1] * (1 - fx) * fy + a[k11 + 1] * fx * fy)
            line.extend((min(255, tonemap(r)), min(255, tonemap(g)), min(255, tonemap(b))))
        while len(line) % 4:
            line.append(0)
        rows.append(bytes(line))
    return rows  # top-down


def _label_block(lines_text, pw, bar_h_per_line=40):
    stride = ((pw * 3 + 3) // 4) * 4
    total_h = bar_h_per_line * len(lines_text)
    rows = []
    for idx, text in enumerate(lines_text):
        text = text.upper()
        # shrink pixel scale (2 -> 1) if needed so no text is ever silently cut off
        scale_px = 2 if 16 + len(text) * 12 <= pw else 1
        pitch = 6 * scale_px
        top_pad = max(2, (bar_h_per_line - 7 * scale_px) // 2)
        for yy in range(bar_h_per_line):
            line = bytearray([18]) * stride
            for ti, ch in enumerate(text):
                glyph = FONT.get(ch, FONT[' '])
                for gy in range(7):
                    ry = top_pad + gy * scale_px
                    for dy in range(scale_px):
                        y_local = ry + dy
                        if y_local != yy:
                            continue
                        for gx in range(5):
                            if glyph[gy][gx] == '1':
                                bx0 = 14 + ti * pitch + gx * scale_px
                                for dx in range(scale_px):
                                    bx = bx0 + dx
                                    if 0 <= bx < pw:
                                        pos = bx * 3
                                        line[pos] = 235
                                        line[pos + 1] = 235
                                        line[pos + 2] = 235
            rows.append(bytes(line))
    return rows


def render_comparison(fr, vid_a, vid_b, out_png, nb=MID_BAND, label_a='FLYNARWHAL', label_b='POTPLAYER',
                      scale_nits=156, peak_nits=417, panel_w=1200):
    """Render A over B panels of the SAME normalized box `nb` at an IDENTICAL tone-mapping scale.

    Both panels come from `fr` (ideally ONE simultaneous wb_cap capture covering both windows).
    Writes BMP bottom-up then converts via macOS `sips`. Inspect the PNG afterwards to confirm
    text orientation and labels.
    """
    sa = stats_norm(fr, vid_a, nb, peak_nits=peak_nits)
    sb = stats_norm(fr, vid_b, nb, peak_nits=peak_nits)
    ph = int(panel_w * ((nb[3] - nb[1]) * vid_a[3]) / ((nb[2] - nb[0]) * vid_a[2]))
    pa = _panel_rows(fr, vid_a, nb, panel_w, ph, scale_nits)
    pb = _panel_rows(fr, vid_b, nb, panel_w, ph, scale_nits)
    sep = [bytes([70]) * (((panel_w * 3 + 3) // 4) * 4)] * 4
    la1 = f"{label_a} MEAN {sa['meanNits']:.1f} N P95 {sa['p95']:.0f} PEAK {sa['maxNits']:.0f}"
    lb1 = f"{label_b} MEAN {sb['meanNits']:.1f} N P95 {sb['p95']:.0f} PEAK {sb['maxNits']:.0f}"
    la2 = f"{label_a} P50 {sa['p50']:.1f} N P75 {sa['p75']:.0f} P99 {sa['p99']:.0f} N (SCALE {scale_nits} N)"
    lb2 = f"{label_b} P50 {sb['p50']:.1f} N P75 {sb['p75']:.0f} P99 {sb['p99']:.0f} N (SCALE {scale_nits} N)"
    rows = (_label_block([la1, la2], panel_w) + pa + sep +
            _label_block([lb1, lb2], panel_w) + pb)
    raw = b''.join(reversed(rows))  # positive-height BMP requires bottom-up rows
    H = len(rows)
    bmp = (b'BM' + struct.pack('<IHHI', 54 + len(raw), 0, 0, 54) +
           struct.pack('<IiiHHIIiiII', 40, panel_w, H, 1, 24, 0, len(raw), 0, 0, 0, 0))
    bp = out_png.replace('.png', '.bmp')
    with open(bp, 'wb') as f:
        f.write(bmp + raw)
    subprocess.run(['sips', '-s', 'format', 'png', bp, '--out', out_png], check=True, capture_output=True)
    os.remove(bp)
    return {'a': sa, 'b': sb}


# ---------------- PotPlayer Session-1 helpers (run via S1AgentClient.run) ----------------

# Verified PotPlayer workflow on yoga14s:
#  - Pure VK keystrokes without scan codes were ignored by PotPlayer. Use tap_scan() from s1_agent.
#  - SetForegroundWindow from pythonw fails under Windows foreground lock -> real click on title bar.
#  - G opens "直接输入移动位置" (Ctrl+G opens CONTINUOUS SCREENSHOT capture - never use it).
#  - Never press Escape to close G: Escape minimizes the PotPlayer MAIN window. Click 关闭 instead.
#  - PotPlayer drops F/D frame-step keystrokes under 4K decode load -> verify pixel diff per step.
#  - PotPlayer's default D3D11 renderer shows an "HDR" badge at bottom (Tab toggles OSD; turn OSD OFF before measuring).
POTPLAYER_S1_HELPERS_PY = r'''
# Avoid 32-bit truncation of LPARAM pointers in ctypes (mandatory on 64-bit Windows).
u32.SendMessageW.argtypes = [wintypes.HWND, wintypes.UINT, ctypes.c_size_t, ctypes.c_ssize_t]
u32.SendMessageW.restype = ctypes.c_ssize_t

def pot_find_main(title_sub=None):
    found = []
    @ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)
    def cb(h, l):
        if u32.IsWindowVisible(h):
            tt = ctypes.create_unicode_buffer(512)
            u32.GetWindowTextW(h, tt, 512)
            cls = ctypes.create_unicode_buffer(64)
            u32.GetClassNameW(h, cls, 64)
            if cls.value == 'PotPlayer64' or ('PotPlayer' in cls.value):
                r = RECT()
                u32.GetWindowRect(h, ctypes.byref(r))
                w, ht = r.right - r.left, r.bottom - r.top
                if w > 400 and ht > 300:
                    found.append({'hwnd': h, 'rect': [r.left, r.top, r.right, r.bottom], 'title': tt.value})
        return True
    u32.EnumWindows(cb, 0)
    if title_sub:
        for f in found:
            if title_sub in f['title']:
                return f
    return max(found, key=lambda f: (f['rect'][2]-f['rect'][0])*(f['rect'][3]-f['rect'][1])) if found else None


def pot_focus(pot_hwnd):
    r = RECT()
    u32.GetWindowRect(pot_hwnd, ctypes.byref(r))
    u32.ShowWindow(pot_hwnd, 9)  # restore if minimized
    time.sleep(0.2)
    u32.SetForegroundWindow(pot_hwnd)
    time.sleep(0.2)
    click(r.left + min(650, (r.right - r.left) // 2), r.top + 14)
    time.sleep(0.35)
    return u32.GetForegroundWindow() == pot_hwnd


def pot_find_g_dialog():
    dlgs = []
    @ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)
    def cb(h, l):
        if u32.IsWindowVisible(h):
            tt = ctypes.create_unicode_buffer(128)
            u32.GetWindowTextW(h, tt, 128)
            if '直接输入移动位置' in tt.value or 'Move' in tt.value:
                r = RECT()
                u32.GetWindowRect(h, ctypes.byref(r))
                dlgs.append({'hwnd': h, 'rect': [r.left, r.top, r.right, r.bottom]})
        return True
    u32.EnumWindows(cb, 0)
    return dlgs[0] if dlgs else None


def pot_read_g_open(dlg):
    edits, btns = [], []

    @ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)
    def ccb(ch, l):
        if not u32.IsWindowVisible(ch):
            return True
        cc = ctypes.create_unicode_buffer(64)
        u32.GetClassNameW(ch, cc, 64)
        cr = RECT()
        u32.GetWindowRect(ch, ctypes.byref(cr))
        rc = [cr.left, cr.top, cr.right, cr.bottom]
        if cc.value == 'Edit':
            buf = ctypes.create_unicode_buffer(256)
            u32.SendMessageW(ch, 0x000D, 255, ctypes.addressof(buf))  # WM_GETTEXT
            edits.append({'rect': rc, 'txt': buf.value, 'hwnd': ch})
        else:
            tt = ctypes.create_unicode_buffer(64)
            u32.GetWindowTextW(ch, tt, 64)
            btns.append({'rect': rc, 'txt': tt.value, 'cls': cc.value})
        return True

    u32.EnumChildWindows(dlg['hwnd'], ccb, 0)
    dr = dlg['rect']
    dw, dh = dr[2] - dr[0], dr[3] - dr[1]
    edit = edits[0] if edits else None
    close_btn = next((b for b in btns if '关闭' in b['txt'] or b['txt'].strip() in ('Close', '&Close')), None)
    go_btn = next((b for b in btns if '定位' in b['txt'] or '移动' in b['txt'] or b['txt'].strip() in ('Go', '&Go')), None)
    # Geometric fallback relative to actual dialog rect (verified on [4831,-370,5239,-50])
    close_c = ((close_btn['rect'][0] + close_btn['rect'][2]) // 2,
               (close_btn['rect'][1] + close_btn['rect'][3]) // 2) if close_btn else (dr[0] + int(0.50 * dw), dr[3] - 25)
    ey = ((edit['rect'][1] + edit['rect'][3]) // 2) if edit else (dr[1] + int(0.31 * dh))
    go_c = ((go_btn['rect'][0] + go_btn['rect'][2]) // 2,
            (go_btn['rect'][1] + go_btn['rect'][3]) // 2) if go_btn else (dr[0] + int(0.84 * dw), ey)
    return {'editText': edit['txt'] if edit else None, 'editCenter': ((edit['rect'][0] + edit['rect'][2]) // 2, ey) if edit else (dr[0] + int(0.48 * dw), ey), 'go': go_c, 'close': close_c}


def pot_open_g(pot_hwnd):
    existing = pot_find_g_dialog()
    if not existing:
        pot_focus(pot_hwnd)
        tap_scan(0x47)  # G with scan code
        time.sleep(0.9)
        existing = pot_find_g_dialog()
    return existing


def pot_g_close():
    d = pot_find_g_dialog()
    if not d:
        return True
    info = pot_read_g_open(d)
    click(info['close'][0], info['close'][1])
    time.sleep(0.5)
    return pot_find_g_dialog() is None  # never use Escape!


def pot_g_read_time(pot_hwnd):
    opened_by_us = pot_find_g_dialog() is None
    d = pot_open_g(pot_hwnd)
    if not d:
        return None
    info = pot_read_g_open(d)
    txt = info['editText']
    if opened_by_us:
        pot_g_close()
    return txt


def pot_g_jump(pot_hwnd, time_str):
    d = pot_open_g(pot_hwnd)
    if not d:
        return False
    info = pot_read_g_open(d)
    click(info['editCenter'][0], info['editCenter'][1])
    time.sleep(0.2)
    combo(0x11, 0x41)  # Ctrl+A
    time.sleep(0.1)
    paste_text(time_str, select_all=False)
    time.sleep(0.2)
    click(info['go'][0], info['go'][1])  # 定位
    time.sleep(0.8)
    pot_g_close()  # 关闭 (never Escape)
    # Verify PotPlayer is actually paused at the target: read G time twice 0.8s apart
    t1 = pot_g_read_time(pot_hwnd)
    time.sleep(0.8)
    t2 = pot_g_read_time(pot_hwnd)
    return {'requested': time_str, 't1': t1, 't2': t2, 'paused': t1 == t2}
'''
