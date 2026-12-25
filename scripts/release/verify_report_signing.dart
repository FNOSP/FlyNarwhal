import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:ffi/ffi.dart';

typedef _NativeGetAbiVersion = Uint32 Function();
typedef _DartGetAbiVersion = int Function();
typedef _NativeSignReport = Int32 Function(
  Pointer<Uint8> payload,
  Size payloadLength,
  Pointer<Uint8> output,
  Size capacity,
  Pointer<Size> outputLength,
);
typedef _DartSignReport = int Function(
  Pointer<Uint8> payload,
  int payloadLength,
  Pointer<Uint8> output,
  int capacity,
  Pointer<Size> outputLength,
);
typedef _NativeZeroize = Void Function(Pointer<Uint8> buffer, Size length);
typedef _DartZeroize = void Function(Pointer<Uint8> buffer, int length);
typedef _NativeLastErrorCode = Pointer<Utf8> Function();
typedef _DartLastErrorCode = Pointer<Utf8> Function();

const _expectedAbiVersion = 2;
const _signatureLength = 32;

Future<void> main(List<String> arguments) async {
  if (arguments.length != 1) {
    stderr.writeln(
      'Usage: dart run scripts/release/verify_report_signing.dart <library>',
    );
    exitCode = 64;
    return;
  }

  final library = _ReportSigner(DynamicLibrary.open(arguments.single));
  final payload = _canonicalPayload();
  final signature = library.sign(payload);
  if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(signature)) {
    stderr.writeln('Native signer returned a malformed signature.');
    exitCode = 1;
    return;
  }

  final reportUrl = Platform.environment['REPORT_URL'] ?? '';
  if (reportUrl.isEmpty) {
    stdout.writeln('REPORT_URL is not set; signature computed only.');
    return;
  }

  final body = <String, dynamic>{
    ...jsonDecode(payload) as Map<String, dynamic>,
    'signature': signature,
  };
  final client = HttpClient();
  try {
    final request = await client.postUrl(Uri.parse(reportUrl));
    request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    request.headers.set(
      HttpHeaders.userAgentHeader,
      'FlyNarwhal-CI-ReportVerify',
    );
    final encodedBody = utf8.encode(jsonEncode(body));
    request.contentLength = encodedBody.length;
    request.add(encodedBody);
    final response = await request.close();
    final responseBody = await response.transform(utf8.decoder).join();
    if (response.statusCode != HttpStatus.ok) {
      stderr.writeln(
        'Report server rejected the signed request: '
        'HTTP ${response.statusCode} $responseBody',
      );
      exitCode = 1;
      return;
    }
    final decoded = jsonDecode(responseBody);
    final status = decoded is Map ? decoded['status'] : null;
    if (status != 'success' && status != 'skipped') {
      stderr.writeln('Unexpected report server response: $responseBody');
      exitCode = 1;
      return;
    }
    stdout.writeln('Report server accepted the signed request ($status).');
  } finally {
    client.close(force: true);
  }
}

String _canonicalPayload() {
  final timestamp = DateTime.now().millisecondsSinceEpoch;
  final nonce = List<int>.generate(
    8,
    (_) => Random.secure().nextInt(256),
  ).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
  final sortedBody = <String, dynamic>{
    'cpuModel': 'unknown',
    'deviceId': 'ci-report-verify-$timestamp-$nonce',
    'deviceIdType': 'generated_uuid',
    'gpuModel': 'unknown',
    'gpuType': 'unknown',
    'osArch': 'verify',
    'osName': 'ci',
    'timestamp': timestamp,
    'version': '0.0.0-ci-verify',
  };
  return jsonEncode(sortedBody);
}

final class _ReportSigner {
  _ReportSigner(this._library) {
    _getAbiVersion = _library
        .lookupFunction<_NativeGetAbiVersion, _DartGetAbiVersion>(
          'fnob_get_abi_version',
        );
    _signReport = _library.lookupFunction<_NativeSignReport, _DartSignReport>(
      'fnob_sign_report',
    );
    _zeroizeNative = _library.lookupFunction<_NativeZeroize, _DartZeroize>(
      'fnob_zeroize',
    );
    _lastErrorCode = _library
        .lookupFunction<_NativeLastErrorCode, _DartLastErrorCode>(
          'fnob_last_error_code',
        );
    if (_getAbiVersion() != _expectedAbiVersion) {
      throw StateError('Unsupported fnob ABI version: ${_getAbiVersion()}');
    }
  }

  final DynamicLibrary _library;
  late final _DartGetAbiVersion _getAbiVersion;
  late final _DartSignReport _signReport;
  late final _DartZeroize _zeroizeNative;
  late final _DartLastErrorCode _lastErrorCode;

  String sign(String payload) {
    final payloadBytes = utf8.encode(payload);
    final payloadPointer = calloc<Uint8>(payloadBytes.length);
    final outputLengthPointer = calloc<Size>();
    Pointer<Uint8>? outputPointer;
    try {
      payloadPointer.asTypedList(payloadBytes.length).setAll(0, payloadBytes);
      final probeCode = _signReport(
        payloadPointer,
        payloadBytes.length,
        nullptr,
        0,
        outputLengthPointer,
      );
      if (probeCode != 0) throw _error(probeCode);
      final requiredLength = outputLengthPointer.value;
      if (requiredLength != _signatureLength) {
        throw StateError('Unexpected signature length: $requiredLength');
      }
      outputPointer = calloc<Uint8>(requiredLength);
      final returnCode = _signReport(
        payloadPointer,
        payloadBytes.length,
        outputPointer,
        requiredLength,
        outputLengthPointer,
      );
      if (returnCode != 0 || outputLengthPointer.value != requiredLength) {
        throw _error(returnCode);
      }
      return ascii.decode(outputPointer.asTypedList(requiredLength));
    } finally {
      if (outputPointer != null) {
        _zeroizeNative(outputPointer, outputLengthPointer.value);
        calloc.free(outputPointer);
      }
      _zeroizeNative(payloadPointer, payloadBytes.length);
      calloc.free(payloadPointer);
      calloc.free(outputLengthPointer);
    }
  }

  StateError _error(int code) {
    final pointer = _lastErrorCode();
    final reason = pointer == nullptr ? 'unknown' : pointer.toDartString();
    return StateError('fnob_sign_report failed ($code): $reason');
  }
}
