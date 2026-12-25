import 'dart:convert';

final class ReportingLaunchRequest {
  const ReportingLaunchRequest({
    required this.deviceId,
    required this.deviceIdType,
    required this.osName,
    required this.osArch,
    required this.cpuModel,
    required this.gpuModel,
    required this.gpuType,
    required this.version,
    required this.timestamp,
  });

  final String deviceId;
  final String deviceIdType;
  final String osName;
  final String osArch;
  final String cpuModel;
  final String gpuModel;
  final String gpuType;
  final String version;
  final int timestamp;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'deviceId': deviceId,
    'deviceIdType': deviceIdType,
    'osName': osName,
    'osArch': osArch,
    'cpuModel': cpuModel,
    'gpuModel': gpuModel,
    'gpuType': gpuType,
    'version': version,
    'timestamp': timestamp,
  };

  /// The sorted, whitespace-free JSON that the report server signs.
  String toCanonicalJson() {
    final compactJson = jsonEncode(_sortedJson()).replaceAll(RegExp(r'\s'), '');
    return compactJson;
  }

  /// The request body with [signature] appended after the sorted fields.
  Map<String, dynamic> withSignature(String signature) {
    return <String, dynamic>{..._sortedJson(), 'signature': signature};
  }

  Map<String, dynamic> _sortedJson() {
    final sortedBody = <String, dynamic>{};
    final body = toJson();
    for (final key in body.keys.toList()..sort()) {
      sortedBody[key] = body[key];
    }
    return sortedBody;
  }
}
