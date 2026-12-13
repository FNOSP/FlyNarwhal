/// Process id accessor with a stub for platforms without `dart:io` (web).
///
/// Every log line carries the pid so a single log file that mixes several
/// concurrently running instances stays readable — the app has no
/// single-instance guard, and telling two processes apart from one another's
/// lines is otherwise impossible.
library;

export 'process_id_stub.dart' if (dart.library.io) 'process_id_io.dart';
