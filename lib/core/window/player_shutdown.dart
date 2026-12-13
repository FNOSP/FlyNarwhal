import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' show AppExitResponse;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';

/// Keeps mpv wakeup callbacks from outliving the macOS Dart runtime.
abstract final class PlayerShutdown {
  static final _active = Set<Player>.identity();
  static final _releases = Expando<Future<void>>();
  static Future<void>? _draining;
  static bool get _enabled => !kIsWeb && Platform.isMacOS;

  static void install() {
    if (!_enabled) return;
    AppLifecycleListener(
      onExitRequested: () async {
        try {
          await drain();
          return AppExitResponse.exit;
        } catch (error, stack) {
          FlutterError.reportError(
            FlutterErrorDetails(exception: error, stack: stack),
          );
          return AppExitResponse.cancel;
        }
      },
    );
  }

  static Player? create(PlayerConfiguration configuration) {
    if (_draining != null) return null;
    final player = Player(configuration: configuration);
    if (_enabled) _active.add(player);
    return player;
  }

  static Future<void> release(Player? player) {
    if (player == null) return Future.value();
    if (!_enabled) return player.dispose();
    return _releases[player] ??= Future<void>.microtask(player.dispose)
        .then((_) {
          _active.remove(player);
        });
  }

  static Future<void> drain() {
    if (!_enabled) return Future.value();
    return _draining ??= _finish();
  }

  static Future<void> _finish() async {
    try {
      await Future.wait(_active.toList().map(release))
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      _draining = null;
      rethrow;
    }
  }
}
