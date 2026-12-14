import 'package:flutter/foundation.dart' show debugPrint;

import 'wb_signer_bridge_ffi.dart';

WbSigner? _cachedSigner;
bool _reportedFailure = false;

/// Desktop release bundles ship both native ABIs in one library.
/// Development builds may omit the library.
/// Cache only a successful load. The V2 secret must never exist in Dart.
WbSigner? tryLoadWbSigner() {
  try {
    return _cachedSigner ??= FfiWbSigner();
  } catch (error) {
    if (!_reportedFailure) {
      _reportedFailure = true;
      debugPrint(
        'Failed to load white-box signer at ${FfiWbSigner.libraryPath}: $error',
      );
    }
    return null;
  }
}
