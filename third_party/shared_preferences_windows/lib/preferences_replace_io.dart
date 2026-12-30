import 'dart:ffi';
import 'dart:io' as io;

import 'package:ffi/ffi.dart';
import 'package:file/file.dart';
import 'package:file/local.dart';

typedef _MoveNative = Int32 Function(Pointer<Utf16>, Pointer<Utf16>, Uint32);
typedef _Move = int Function(Pointer<Utf16>, Pointer<Utf16>, int);
typedef _ErrorNative = Uint32 Function();
typedef _Error = int Function();

/// Does not delete the destination first. Windows uses MoveFileExW with
/// REPLACE_EXISTING | WRITE_THROUGH. This is not a power-loss durability promise
/// for every filesystem/volume; NTFS and sharing-error behavior need Win tests.
void replacePreferencesFile(File stage, File destination) {
  if (!io.Platform.isWindows || stage.fileSystem is! LocalFileSystem) {
    stage.renameSync(destination.path);
    return;
  }
  final kernel = DynamicLibrary.open('kernel32.dll');
  final move = kernel.lookupFunction<_MoveNative, _Move>('MoveFileExW');
  final lastError = kernel.lookupFunction<_ErrorNative, _Error>('GetLastError');
  final source = stage.absolute.path.toNativeUtf16();
  final target = destination.absolute.path.toNativeUtf16();
  try {
    if (move(source, target, 0x1 | 0x8) == 0) {
      final code = lastError();
      throw FileSystemException(
        'MoveFileExW failed',
        destination.path,
        OSError('Windows replacement failed', code),
      );
    }
  } finally {
    calloc.free(source);
    calloc.free(target);
  }
}
