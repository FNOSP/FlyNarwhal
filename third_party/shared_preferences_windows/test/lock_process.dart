// Standalone child process: exercises actual OS handles, not MemoryFileSystem.
import 'dart:convert';
import 'dart:io';
import 'package:file/local.dart';
import 'package:shared_preferences_windows/preferences_transaction.dart';

Future<void> main(List<String> args) async {
  const fs = LocalFileSystem();
  final file = fs.file(args[1]);
  await PreferencesTransaction.run(() async {
    await PreferencesTransaction.current!.acquire(file);
    stdout.writeln('locked');
    if (args[0] == 'hold') {
      await stdin.first;
    } else {
      final values = file.existsSync()
          ? jsonDecode(file.readAsStringSync()) as Map<String, dynamic>
          : <String, dynamic>{};
      await Future<void>.delayed(const Duration(milliseconds: 20));
      values[args[2]] = true;
      file.writeAsStringSync(jsonEncode(values), flush: true);
    }
  });
}
