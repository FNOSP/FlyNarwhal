import 'dart:convert';
import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import 'native_library_path.dart';

/// Signs the canonical launch-report payload without exposing the signing key.
///
/// The report API secret is embedded in the private native library as
/// obfuscated shards and never enters Dart memory. Release bundles ship the
/// library next to the executable; development builds have no library and
/// therefore skip launch reporting.
abstract interface class ReportSigner {
  /// Returns the 32-character lowercase-hex MD5 of [canonicalJson] followed by
  /// the embedded report secret, or null when the library was built without a
  /// report secret.
  ///
  /// Throws when the native signer fails.
  String? sign(String canonicalJson);
}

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

/// FFI binding to the private obfuscator library's report signing ABI.
class FfiReportSigner implements ReportSigner {
  FfiReportSigner({DynamicLibrary? library})
    : _library = library ?? DynamicLibrary.open(libraryPath) {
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

    if (_getAbiVersion() != _abiVersion) {
      throw StateError('Unsupported fly_narwhal_obfuscator ABI version');
    }
  }

  static const int _abiVersion = 2;
  static const int _success = 0;
  static const int _bufferTooSmall = -1;
  static const int _notConfigured = -5;
  static const int _signatureLength = 32;

  final DynamicLibrary _library;
  late final _DartGetAbiVersion _getAbiVersion;
  late final _DartSignReport _signReport;
  late final _DartZeroize _zeroizeNative;
  late final _DartLastErrorCode _lastErrorCode;

  @override
  String? sign(String canonicalJson) {
    final payloadBytes = utf8.encode(canonicalJson);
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
      if (probeCode == _notConfigured) return null;
      if (probeCode != _success) throw _signingError(probeCode);
      final requiredLength = outputLengthPointer.value;
      if (requiredLength != _signatureLength) {
        throw StateError('Unexpected fly_narwhal_obfuscator signature length');
      }

      outputPointer = calloc<Uint8>(requiredLength);
      final returnCode = _signReport(
        payloadPointer,
        payloadBytes.length,
        outputPointer,
        requiredLength,
        outputLengthPointer,
      );
      if (returnCode == _notConfigured) return null;
      if (returnCode == _bufferTooSmall) {
        throw StateError(
          'Native report signature buffer size changed during signing',
        );
      }
      if (returnCode != _success ||
          outputLengthPointer.value != requiredLength) {
        throw _signingError(returnCode);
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

  StateError _signingError(int returnCode) {
    final codePointer = _lastErrorCode();
    final code = codePointer == nullptr
        ? 'unknown'
        : codePointer.toDartString();
    return StateError('Report signing failed ($returnCode): $code');
  }

  static String get libraryPath => resolveNativeLibraryPath();
}

ReportSigner? _cachedSigner;
bool _reportedFailure = false;

/// Loads the native report signer once. Returns null when the library is not
/// bundled (development builds) or cannot be initialized.
ReportSigner? tryLoadReportSigner() {
  try {
    return _cachedSigner ??= FfiReportSigner();
  } catch (error) {
    if (!_reportedFailure) {
      _reportedFailure = true;
      debugPrint(
        'Failed to load report signer at ${FfiReportSigner.libraryPath}: $error',
      );
    }
    return null;
  }
}
