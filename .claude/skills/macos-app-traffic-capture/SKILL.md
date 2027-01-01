---
name: macos-app-traffic-capture
description: 在 macOS 上抓取飞牛播放器（/Applications/Runner.app，com.trim.media.ios）等不读系统代理的应用的网络请求。用 mitmproxy + Clash Verge（mihomo）TUN 按 IP 把目标 NAS 流量劫持到 mitmproxy，还原后产出脱敏的请求/响应。适用于「抓飞牛播放器」「分析飞牛播放器请求」「看下载/播放发什么」。
argument-hint: "<目标 NAS IP> [要观察的动作]"
---

# 捕获 macOS 上的飞牛播放器请求

飞牛播放器是一个 WrappedBundle：外层 `/Applications/Runner.app` 里包着 `Wrapper/Runner.app/Runner`（bundle id `com.trim.media.ios`，从 `/private/var/folders/.../Runner.app` 运行）。
它**不读系统代理、也不读 HTTP_PROXY 环境变量**——单靠 `networksetup` 或 `--env HTTP_PROXY` 都抓不到。必须让本机流量在 IP 层被劫持到 mitmproxy。

整体链路：

```
飞牛播放器 ──(真实目的 IP)──► Clash Verge 的 mihomo TUN
                                   │ 规则匹配 IP-CIDR,<NAS>/32 → proxy mitm-fn(http 127.0.0.1:8899)
                                   ▼
                       mitmproxy :8899 ──► NAS :7778
                       (addon 把请求/响应写 /tmp/fn-capture/requests.jsonl，敏感头打码)
```

mitmproxy 自己连 NAS 会再次命中同一条规则，所以必须加 `PROCESS-NAME,Python,DIRECT` 让 mitmproxy 直连，否则会 502 打转。

> 注意：`$ARGUMENTS` 里的 NAS 地址 / 本机网卡名 / socket 路径都可能变化。每一步先自检，别硬编码一次性值。抓到的账号、token、密码只留在 `/tmp`，不回显、不写进仓库。

## 1. 准备 mitmproxy（一次性，约 3 分钟）

```bash
python3 -m venv ~/.fn-mitm-venv
~/.fn-mitm-venv/bin/pip install -q -i https://pypi.tuna.tsinghua.edu.cn/simple mitmproxy
~/.fn-mitm-venv/bin/mitmdump --version
```

（本机已有 `~/.fn-mitm-venv`，可直接复用。）

写 addon 到 `/tmp/fn-capture/addon.py`：

```python
import json, datetime
from mitmproxy import http

LOG = "/tmp/fn-capture/requests.jsonl"
TARGET = "101.132.227.10"          # 改成你的 NAS IP

def redact(headers):
    out = {}
    for k, v in headers.items():
        if k.lower() in ("authorization", "cookie", "authx", "x-trim-token"):
            out[k] = v[:16] + "..." if len(v) > 16 else "***"
        else:
            out[k] = v
    return out

def writeline(obj):
    with open(LOG, "a", encoding="utf-8") as f:
        f.write(json.dumps(obj, ensure_ascii=False) + "\n")

def request(flow: http.HTTPFlow):
    if TARGET not in flow.request.pretty_host:
        return
    body = flow.request.get_text(strict=False) or ""
    writeline({"t": datetime.datetime.now().strftime("%H:%M:%S"),
               "kind": "req", "method": flow.request.method,
               "url": flow.request.pretty_url,
               "headers": redact(flow.request.headers), "body": body[:4000]})

def response(flow: http.HTTPFlow):
    if TARGET not in flow.request.pretty_host:
        return
    body = flow.response.get_text(strict=False) or ""
    writeline({"t": datetime.datetime.now().strftime("%H:%M:%S"),
               "kind": "resp", "method": flow.request.method,
               "url": flow.request.pretty_url, "status": flow.response.status_code,
               "headers": redact(flow.response.headers), "body": body[:2000]})
```

启动（监听 8899；日志和 jsonl 都在 `/tmp/fn-capture/`）：

```bash
rm -f /tmp/fn-capture/requests.jsonl
~/.fn-mitm-venv/bin/mitmdump -q --listen-host 127.0.0.1 --listen-port 8899 \
  -s /tmp/fn-capture/addon.py > /tmp/fn-capture/mitm.log 2>&1 &
sleep 2; lsof -nP -iTCP:8899 -sTCP:LISTEN | tail -1
```

## 2. 从 Clash Verge 的 mihomo 动态注入代理 + 规则（有 root 服务）

本机 Clash Verge 以 root 服务运行，控制口是 Unix socket：

```bash
ls -la /var/run/clash-verge-service/users/501/verge-mihomo.sock
```

1. 读当前生效配置并备份：

```bash
SRC="$HOME/Library/Application Support/io.github.clash-verge-rev.clash-verge-rev/clash-verge.yaml"
cp "$SRC" /tmp/fn-capture/clash-verge.yaml.bak
```

2. 生成注入版（在 `proxies:` 头部插一个 `mitm-fn` http 代理；在 `rules:` 最前面插两条规则，**顺序敏感**）：

```bash
python3 - <<'PY'
src = "/Users/jankinwu/Library/Application Support/io.github.clash-verge-rev.clash-verge-rev/clash-verge.yaml"
txt = open(src, encoding="utf-8").read()
if "mitm-fn" not in txt:
    # 在 proxies: 下第一个代理前插入
    import re
    txt = re.sub(r"(?m)^proxies:\s*\n", "proxies:\n- name: mitm-fn\n  type: http\n  server: 127.0.0.1\n  port: 8899\n", txt, count=1)
if "PROCESS-NAME,Python" not in txt:
    txt = txt.replace("rules:\n", "rules:\n- PROCESS-NAME,Python,DIRECT\n- IP-CIDR,101.132.227.10/32,mitm-fn,no-resolve\n", 1)
open("/tmp/fn-capture/mihomo-mitm.yaml", "w", encoding="utf-8").write(txt)
print("injected:", "mitm-fn" in txt, "PROCESS-NAME,Python" in txt)
PY
```

3. 通过 Unix socket 调 mihomo REST API：`PUT /configs?force=true` 传 `{"payload": yaml}` 热加载，再开 TUN：

```bash
python3 - <<'PY'
import json, http.client, socket
SOCK = "/var/run/clash-verge-service/users/501/verge-mihomo.sock"
class Conn(http.client.HTTPConnection):
    def __init__(self): super().__init__('localhost')
    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX); self.sock.connect(SOCK)
cfg = open("/tmp/fn-capture/mihomo-mitm.yaml", encoding="utf-8").read()
c = Conn(); c.request("PUT", "/configs?force=true", body=json.dumps({"payload": cfg}),
                      headers={"Content-Type": "application/json"}); print("reload", c.getresponse().status)
c = Conn(); c.request("PATCH", "/configs", body=json.dumps({"tun": {"enable": True}}),
                      headers={"Content-Type": "application/json"}); print("tun", c.getresponse().status)
PY
```

检查：

```bash
S=/var/run/clash-verge-service/users/501/verge-mihomo.sock
curl -sS -m 3 --unix-socket $S http://localhost/proxies | python3 -c "import json,sys;print('mitm-fn' in json.load(sys.stdin)['proxies'])"
curl -sS -m 3 --unix-socket $S http://localhost/configs | python3 -c "import json,sys;d=json.load(sys.stdin);print('mode',d.get('mode'),'tun',d['tun']['enable'])"
curl -sS -m 6 -x http://127.0.0.1:8899 -o /dev/null -w "mitm->7778: %{http_code}\n" http://101.132.227.10:7778/
```

最后一条应返回 200/302 之类（不是 502），说明 mitmproxy 直连链通了。

## 3. 重启飞牛播放器（可选：带环境变量启动）

规则是 IP 级的，播放器不读代理也没关系。但为了让它重启后走新链，干脆杀掉旧进程再起：

```bash
pgrep -fl "Wrapper/Runner.app/Runner" | head -3
kill -TERM <pid>; sleep 2
open -a "/Applications/Runner.app"
```

（也可以显式注入环境变量，虽然它不读：`open -a "/Applications/Runner.app" --env HTTP_PROXY=http://127.0.0.1:8899 --env HTTPS_PROXY=http://127.0.0.1:8899`。）

## 4. 让用户操作，你轮询日志

告诉用户：“请打开某片 → 下载原画 / 播放某某 → 完成后告诉我”。你这边持续看：

```bash
tail -5 /tmp/fn-capture/requests.jsonl | cut -c1-300
```

真实请求里已经能看到 `PUT /v/api/v1/download/task` 的 body（比如这次就是这么发现飞牛播放器比 FlyNarwhal 多传了 `"type":1`）。如果日志没动静：

- 看 `/tmp/fn-capture/mitm.log` 有没有 TLS 握手错误（证书）或 `[Errno 61]` 拒绝；
- `curl --unix-socket $S http://localhost/connections | python3 -c ...` 看进程和链（`chains` 是否走 `mitm-fn`）；
- 确认 TUN 打开后 `route -n get 101.132.227.10` 走的是 utun 网卡；
- 确认 `PROCESS-NAME,Python,DIRECT` 在规则最前面，否则 mitmproxy→NAS 会自己咬自己（502）。

## 5. 结束：必须完整还原

按顺序恢复（顺序不重要，但都要做）：

1. 还原 mihomo 配置，然后关 TUN（`Conn` 定义同第 2 步）：

```bash
python3 - <<'PY'
import json, http.client, socket
SOCK = "/var/run/clash-verge-service/users/501/verge-mihomo.sock"
class Conn(http.client.HTTPConnection):
    def __init__(self): super().__init__('localhost')
    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX); self.sock.connect(SOCK)
cfg = open("/tmp/fn-capture/clash-verge.yaml.bak", encoding="utf-8").read()
c = Conn(); c.request("PUT", "/configs?force=true", body=json.dumps({"payload": cfg}),
                      headers={"Content-Type": "application/json"}); print("restore", c.getresponse().status)
c = Conn(); c.request("PATCH", "/configs", body=json.dumps({"tun": {"enable": False}}),
                      headers={"Content-Type": "application/json"}); print("tun off", c.getresponse().status)
PY
```

2. 停 mitmproxy：`pkill -f 'mitmdump.*8899'`。
3. 若你动过系统代理 / PAC，恢复它（macOS 常见是 PAC 自动代理）：

```bash
networksetup -setwebproxystate Wi-Fi off
networksetup -setsecurewebproxystate Wi-Fi off
networksetup -setautoproxystate Wi-Fi on
networksetup -setautoproxyurl Wi-Fi "http://127.0.0.1:64892/commands/pac"   # 按备份值
```

4. 如果之前用 `open --env` 带环境变量起过播放器，再杀一次并普通 `open -a /Applications/Runner.app`，避免残留 HTTP_PROXY。
5. 确认清理干净：

```bash
curl -sS -m 3 --unix-socket $S http://localhost/configs | python3 -c "import json,sys;d=json.load(sys.stdin);print('mode',d.get('mode'),'tun',d['tun']['enable'])"
curl -sS -m 3 --unix-socket $S http://localhost/proxies | python3 -c "import json,sys;print('mitm-fn:', 'mitm-fn' in json.load(sys.stdin)['proxies'])"
pkill -f 'mitmdump.*8899' 2>/dev/null; echo cleaned
```

6. 清掉中间文件（含登录/请求日志）：

```bash
rm -rf /tmp/fn-capture   # 或保留 requests.jsonl 供后续分析，自行决定
```

**收尾自查**：`tun` 回到原来的状态（通常 `false`）；`mitm-fn` 不在 proxies 里；8899 端口没人听。

## 6. 分析请求（可复现的小工具）

`/tmp/fn-capture/requests.jsonl` 每行一条。用 jq / python 按 URL 过滤，重点看 `download/task` 这类写接口的 `body`：

```bash
python3 - <<'PY'
import json
for line in open("/tmp/fn-capture/requests.jsonl", encoding="utf-8"):
    d = json.loads(line)
    if "download/task" in d["url"] or "play" in d["url"]:
        print(d["kind"], d["method"], d["url"][:110])
        if d["kind"] == "req" and d["body"]:
            print("   body:", d["body"][:500])
PY
```

注意：

- 若请求体里是 `multipart` 或二进制，`get_text(strict=False)` 可能乱码，只当存在性参考。
- 轮询类接口（`taskProgress`）会大量刷屏，统计时按 URL 去重。
- 暂停/关闭下载这类纯客户端操作**不会**有网络请求，抓不到属正常。

## 7. 已知踩坑

- **飞牛播放器不读系统代理**。改 `networksetup` 白忙；必须 TUN + 规则。
- **mitmproxy→NAS 自环（502）**：加 `PROCESS-NAME,Python,DIRECT`。进程名是 `Python`（mitmproxy 的 python）。
- **播放器进程被系统回收后临时目录消失**：包装目录在 `/private/var/folders/.../X/.../Runner.app`；改用 `/Applications/Runner.app` 重新 `open`。
- **改 Clash Verge 的 `config.yaml`**（应用配置）不等于改 `clash-verge.yaml`（clash 内核运行配置）；要改后者并走 API 热加载。
- **mihomo socket 没有 `Authorization` 头也能用**（本机），但如果接口返回 401，检查是不是开了 secret。
- **不要在对话里回显账号/token/密码**；addon 已把 authorization/cookie/authx 打码。
- 全部清完后，如果用户装着 FlyNarwhal 自己还有登录态，读 `~/Library/Preferences/com.jankinwu.flyNarwhal.plist` 可解锁 FlyNarwhal 登录历史（FNPW 信封），但同样只留在本地，不要回显。
