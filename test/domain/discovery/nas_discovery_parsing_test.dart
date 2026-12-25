import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/domain/discovery/nas_discovery_parsing.dart';
import 'package:fly_narwhal/domain/discovery/nas_discovery_result.dart';

void main() {
  group('normalizeServiceType', () {
    test('normalizes short, dotted and fully qualified forms', () {
      expect(normalizeServiceType('_trim_media._tcp'), '_trim_media._tcp.local');
      expect(normalizeServiceType('_trim_media._tcp.'), '_trim_media._tcp.local');
      expect(
        normalizeServiceType('._trim_media._tcp.local.'),
        '_trim_media._tcp.local',
      );
      expect(normalizeServiceType(''), '');
    });
  });

  group('instanceNameFromFqdn', () {
    test('strips the service type suffix and preserves Base64 padding', () {
      expect(
        instanceNameFromFqdn(
          'Rk5fTWVkaWE=._trim_media._tcp.local',
          kFnMediaServiceType,
        ),
        'Rk5fTWVkaWE=',
      );
    });

    test('is case-insensitive on the suffix', () {
      expect(
        instanceNameFromFqdn(
          'Rk5fTWVkaWE=._TRIM_MEDIA._TCP.LOCAL.',
          kFnMediaServiceType,
        ),
        'Rk5fTWVkaWE=',
      );
    });
  });

  group('displayNameFromInstance', () {
    test('decodes Base64 instance names', () {
      expect(displayNameFromInstance('Rk5fTWVkaWE='), 'FN_Media');
    });

    test('keeps non-Base64 or non-UTF8 names unchanged', () {
      expect(displayNameFromInstance('Living Room NAS'), 'Living Room NAS');
      expect(displayNameFromInstance('////'), '////');
    });
  });

  group('parseTxtRecords', () {
    test('parses key=value, flags, empty values and duplicate keys', () {
      final records = parseTxtRecords(
        'server_guid=0292cbb6db954f449190a4c3b1df7391\n'
        'flagOnly\n'
        'emptyValue=\n'
        'duplicate=first\n'
        'duplicate=second\n'
        'equation=a=b=c\n',
      );
      expect(records['server_guid'], '0292cbb6db954f449190a4c3b1df7391');
      expect(records['flagOnly'], '');
      expect(records['emptyValue'], '');
      expect(records['duplicate'], 'first');
      expect(records['equation'], 'a=b=c');
    });

    test('supports CRLF and ignores blank lines', () {
      final records = parseTxtRecords('a=1\r\n\r\nb=2\r\n');
      expect(records, {'a': '1', 'b': '2'});
    });
  });

  group('parseValidPort', () {
    test('accepts 1..65535 and rejects everything else', () {
      expect(parseValidPort('8005'), 8005);
      expect(parseValidPort(' 5666 '), 5666);
      expect(parseValidPort('0'), isNull);
      expect(parseValidPort('65536'), isNull);
      expect(parseValidPort('-1'), isNull);
      expect(parseValidPort('abc'), isNull);
      expect(parseValidPort(null), isNull);
    });
  });

  group('parseOptionalBool', () {
    test('parses true/false spellings', () {
      expect(parseOptionalBool('true'), isTrue);
      expect(parseOptionalBool('1'), isTrue);
      expect(parseOptionalBool('no'), isFalse);
      expect(parseOptionalBool('maybe'), isNull);
    });
  });

  group('NasDiscoveryResult', () {
    NasDiscoveryResult build({
      List<String> addresses = const [],
      String? hostName,
      int? port,
      int? httpPort,
      int? httpsPort,
      int? mainHttpPort,
    }) {
      return NasDiscoveryResult(
        id: 'id',
        name: 'FN_Media',
        serviceInstanceName: 'Rk5fTWVkaWE=',
        serviceType: kFnMediaServiceTypeFqdn,
        discoveredAt: DateTime.utc(2026),
        hostName: hostName,
        addresses: addresses,
        port: port,
        httpPort: httpPort,
        httpsPort: httpsPort,
        mainHttpPort: mainHttpPort,
      );
    }

    test('prefers private IPv4, then other IPv4, then routable IPv6', () {
      expect(
        build(addresses: ['fe80::1', '8.8.8.8', '192.168.31.73'])
            .preferredAddress,
        '192.168.31.73',
      );
      expect(
        build(addresses: ['8.8.8.8', '2001:db8::1']).preferredAddress,
        '8.8.8.8',
      );
      expect(
        build(addresses: ['fe80::1', '2001:db8::1']).preferredAddress,
        '2001:db8::1',
      );
    });

    test('selects login port with HTTPS/HTTP/SRV/default priority', () {
      expect(build(httpsPort: 5667, httpPort: 5666, port: 8005).loginPort, 5667);
      expect(build(httpPort: 5666, port: 8005).loginPort, 5666);
      expect(build(port: 8005).loginPort, 8005);
      expect(build().loginPort, 5666);
      expect(build(httpsPort: 5667).loginUsesHttps, isTrue);
      expect(build(port: 8005).loginUsesHttps, isFalse);
    });

    test('formats endpoint labels and merges repeated observations', () {
      final first = build(addresses: ['192.168.31.73'], port: 8005);
      expect(first.endpointLabel, '192.168.31.73:8005');
      final merged = first.mergeWith(
        NasDiscoveryResult(
          id: 'other-id-is-ignored',
          name: 'FN_Media',
          serviceInstanceName: 'Rk5fTWVkaWE=',
          serviceType: kFnMediaServiceTypeFqdn,
          discoveredAt: DateTime.utc(2026, 2),
          addresses: const ['192.168.31.74'],
          port: 8005,
          nasMachineId: 'machine',
        ),
      );
      expect(merged.id, 'id');
      expect(merged.addresses, ['192.168.31.74']);
      expect(merged.nasMachineId, 'machine');
      expect(merged.port, 8005);
    });
  });
}
