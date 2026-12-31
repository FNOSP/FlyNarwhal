import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Repository root derived from scripts/libmpv/libmpv_common.dart.
String repoRootPath() {
  return File.fromUri(Platform.script).absolute.parent.parent.parent.path;
}

String lockFilePath() {
  return '${repoRootPath()}/scripts/libmpv/libmpv.lock.json';
}

Map<String, dynamic> loadLibmpvLock() {
  final text = File(lockFilePath()).readAsStringSync();
  return json.decode(text) as Map<String, dynamic>;
}

String sha256Of(String path) {
  final file = File(path).openSync();
  try {
    final hasher = _Sha256();
    final buffer = Uint8List(1024 * 1024);
    var read = file.readIntoSync(buffer);
    while (read > 0) {
      hasher.add(buffer, read);
      read = file.readIntoSync(buffer);
    }
    return hasher.digestHex();
  } finally {
    file.closeSync();
  }
}

class _Sha256 {
  static const _k = <int>[
    0x428a2f98,
    0x71374491,
    0xb5c0fbcf,
    0xe9b5dba5,
    0x3956c25b,
    0x59f111f1,
    0x923f82a4,
    0xab1c5ed5,
    0xd807aa98,
    0x12835b01,
    0x243185be,
    0x550c7dc3,
    0x72be5d74,
    0x80deb1fe,
    0x9bdc06a7,
    0xc19bf174,
    0xe49b69c1,
    0xefbe4786,
    0x0fc19dc6,
    0x240ca1cc,
    0x2de92c6f,
    0x4a7484aa,
    0x5cb0a9dc,
    0x76f988da,
    0x983e5152,
    0xa831c66d,
    0xb00327c8,
    0xbf597fc7,
    0xc6e00bf3,
    0xd5a79147,
    0x06ca6351,
    0x14292967,
    0x27b70a85,
    0x2e1b2138,
    0x4d2c6dfc,
    0x53380d13,
    0x650a7354,
    0x766a0abb,
    0x81c2c92e,
    0x92722c85,
    0xa2bfe8a1,
    0xa81a664b,
    0xc24b8b70,
    0xc76c51a3,
    0xd192e819,
    0xd6990624,
    0xf40e3585,
    0x106aa070,
    0x19a4c116,
    0x1e376c08,
    0x2748774c,
    0x34b0bcb5,
    0x391c0cb3,
    0x4ed8aa4a,
    0x5b9cca4f,
    0x682e6ff3,
    0x748f82ee,
    0x78a5636f,
    0x84c87814,
    0x8cc70208,
    0x90befffa,
    0xa4506ceb,
    0xbef9a3f7,
    0xc67178f2,
  ];

  final List<int> _h = <int>[
    0x6a09e667,
    0xbb67ae85,
    0x3c6ef372,
    0xa54ff53a,
    0x510e527f,
    0x9b05688c,
    0x1f83d9ab,
    0x5be0cd19,
  ];
  final Uint8List _block = Uint8List(64);
  final Uint32List _w = Uint32List(64);
  int _blockLen = 0;
  int _totalBytes = 0;

  static int _rotr(int x, int n) => ((x >>> n) | (x << (32 - n))) & 0xffffffff;

  void add(Uint8List data, int length) {
    for (var i = 0; i < length; i++) {
      _block[_blockLen++] = data[i];
      _totalBytes++;
      if (_blockLen == 64) {
        _compress();
        _blockLen = 0;
      }
    }
  }

  String digestHex() {
    final bitLenLo = (_totalBytes * 8) & 0xffffffff;
    final bitLenHi = ((_totalBytes * 8) ~/ 0x100000000) & 0xffffffff;
    _block[_blockLen++] = 0x80;
    if (_blockLen > 56) {
      while (_blockLen < 64) {
        _block[_blockLen++] = 0;
      }
      _compress();
      _blockLen = 0;
    }
    while (_blockLen < 56) {
      _block[_blockLen++] = 0;
    }
    _block[56] = (bitLenHi >>> 24) & 0xff;
    _block[57] = (bitLenHi >>> 16) & 0xff;
    _block[58] = (bitLenHi >>> 8) & 0xff;
    _block[59] = bitLenHi & 0xff;
    _block[60] = (bitLenLo >>> 24) & 0xff;
    _block[61] = (bitLenLo >>> 16) & 0xff;
    _block[62] = (bitLenLo >>> 8) & 0xff;
    _block[63] = bitLenLo & 0xff;
    _compress();

    final sb = StringBuffer();
    for (final h in _h) {
      sb.write(h.toRadixString(16).padLeft(8, '0'));
    }
    return sb.toString();
  }

  void _compress() {
    for (var i = 0; i < 16; i++) {
      final j = i * 4;
      _w[i] =
          ((_block[j] << 24) |
              (_block[j + 1] << 16) |
              (_block[j + 2] << 8) |
              _block[j + 3]) &
          0xffffffff;
    }
    for (var i = 16; i < 64; i++) {
      final s0 =
          _rotr(_w[i - 15], 7) ^ _rotr(_w[i - 15], 18) ^ (_w[i - 15] >>> 3);
      final s1 =
          _rotr(_w[i - 2], 17) ^ _rotr(_w[i - 2], 19) ^ (_w[i - 2] >>> 10);
      _w[i] = (_w[i - 16] + s0 + _w[i - 7] + s1) & 0xffffffff;
    }
    var a = _h[0], b = _h[1], c = _h[2], d = _h[3];
    var e = _h[4], f = _h[5], g = _h[6], h = _h[7];
    for (var i = 0; i < 64; i++) {
      final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
      final ch = (e & f) ^ ((~e & 0xffffffff) & g);
      final t1 = (h + s1 + ch + _k[i] + _w[i]) & 0xffffffff;
      final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final t2 = (s0 + maj) & 0xffffffff;
      h = g;
      g = f;
      f = e;
      e = (d + t1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & 0xffffffff;
    }
    _h[0] = (_h[0] + a) & 0xffffffff;
    _h[1] = (_h[1] + b) & 0xffffffff;
    _h[2] = (_h[2] + c) & 0xffffffff;
    _h[3] = (_h[3] + d) & 0xffffffff;
    _h[4] = (_h[4] + e) & 0xffffffff;
    _h[5] = (_h[5] + f) & 0xffffffff;
    _h[6] = (_h[6] + g) & 0xffffffff;
    _h[7] = (_h[7] + h) & 0xffffffff;
  }
}

/// Parses "2.7" -> 2 * 65536 + 7 style comparison tuple; returns >=0 if a >= b.
int compareVersionStrings(String a, String b) {
  final pa = a.split('.').map(int.parse).toList();
  final pb = b.split('.').map(int.parse).toList();
  for (var i = 0; i < 2; i++) {
    final va = i < pa.length ? pa[i] : 0;
    final vb = i < pb.length ? pb[i] : 0;
    if (va != vb) return va - vb;
  }
  return 0;
}

Never failLibmpv(String message) {
  stderr.writeln('[libmpv] ERROR: $message');
  exit(1);
}

void infoLibmpv(String message) {
  stdout.writeln('[libmpv] $message');
}

void downloadFile(String url, String destPath) {
  final tmpPath = '$destPath.part';
  final urls = <String>[
    url,
    'https://ghfast.top/$url',
    'https://gh-proxy.com/$url',
  ];
  Object? lastError;
  for (final candidate in urls) {
    final tmpFile = File(tmpPath);
    if (tmpFile.existsSync()) tmpFile.deleteSync();
    infoLibmpv('Downloading $candidate');
    final result = Process.runSync('curl', [
      '--http1.1',
      '-fL',
      '-sS',
      '--connect-timeout',
      '20',
      '--max-time',
      '300',
      '--speed-limit',
      '10240',
      '--speed-time',
      '20',
      '-o',
      tmpPath,
      candidate,
    ]);
    if (result.exitCode == 0 &&
        tmpFile.existsSync() &&
        tmpFile.lengthSync() > 0) {
      tmpFile.renameSync(destPath);
      return;
    }
    lastError = result.stderr.toString().trim();
    infoLibmpv('Mirror/source failed (exit ${result.exitCode}): $lastError');
  }
  failLibmpv('All download sources failed for $url: $lastError');
}
