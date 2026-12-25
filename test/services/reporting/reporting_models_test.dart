import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/services/reporting/reporting_models.dart';

void main() {
  const request = ReportingLaunchRequest(
    deviceId: 'd',
    deviceIdType: 'generated_uuid',
    osName: 'macos',
    osArch: 'arm64',
    cpuModel: 'unknown',
    gpuModel: 'unknown',
    gpuType: 'unknown',
    version: '2.4.0',
    timestamp: 1731000000000,
  );

  test('canonical JSON matches the native signer golden payload', () {
    expect(
      request.toCanonicalJson(),
      '{"cpuModel":"unknown","deviceId":"d",'
      '"deviceIdType":"generated_uuid","gpuModel":"unknown",'
      '"gpuType":"unknown","osArch":"arm64","osName":"macos",'
      '"timestamp":1731000000000,"version":"2.4.0"}',
    );
  });

  test('withSignature keeps sorted fields and appends the signature last', () {
    final body = request.withSignature('abc123');
    expect(body.keys.toList(), [
      'cpuModel',
      'deviceId',
      'deviceIdType',
      'gpuModel',
      'gpuType',
      'osArch',
      'osName',
      'timestamp',
      'version',
      'signature',
    ]);
    expect(body['signature'], 'abc123');
    expect(body['timestamp'], 1731000000000);
  });
}
