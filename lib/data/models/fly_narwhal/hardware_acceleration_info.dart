/// GPUs and decoders the fly-narwhal server can use for analysis scans.
///
/// Returned by GET /api/analysis/hardware-acceleration. The settings dialog lists
/// [devices] so the user can pick a specific GPU; [resolvedGpu] is what the default
/// `auto` selection currently resolves to.
class HardwareAccelerationInfo {
  /// The device id `auto` resolves to, or `none` when no GPU is usable.
  final String resolvedGpu;
  final List<HardwareAccelerationDevice> devices;

  const HardwareAccelerationInfo({
    this.resolvedGpu = 'none',
    this.devices = const [],
  });

  factory HardwareAccelerationInfo.fromJson(Map<String, dynamic> json) {
    final rawDevices = json['devices'];
    return HardwareAccelerationInfo(
      resolvedGpu: json['resolvedGpu']?.toString() ?? 'none',
      devices: rawDevices is List
          ? rawDevices
              .whereType<Map>()
              .map((item) => HardwareAccelerationDevice.fromJson(
                  Map<String, dynamic>.from(item)))
              .toList()
          : const [],
    );
  }

  /// GPUs that can actually be selected.
  List<HardwareAccelerationDevice> get selectable =>
      devices.where((device) => device.available).toList(growable: false);
}

class HardwareAccelerationDevice {
  final String id;

  /// Marketing name, e.g. "Intel UHD Graphics" or "NVIDIA GeForce RTX 3050".
  final String name;
  final String vendor;
  final bool discrete;
  final bool available;

  /// Decoders this GPU can use, most preferred first (QSV before VAAPI on Intel).
  final List<String> methods;
  final String preferredMethod;

  /// Why the GPU cannot be used, empty when [available].
  final String reason;

  const HardwareAccelerationDevice({
    required this.id,
    this.name = '',
    this.vendor = '',
    this.discrete = false,
    this.available = false,
    this.methods = const [],
    this.preferredMethod = '',
    this.reason = '',
  });

  factory HardwareAccelerationDevice.fromJson(Map<String, dynamic> json) {
    final rawMethods = json['methods'];
    return HardwareAccelerationDevice(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      vendor: json['vendor']?.toString() ?? '',
      discrete: json['discrete'] as bool? ?? false,
      available: json['available'] as bool? ?? false,
      methods: rawMethods is List
          ? rawMethods.map((method) => method.toString()).toList()
          : const [],
      preferredMethod: json['preferredMethod']?.toString() ?? '',
      reason: json['reason']?.toString() ?? '',
    );
  }
}
