"""Persistent Session-1 HTTP Python helper for yoga14s (runs inside interactive user 29385 session).

Deploy to D:\\work\\alpha-spike\\s1_agent.py and start via an Interactive scheduled task
using the REAL Python interpreter full path (NOT WindowsApps python.exe alias):
  C:\\Users\\29385\\AppData\\Roaming\\uv\\python\\cpython-3.12.12-windows-x86_64-none\\pythonw.exe

Listens on http://127.0.0.1:47931/exec (POST raw UTF-8 Python source).
Set _ret in your code to return JSON-serializable data; stdout is captured in `out`.

Design notes (hard-won pitfalls):
  - Every request gets a FRESH globals dict copy so `open`, `RECT` or loop variables defined
    in one call never leak or shadow builtins in later calls.
  - Keyboard SendInput always includes hardware scan code wScan = MapVirtualKeyW(vk, 0):
    pure VK-only keystrokes are silently ignored by PotPlayer (G, F, D, Tab).
  - DPI awareness is set to PerMonitorV2 at startup so coordinates are physical pixels.
  - wbcap_s1() runs wb_cap.exe in Session 1 with 7 separate space-separated argv items
    (outPrefix, anchorX, anchorY, cropX, cropY, cropW, cropH) — do NOT pass ~-joined args
    to wb_cap.exe directly, and never run wb_cap.exe from Session-0 SSH.
"""

import contextlib
import ctypes
import io
import json
import subprocess
import threading
import time
import traceback
from ctypes import wintypes
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

u32 = ctypes.windll.user32
u32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))  # PerMonitorV2
# Explicit 64-bit argtypes for SendMessageW — without this ctypes truncates LPARAM pointers to 32-bit int.
u32.SendMessageW.argtypes = [wintypes.HWND, wintypes.UINT, ctypes.c_size_t, ctypes.c_ssize_t]
u32.SendMessageW.restype = ctypes.c_ssize_t

WB_CAP_EXE = r'D:\work\alpha-spike\wb_cap.exe'


class RECT(ctypes.Structure):
    _fields_ = [('left', wintypes.LONG), ('top', wintypes.LONG), ('right', wintypes.LONG), ('bottom', wintypes.LONG)]


class POINT(ctypes.Structure):
    _fields_ = [('x', wintypes.LONG), ('y', wintypes.LONG)]


class MOUSEINPUT(ctypes.Structure):
    _fields_ = [('dx', wintypes.LONG), ('dy', wintypes.LONG), ('mouseData', wintypes.DWORD),
                ('dwFlags', wintypes.DWORD), ('time', wintypes.DWORD), ('dwExtraInfo', ctypes.c_void_p)]


class KEYBDINPUT(ctypes.Structure):
    _fields_ = [('wVk', wintypes.WORD), ('wScan', wintypes.WORD), ('dwFlags', wintypes.DWORD),
                ('time', wintypes.DWORD), ('dwExtraInfo', ctypes.c_void_p)]


class INPUT_UNION(ctypes.Union):
    _fields_ = [('mi', MOUSEINPUT), ('ki', KEYBDINPUT)]


class INPUT(ctypes.Structure):
    _fields_ = [('type', wintypes.DWORD), ('u', INPUT_UNION)]


def move_abs(x, y):
    inp = INPUT()
    inp.type = 0
    vx = u32.GetSystemMetrics(76)
    vy = u32.GetSystemMetrics(77)
    vw = u32.GetSystemMetrics(78)
    vh = u32.GetSystemMetrics(79)
    inp.u.mi.dx = int((int(x) - vx) * 65535.0 / (vw - 1) + 0.5)
    inp.u.mi.dy = int((int(y) - vy) * 65535.0 / (vh - 1) + 0.5)
    inp.u.mi.dwFlags = 0x0001 | 0x8000 | 0x4000  # MOVE | ABSOLUTE | VIRTUALDESK
    u32.SendInput(1, ctypes.byref(inp), ctypes.sizeof(INPUT))


def mouse_ev(flags):
    inp = INPUT()
    inp.type = 0
    inp.u.mi.dwFlags = flags
    u32.SendInput(1, ctypes.byref(inp), ctypes.sizeof(INPUT))


def click(x, y, double=False):
    move_abs(x, y)
    time.sleep(0.06)
    for _ in range(2 if double else 1):
        mouse_ev(0x0002)
        time.sleep(0.03)
        mouse_ev(0x0004)
        if double:
            time.sleep(0.07)


def key_ev(vk, down=True):
    inp = INPUT()
    inp.type = 1
    inp.u.ki.wVk = vk
    inp.u.ki.wScan = u32.MapVirtualKeyW(vk, 0)
    inp.u.ki.dwFlags = 0 if down else 2  # keep wVk + wScan together (verified on PotPlayer)
    u32.SendInput(1, ctypes.byref(inp), ctypes.sizeof(INPUT))


def key_tap(vk):
    key_ev(vk, True)
    time.sleep(0.04)
    key_ev(vk, False)
    time.sleep(0.06)


# Alias: historically only the scan-code variant worked for PotPlayer.
tap_scan = key_tap


def combo(*vks):
    for v in vks:
        key_ev(v, True)
        time.sleep(0.04)
    for v in reversed(vks):
        key_ev(v, False)
        time.sleep(0.04)


def paste_text(s, select_all=True):
    kernel32 = ctypes.windll.kernel32
    data = (s + '\0').encode('utf-16-le')
    kernel32.GlobalAlloc.restype = ctypes.c_void_p
    kernel32.GlobalAlloc.argtypes = [wintypes.UINT, ctypes.c_size_t]
    kernel32.GlobalLock.restype = ctypes.c_void_p
    kernel32.GlobalLock.argtypes = [ctypes.c_void_p]
    kernel32.GlobalUnlock.argtypes = [ctypes.c_void_p]
    u32.OpenClipboard.argtypes = [wintypes.HWND]
    u32.SetClipboardData.argtypes = [wintypes.UINT, ctypes.c_void_p]
    for _ in range(10):
        if u32.OpenClipboard(None):
            break
        time.sleep(0.05)
    u32.EmptyClipboard()
    h = kernel32.GlobalAlloc(0x2002, len(data))
    p = kernel32.GlobalLock(h)
    ctypes.memmove(p, data, len(data))
    kernel32.GlobalUnlock(h)
    u32.SetClipboardData(13, h)
    u32.CloseClipboard()
    time.sleep(0.15)
    if select_all:
        combo(0x11, 0x41)
        time.sleep(0.08)
    combo(0x11, 0x56)


def wbcap_s1(out_prefix, cx, cy, cw, ch, timeout=30):
    ax, ay = cx + cw // 2, cy + ch // 2
    r = subprocess.run(
        [WB_CAP_EXE, str(out_prefix), str(ax), str(ay), str(cx), str(cy), str(cw), str(ch)],
        capture_output=True, timeout=timeout)
    return {
        'rc': r.returncode,
        'out': r.stdout.decode('utf-8', 'replace')[-300:],
        'err': r.stderr.decode('utf-8', 'replace')[-300:],
    }


BASE_GLOBALS = {
    'json': json, 'time': time, 'ctypes': ctypes, 'subprocess': subprocess, 'wintypes': wintypes,
    'u32': u32, 'RECT': RECT, 'POINT': POINT, 'INPUT': INPUT,
    'move_abs': move_abs, 'mouse_ev': mouse_ev, 'click': click,
    'key_ev': key_ev, 'key_tap': key_tap, 'tap_scan': tap_scan, 'combo': combo,
    'paste_text': paste_text, 'wbcap_s1': wbcap_s1, 'WB_CAP_EXE': WB_CAP_EXE,
}


EXEC_LOCK = threading.Lock()  # serialize mouse/keyboard actions; never let concurrent scripts fight


class Handler(BaseHTTPRequestHandler):
    def _reply(self, code, payload):
        data = json.dumps(payload, ensure_ascii=True).encode('utf-8')
        self.send_response(code)
        self.send_header('Content-Type', 'application/json; charset=utf-8')
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        # Liveness check that NEVER waits on EXEC_LOCK (works even if an exec call is stuck).
        self._reply(200, {'ok': True, 'busy': EXEC_LOCK.locked()})

    def do_POST(self):
        if not EXEC_LOCK.acquire(blocking=False):
            self._reply(409, {'ok': False, 'err': 'S1_AGENT_BUSY: a previous /exec request is still running. '
                                                 'Use bounded timeouts in your code; check GET / for busy state.'})
            return
        try:
            length = int(self.headers.get('Content-Length', '0'))
            body = self.rfile.read(length).decode('utf-8')
            buf = io.StringIO()
            # Fresh namespace per request: no cross-request variable or builtin shadowing leaks.
            ns = dict(BASE_GLOBALS)
            ns['_ret'] = None
            try:
                with contextlib.redirect_stdout(buf):
                    exec(compile(body, '<s1_agent>', 'exec'), ns, ns)
                payload = {'ok': True, 'out': buf.getvalue(), 'result': ns.get('_ret')}
            except Exception:
                payload = {'ok': False, 'err': traceback.format_exc(), 'out': buf.getvalue()}
        finally:
            EXEC_LOCK.release()
        self._reply(200, payload)

    def log_message(self, *args):
        pass


if __name__ == '__main__':
    ThreadingHTTPServer(('127.0.0.1', 47931), Handler).serve_forever()
