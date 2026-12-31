// Persistent VM Service WebSocket bridge for FlyNarwhal probe commands.
// Usage (from Session-1 Python, NOT Session-0 for wb_cap steps — VM WebSocket itself works anywhere):
//   spawn: node D:\work\win-native-src\ws_bridge.js
//   stdin lines:  seek <positionMs> <settleMs>
//                 probe <name> <command> <jsonArgs>
//                 quit
//   stdout lines: READY | OK <json> | ERR <message>
//
// Why a persistent bridge: spawning probe.js per seek via SSH costs several seconds of process +
// VM service discovery overhead. This process connects ONCE and resolves positionUs accurately
// (unwrapping the outer {ok, data} wrapper that probe commands return).
const fs = require('fs');
const path = require('path');
const readline = require('readline');

const REMOTE_WORK = 'D:\\work\\win-native-src';
const LOG_NAMES = ['fly_run.log', 'app_out.log', 'app_err.log', 'app_err2.log'];

function findVmUrl() {
  const logs = [];
  for (const name of LOG_NAMES) {
    const p = path.join(REMOTE_WORK, name);
    try {
      const st = fs.statSync(p);
      logs.push({ p, mtime: st.mtimeMs });
    } catch (_) {}
  }
  logs.sort((a, b) => b.mtime - a.mtime);
  for (const { p } of logs) {
    const txt = fs.readFileSync(p, 'utf8');
    const m = [...txt.matchAll(/http:\/\/127\.0\.0\.1:\d+\/[A-Za-z0-9_=-]+\//g)];
    if (m.length) return m[m.length - 1][0];
  }
  throw new Error('No VM service URL found in fly_run.log / app_out.log / app_err.log');
}

const wsUrl = findVmUrl().replace('http://', 'ws://').replace(/\/$/, '') + '/ws';
const ws = new WebSocket(wsUrl);
setTimeout(() => {
  if (ws.readyState !== 1) {
    process.stdout.write('ERR ws connect timeout after 10s: ' + wsUrl + '\n');
    setTimeout(() => process.exit(4), 100);
  }
}, 10000).unref();
let seq = 0;
const pending = new Map();

ws.addEventListener('message', (ev) => {
  const msg = JSON.parse(typeof ev.data === 'string' ? ev.data : ev.data.toString());
  if (msg.id !== undefined && pending.has(String(msg.id))) {
    const p = pending.get(String(msg.id));
    pending.delete(String(msg.id));
    if (msg.error) p.reject(new Error(JSON.stringify(msg.error)));
    else p.resolve(msg.result);
  }
});

const CALL_TIMEOUT_MS = 12000;

function call(method, params = {}) {
  return new Promise((resolve, reject) => {
    const id = String(++seq);
    const timer = setTimeout(() => {
      pending.delete(id);
      reject(new Error('VM call timed out after ' + CALL_TIMEOUT_MS + 'ms: ' + method));
    }, CALL_TIMEOUT_MS);
    pending.set(id, {
      resolve: (v) => { clearTimeout(timer); resolve(v); },
      reject: (e) => { clearTimeout(timer); reject(e); },
    });
    ws.send(JSON.stringify({ jsonrpc: '2.0', id, method, params }));
  });
}

async function probe(name, command, args = {}) {
  const r = await call('ext.fly.probe', {
    isolateId: global.__iso,
    name,
    command,
    arguments: JSON.stringify(args || {}),
  });
  const raw = r && r.value !== undefined ? r.value : r;
  const obj = typeof raw === 'string' ? JSON.parse(raw) : raw;
  return obj && obj.data && typeof obj.data === 'object' ? obj.data : obj;
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

ws.addEventListener('close', () => {
  process.stdout.write('ERR websocket closed by peer\n');
  setTimeout(() => process.exit(2), 100);
});

ws.addEventListener('open', async () => {
  try {
  const vm = await call('getVM');
  global.__iso = (vm.isolates.find((i) => i.name === 'main') || vm.isolates[0]).id;
  const rl = readline.createInterface({ input: process.stdin });
  let chain = Promise.resolve();
  rl.on('line', (line) => {
    chain = chain.then(async () => {
      const trimmed = line.trim();
      const firstSp = trimmed.indexOf(' ');
      const cmd = firstSp < 0 ? trimmed : trimmed.slice(0, firstSp);
      const rest = firstSp < 0 ? '' : trimmed.slice(firstSp + 1).trim();
      try {
        if (cmd === 'seek') {
          const sp = rest.split(/\s+/);
          const t = parseInt(sp[0], 10);
          const settle = parseInt(sp[1] || '1500', 10);
          await probe('nativeOverlay', 'pause', {});
          await probe('nativeOverlay', 'seek', { positionMs: t });
          await probe('nativeOverlay', 'pause', {});
          await sleep(settle);
          const d = await probe('nativeOverlay', 'diagnostics', {});
          process.stdout.write('OK ' + JSON.stringify({
            ms: d.positionUs ? d.positionUs / 1000 : null,
            playing: d.playing,
            endVis: d.isPlaybackEndVisible,
            ovActive: d.nativeOverlayActive,
            outputTransfer: d.windowsOverlay && d.windowsOverlay.outputTransfer,
          }) + '\n');
        } else if (cmd === 'probe') {
          const m = rest.match(/^(\S+)\s+(\S+)\s*([\s\S]*)$/);
          if (!m) throw new Error('probe needs <name> <command> [jsonArgs]');
          const r = await probe(m[1], m[2], JSON.parse(m[3] || '{}'));
          process.stdout.write('OK ' + JSON.stringify(r) + '\n');
        } else if (cmd === 'quit') {
          process.exit(0);
        } else {
          process.stdout.write('ERR unknown cmd ' + cmd + '\n');
        }
      } catch (e) {
        process.stdout.write('ERR ' + String((e && e.message) || e) + '\n');
      }
    });
  });
  process.stdout.write('READY\n');
  } catch (e) {
    process.stdout.write('ERR init failed: ' + String((e && e.message) || e) + '\n');
    setTimeout(() => process.exit(3), 100);
  }
});

ws.addEventListener('error', (e) => {
  process.stderr.write('WS error: ' + String(e.message || e) + '\n');
});
