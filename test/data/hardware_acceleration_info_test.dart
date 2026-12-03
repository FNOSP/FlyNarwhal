import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/data/models/fly_narwhal/hardware_acceleration_info.dart';
import 'package:fly_narwhal/data/models/fly_narwhal/smart_skip_config.dart';

void main() {
  test('hardware acceleration payload keeps only usable GPUs selectable', () {
    final info = HardwareAccelerationInfo.fromJson(<String, dynamic>{
      'resolvedGpu': 'gpu1',
      'devices': [
        {
          'id': 'gpu0',
          'name': 'Intel UHD Graphics',
          'vendor': '0x8086',
          'discrete': false,
          'available': true,
          'methods': ['qsv', 'vaapi'],
          'preferredMethod': 'qsv',
          'reason': '',
        },
        {
          'id': 'gpu1',
          'name': 'NVIDIA GeForce RTX 3050',
          'vendor': '0x10de',
          'discrete': true,
          'available': true,
          'methods': ['cuda'],
          'preferredMethod': 'cuda',
          'reason': '',
        },
        {
          'id': 'gpu2',
          'name': 'Hidden GPU',
          'vendor': '0x8086',
          'available': false,
          'reason': 'The server process cannot open /dev/dri/renderD129',
        },
      ],
    });

    expect(info.resolvedGpu, 'gpu1');
    expect(info.selectable.map((device) => device.id), ['gpu0', 'gpu1']);
    expect(info.devices.first.preferredMethod, 'qsv');
    expect(info.devices[1].discrete, isTrue);
    expect(info.devices[2].reason, contains('renderD129'));
  });

  test('smart skip config defaults to GPU decode with CPU fallback', () {
    const defaults = SmartSkipConfig();
    expect(defaults.hwAccel, 'auto');
    expect(defaults.hwAccelEnabled, isTrue);
    expect(defaults.hwAccelCpuFallback, isTrue);

    final decoded = SmartSkipConfig.fromJson(<String, dynamic>{
      'hwAccel': 'gpu1',
      'hwAccelEnabled': false,
      'hwAccelCpuFallback': false,
    });
    expect(decoded.hwAccel, 'gpu1');
    expect(decoded.hwAccelEnabled, isFalse);
    expect(decoded.hwAccelCpuFallback, isFalse);
    expect(decoded.toJson()['hwAccel'], 'gpu1');
    expect(decoded.toJson()['hwAccelEnabled'], isFalse);
    expect(decoded.toJson()['hwAccelCpuFallback'], isFalse);
    expect(decoded.copyWith(hwAccelEnabled: true).hwAccelEnabled, isTrue);

    final legacy = SmartSkipConfig.fromJson(<String, dynamic>{});
    expect(legacy.hwAccel, 'auto');
    expect(legacy.hwAccelEnabled, isTrue);
  });

  test('chapter defaults match the delimited upstream expressions', () {
    const config = SmartSkipConfig();
    expect(config.chapterAnalyzerIntroductionPattern, contains('Titles?'));
    expect(config.chapterAnalyzerEndCreditsPattern, contains('Closing'));
    expect(config.chapterAnalyzerRecapPattern, contains('Previously'));
  });
}
