import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/scheduler.dart';

/// Enabled only by the driver entry (lib/driver_main.dart) so automated
/// flutter_driver taps have time to reach hover-shown flyouts before they
/// auto-hide. Production builds keep the regular short hide delay.
bool kDriverTestMode = false;

typedef DriverProbeHandler = FutureOr<Object?> Function(
  String command,
  Map<String, Object?> arguments,
);

/// Registry of named in-app probes callable from VM Service `evaluate`.
/// Populated only when [kDriverTestMode] is true.
final Map<String, DriverProbeHandler> driverProbeHandlers =
    <String, DriverProbeHandler>{};

bool _driverExtensionsRegistered = false;

/// Registers VM Service extensions (`ext.fly.probe`) so test harnesses can
/// invoke [driverProbeHandlers] without needing a kernel compilation service
/// (works on direct binary launch and in profile builds).
void ensureDriverTestExtensions() {
  if (_driverExtensionsRegistered || !kDriverTestMode) return;
  _driverExtensionsRegistered = true;
  developer.registerExtension('ext.fly.probe', (
    method,
    parameters,
  ) async {
    final raw = await driverInvokeProbeJson(
      parameters['name'] ?? '',
      parameters['command'] ?? '',
      parameters['arguments'] ?? '{}',
    );
    return developer.ServiceExtensionResponse.result(raw);
  });
}

/// Invokes a registered probe and returns a JSON-encoded envelope string so a
/// single VM Service `evaluate` call can retrieve the structured result.
Future<String> driverInvokeProbeJson(
  String name,
  String command,
  String argumentsJson,
) async {
  try {
    final handler = driverProbeHandlers[name];
    if (handler == null) {
      return jsonEncode(<String, Object?>{
        'ok': false,
        'error': 'No driver probe registered for "$name"',
      });
    }
    final decoded = argumentsJson.trim().isEmpty
        ? const <String, Object?>{}
        : (jsonDecode(argumentsJson) as Map).map(
            (key, value) => MapEntry(key.toString(), value),
          );
    final result = await handler(command, decoded);
    return jsonEncode(<String, Object?>{'ok': true, 'data': result});
  } catch (error, stackTrace) {
    return jsonEncode(<String, Object?>{
      'ok': false,
      'error': error.toString(),
      'stack': stackTrace.toString(),
    });
  }
}

class DriverFrameTimingProbe {
  DriverFrameTimingProbe._();

  static final DriverFrameTimingProbe instance = DriverFrameTimingProbe._();

  final List<FrameTiming> _timings = <FrameTiming>[];
  Stopwatch? _stopwatch;
  bool _collecting = false;

  void _onTimings(List<FrameTiming> timings) {
    if (_collecting) {
      _timings.addAll(timings);
    }
  }

  void start() {
    if (!_collecting) {
      _timings.clear();
      SchedulerBinding.instance.addTimingsCallback(_onTimings);
      _collecting = true;
    }
    _stopwatch = Stopwatch()..start();
  }

  Map<String, Object?> summary({bool stop = false}) {
    final stopwatch = _stopwatch;
    final seconds = stopwatch == null
        ? 0.0
        : stopwatch.elapsedMicroseconds / 1e6;
    if (stop && _collecting) {
      SchedulerBinding.instance.removeTimingsCallback(_onTimings);
      _collecting = false;
      stopwatch?.stop();
    }

    final buildUs = <int>[];
    final rasterUs = <int>[];
    final spanUs = <int>[];
    for (final t in _timings) {
      buildUs.add(t.buildDuration.inMicroseconds);
      rasterUs.add(t.rasterDuration.inMicroseconds);
      spanUs.add(t.totalSpan.inMicroseconds);
    }
    return <String, Object?>{
      'frames': _timings.length,
      'seconds': seconds,
      'fps': seconds > 0 ? _timings.length / seconds : 0.0,
      'build': _statsUs(buildUs),
      'raster': _statsUs(rasterUs),
      'span': _statsUs(spanUs),
    };
  }

  static Map<String, Object?> _statsUs(List<int> values) {
    if (values.isEmpty) {
      return const <String, Object?>{
        'meanMs': 0.0,
        'p50Ms': 0.0,
        'p95Ms': 0.0,
        'p99Ms': 0.0,
        'maxMs': 0.0,
        'over16_7MsPct': 0.0,
        'over33_3MsPct': 0.0,
      };
    }
    final sorted = List<int>.from(values)..sort();
    final meanUs = values.reduce((a, b) => a + b) / values.length;
    double percentile(double p) {
      final index = ((sorted.length - 1) * p).round().clamp(
        0,
        sorted.length - 1,
      );
      return sorted[index] / 1000.0;
    }

    final over16 = values.where((v) => v > 16700).length;
    final over33 = values.where((v) => v > 33300).length;
    return <String, Object?>{
      'meanMs': meanUs / 1000.0,
      'p50Ms': percentile(0.50),
      'p95Ms': percentile(0.95),
      'p99Ms': percentile(0.99),
      'maxMs': sorted.last / 1000.0,
      'over16_7MsPct': over16 * 100.0 / values.length,
      'over33_3MsPct': over33 * 100.0 / values.length,
    };
  }
}

/// Supports command = 'start' | 'stop' | 'summary'.
String driverFrameTimingsJson(String command) {
  final probe = DriverFrameTimingProbe.instance;
  switch (command) {
    case 'start':
      probe.start();
      return jsonEncode(<String, Object?>{'ok': true, 'started': true});
    case 'stop':
      return jsonEncode(<String, Object?>{
        'ok': true,
        'data': probe.summary(stop: true),
      });
    default:
      return jsonEncode(<String, Object?>{'ok': true, 'data': probe.summary()});
  }
}
