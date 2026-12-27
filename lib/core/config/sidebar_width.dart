/// Persistent expanded sidebar width, in logical pixels.
abstract final class SidebarWidth {
  static const double defaultValue = 272;
  static const double min = 180;
  static const double max = 440;

  /// Invalid values fall back to the default; finite values stay in range.
  static double normalize(double? value) {
    if (value == null || !value.isFinite) return defaultValue;
    return value.clamp(min, max);
  }
}
