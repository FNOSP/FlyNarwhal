/// Server-wide GPU hardware-decode setting (server >= 2.1.0), returned by
/// GET /api/analysis/gpu-config. One setting governs every server ffmpeg use:
/// smart skip analysis scans and video thumbnail generation.
final class GpuDecodeConfig {
  const GpuDecodeConfig({
    this.hwAccel = 'none',
    this.hwAccelEnabled = true,
    this.hwAccelCpuFallback = true,
    this.resolvedGpu = 'none',
  });

  /// A detected device id such as `gpu0`, or `none` for software decoding.
  final String hwAccel;
  final bool hwAccelEnabled;
  final bool hwAccelCpuFallback;

  /// The GPU the stored selection resolves to (the default GPU when it is
  /// gone or unavailable), or `none`.
  final String resolvedGpu;

  factory GpuDecodeConfig.fromJson(Map<String, dynamic> json) {
    return GpuDecodeConfig(
      hwAccel: json['hwAccel']?.toString() ?? 'none',
      hwAccelEnabled: json['hwAccelEnabled'] as bool? ?? true,
      hwAccelCpuFallback: json['hwAccelCpuFallback'] as bool? ?? true,
      resolvedGpu: json['resolvedGpu']?.toString() ?? 'none',
    );
  }

  GpuDecodeConfig copyWith({
    String? hwAccel,
    bool? hwAccelEnabled,
    bool? hwAccelCpuFallback,
  }) {
    return GpuDecodeConfig(
      hwAccel: hwAccel ?? this.hwAccel,
      hwAccelEnabled: hwAccelEnabled ?? this.hwAccelEnabled,
      hwAccelCpuFallback: hwAccelCpuFallback ?? this.hwAccelCpuFallback,
      resolvedGpu: resolvedGpu,
    );
  }
}
