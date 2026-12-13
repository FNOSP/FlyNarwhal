import 'dart:ui';

class DesktopDisplayGeometry {
  const DesktopDisplayGeometry({
    required this.id,
    required this.monitorBounds,
    required this.workArea,
    required this.isPrimary,
    required this.scaleFactor,
  });

  final String id;
  final Rect monitorBounds;
  final Rect workArea;
  final bool isPrimary;
  final double scaleFactor;
}

class WindowGeometry {
  const WindowGeometry._();

  /// Hard floor shared by every non-PiP window clamp.
  ///
  /// A reported work area that is not strictly larger than this on every axis
  /// is treated as untrustworthy (a display-mode/DPI transition, or a
  /// mis-scaled rectangle) and is ignored instead of being clamped to.
  ///
  /// Without it a single bad enumeration collapses the window permanently:
  /// the old clamp shrank the requested size down to whatever the work area
  /// reported, dragging the app's own minimum along with it, and nothing ever
  /// restored the window afterwards. The comparison is inclusive because the
  /// reading that produced the reported bug was exactly 640x360.
  static const Size absoluteMinimumSize = Size(640, 360);

  /// Smallest size the main (non-player) window may legitimately have.
  /// Bounds below it are never persisted.
  static const Size mainWindowMinimumSize = Size(800, 450);

  /// Device pixel ratio of the Flutter view — the exact divisor
  /// window_manager applies in `getBounds`/`setBounds`.
  ///
  /// Native rectangles are reported in physical pixels and must be converted
  /// with this value, never with a monitor's own DPI: the two diverge while
  /// the engine has not caught up with a `WM_DPICHANGED`, when the window
  /// crosses screens, and during display-mode transitions. Mixing the two
  /// bases compares window bounds against work areas in different units and
  /// collapses the window to the ratio between them.
  static double get windowScaleFactor {
    final ratio = PlatformDispatcher.instance.implicitView?.devicePixelRatio;
    return (ratio != null && ratio > 0) ? ratio : 1.0;
  }

  /// Converts a native rectangle reported in physical pixels into the
  /// coordinate space window_manager uses for window bounds.
  static Rect physicalToWindowUnits(Rect physical, {double? scaleFactor}) {
    final scale = scaleFactor ?? windowScaleFactor;
    if (scale <= 0 || scale == 1.0) {
      return physical;
    }
    return Rect.fromLTWH(
      physical.left / scale,
      physical.top / scale,
      physical.width / scale,
      physical.height / scale,
    );
  }

  static bool isValidBounds(Rect bounds) {
    return bounds.left.isFinite &&
        bounds.top.isFinite &&
        bounds.width.isFinite &&
        bounds.height.isFinite &&
        bounds.width > 0 &&
        bounds.height > 0;
  }

  static DesktopDisplayGeometry? selectDisplay(
    Rect bounds,
    List<DesktopDisplayGeometry> displays,
  ) {
    if (displays.isEmpty) {
      return null;
    }

    final center = bounds.center;
    for (final display in displays) {
      if (display.monitorBounds.contains(center)) {
        return display;
      }
    }

    DesktopDisplayGeometry? displayWithLargestIntersection;
    double largestIntersectionArea = 0;
    for (final display in displays) {
      final intersection = bounds.intersect(display.monitorBounds);
      final intersectionArea =
          intersection.isEmpty ? 0.0 : intersection.width * intersection.height;
      if (intersectionArea > largestIntersectionArea) {
        largestIntersectionArea = intersectionArea;
        displayWithLargestIntersection = display;
      }
    }

    return displayWithLargestIntersection ?? _primaryDisplay(displays);
  }

  /// Returns [size] with each axis shrunk to the work area of the target
  /// display when it exceeds it; axes that already fit are left unchanged.
  ///
  /// The target display is chosen with [anchorBounds] when provided (the
  /// display containing that rect), otherwise the primary display is used.
  /// Sizes are compared in logical (scale-adjusted) units, matching how
  /// [DesktopDisplayGeometry.workArea] is reported.
  ///
  /// A work area below [trustFloor] on any axis is ignored rather than
  /// clamped to, so an implausible reading can never collapse the window.
  static Size fitSizeToWorkArea(
    Size size,
    List<DesktopDisplayGeometry> displays, {
    Rect? anchorBounds,
    Size? trustFloor = absoluteMinimumSize,
  }) {
    if (displays.isEmpty) {
      return size;
    }
    final display = anchorBounds != null
        ? selectDisplay(anchorBounds, displays) ?? _primaryDisplay(displays)
        : _primaryDisplay(displays);
    final workArea = display.workArea;
    if (workArea.width <= 0 || workArea.height <= 0) {
      return size;
    }
    if (isImplausibleWorkArea(workArea, floor: trustFloor)) {
      return size;
    }
    return Size(
      size.width > workArea.width ? workArea.width : size.width,
      size.height > workArea.height ? workArea.height : size.height,
    );
  }

  /// Whether [workArea] is too small to be a real desktop work area and must
  /// therefore never drive a clamp.
  ///
  /// Pass `floor: null` to disable the check (PiP windows are legitimately
  /// tiny and must keep clamping to whatever the screen offers).
  static bool isImplausibleWorkArea(
    Rect workArea, {
    Size? floor = absoluteMinimumSize,
  }) {
    if (floor == null) {
      return false;
    }
    return workArea.width <= floor.width || workArea.height <= floor.height;
  }

  /// Whether [bounds] may be persisted as a main/player window geometry.
  ///
  /// A collapsed window must never be written back to storage, otherwise the
  /// collapse survives restarts and the user has no way back to a usable
  /// window. [floor] is the smallest size that window type may legitimately
  /// have — the player may go down to [absoluteMinimumSize], the main window
  /// only to [mainWindowMinimumSize]. PiP bounds are intentionally tiny and
  /// are not guarded.
  static bool isPersistableBounds(
    Rect bounds, {
    Size floor = mainWindowMinimumSize,
  }) {
    return isValidBounds(bounds) &&
        bounds.width >= floor.width &&
        bounds.height >= floor.height;
  }

  /// Formats [rect] as `left,top WxH` so log lines stay readable in release
  /// builds (a bare `Rect` prints as `Instance of 'Rect'` once obfuscated).
  static String describeRect(Rect? rect) {
    if (rect == null) {
      return 'none';
    }
    return '${rect.left.toStringAsFixed(0)},${rect.top.toStringAsFixed(0)} '
        '${rect.width.toStringAsFixed(0)}x${rect.height.toStringAsFixed(0)}';
  }

  /// Formats [displays] as one bracketed entry per monitor, including the
  /// scale factor and both rectangles — the single most useful line when
  /// diagnosing window-geometry problems.
  static String describeDisplays(List<DesktopDisplayGeometry> displays) {
    if (displays.isEmpty) {
      return 'none';
    }
    return displays
        .map(
          (display) =>
              '[${display.id} primary=${display.isPrimary} '
              'scale=${display.scaleFactor.toStringAsFixed(2)} '
              'monitor=${describeRect(display.monitorBounds)} '
              'work=${describeRect(display.workArea)}]',
        )
        .join(' ');
  }

  static Rect normalizeMainWindowBounds(
    Rect requestedBounds,
    List<DesktopDisplayGeometry> displays, {
    Size fallbackSize = const Size(1280, 720),
    Size minimumSize = const Size(640, 360),
  }) {
    if (displays.isEmpty) {
      return isValidBounds(requestedBounds)
          ? requestedBounds
          : Rect.fromLTWH(0, 0, fallbackSize.width, fallbackSize.height);
    }

    final hasValidBounds = isValidBounds(requestedBounds);
    final targetDisplay = hasValidBounds
        ? selectDisplay(requestedBounds, displays) ?? _primaryDisplay(displays)
        : _primaryDisplay(displays);
    final workArea = targetDisplay.workArea;
    final sourceSize = hasValidBounds ? requestedBounds.size : fallbackSize;
    final fittedSize = _fitSizeToWorkArea(
      sourceSize,
      workArea,
      minimumSize,
      trustFloor: absoluteMinimumSize,
    );

    if (!hasValidBounds || !_intersectsAnyDisplay(requestedBounds, displays)) {
      return _centerInWorkArea(fittedSize, workArea);
    }

    return _clampFullyVisible(
      Rect.fromLTWH(
        requestedBounds.left,
        requestedBounds.top,
        fittedSize.width,
        fittedSize.height,
      ),
      workArea,
    );
  }

  /// Restores the player window's remembered geometry, keeping it on the same
  /// display as the main window when the user moved the main window to a
  /// different display since the player last ran.
  ///
  /// When [anchorBounds] (the main window's bounds taken right before entering
  /// the player) resolves to the same display as [savedBounds], the saved
  /// position is kept; otherwise the player follows the main window: its size
  /// is shrunk per axis to the anchor display's work area and the window is
  /// centered on the main window's center, clamped to stay fully visible.
  /// Without a usable anchor this behaves like [normalizeMainWindowBounds].
  static Rect normalizePlayerBounds(
    Rect savedBounds, {
    required List<DesktopDisplayGeometry> displays,
    Rect? anchorBounds,
    Size minimumSize = const Size(640, 360),
  }) {
    if (displays.isEmpty ||
        anchorBounds == null ||
        !isValidBounds(anchorBounds)) {
      return normalizeMainWindowBounds(
        savedBounds,
        displays,
        fallbackSize: savedBounds.size,
        minimumSize: minimumSize,
      );
    }

    final anchorDisplay =
        selectDisplay(anchorBounds, displays) ?? _primaryDisplay(displays);
    final savedDisplay =
        selectDisplay(savedBounds, displays) ?? _primaryDisplay(displays);

    // Same display as the main window: keep the player's own remembered
    // position (normalization clamps any axis overflowing the work area).
    if (savedDisplay.id == anchorDisplay.id) {
      return normalizeMainWindowBounds(
        savedBounds,
        displays,
        fallbackSize: savedBounds.size,
        minimumSize: minimumSize,
      );
    }

    // The main window moved to a different display (or the player's display
    // is gone): follow the main window, centered on its center.
    final workArea = anchorDisplay.workArea;
    final fittedSize = _fitSizeToWorkArea(
      savedBounds.size,
      workArea,
      minimumSize,
      trustFloor: absoluteMinimumSize,
    );
    final centered = Rect.fromCenter(
      center: anchorBounds.center,
      width: fittedSize.width,
      height: fittedSize.height,
    );
    return _clampFullyVisible(centered, workArea);
  }

  static Rect normalizePipBounds(
    Rect requestedBounds,
    List<DesktopDisplayGeometry> displays, {
    double margin = 24,
    Size fallbackSize = const Size(320, 180),
  }) {
    if (displays.isEmpty) {
      return isValidBounds(requestedBounds)
          ? requestedBounds
          : Rect.fromLTWH(
              margin, margin, fallbackSize.width, fallbackSize.height);
    }

    final hasValidBounds = isValidBounds(requestedBounds);
    final intersectsDisplay =
        hasValidBounds && _intersectsAnyDisplay(requestedBounds, displays);
    final targetDisplay = intersectsDisplay
        ? selectDisplay(requestedBounds, displays) ?? _primaryDisplay(displays)
        : _primaryDisplay(displays);
    final workArea = targetDisplay.workArea;
    final sourceSize = hasValidBounds ? requestedBounds.size : fallbackSize;
    final fittedSize = _fitSizeToWorkArea(
      sourceSize,
      workArea.deflate(margin),
      const Size(1, 1),
      // PiP windows are legitimately tiny; they must keep clamping to whatever
      // the screen offers instead of being let loose by the trust floor.
      trustFloor: null,
    );

    if (!intersectsDisplay) {
      return Rect.fromLTWH(
        workArea.right - fittedSize.width - margin,
        workArea.bottom - fittedSize.height - margin,
        fittedSize.width,
        fittedSize.height,
      );
    }

    return _clampFullyVisible(
      Rect.fromLTWH(
        requestedBounds.left,
        requestedBounds.top,
        fittedSize.width,
        fittedSize.height,
      ),
      workArea.deflate(margin),
    );
  }

  static DesktopDisplayGeometry _primaryDisplay(
    List<DesktopDisplayGeometry> displays,
  ) {
    return displays.firstWhere(
      (display) => display.isPrimary,
      orElse: () => displays.first,
    );
  }

  static bool _intersectsAnyDisplay(
    Rect bounds,
    List<DesktopDisplayGeometry> displays,
  ) {
    return displays.any(
      (display) => !bounds.intersect(display.monitorBounds).isEmpty,
    );
  }

  static Size _fitSizeToWorkArea(
    Size requestedSize,
    Rect workArea,
    Size minimumSize, {
    Size? trustFloor = absoluteMinimumSize,
  }) {
    if (isImplausibleWorkArea(workArea, floor: trustFloor)) {
      // Never clamp to a reading that cannot be a real work area: doing so
      // collapses the window permanently and nothing restores it later.
      return requestedSize;
    }
    final availableWidth = workArea.width <= 0 ? 1.0 : workArea.width;
    final availableHeight = workArea.height <= 0 ? 1.0 : workArea.height;
    final minimumWidth =
        minimumSize.width.clamp(1.0, availableWidth).toDouble();
    final minimumHeight =
        minimumSize.height.clamp(1.0, availableHeight).toDouble();
    return Size(
      requestedSize.width.clamp(minimumWidth, availableWidth).toDouble(),
      requestedSize.height.clamp(minimumHeight, availableHeight).toDouble(),
    );
  }

  static Rect _centerInWorkArea(Size size, Rect workArea) {
    return Rect.fromLTWH(
      workArea.left + (workArea.width - size.width) / 2,
      workArea.top + (workArea.height - size.height) / 2,
      size.width,
      size.height,
    );
  }

  static Rect _clampFullyVisible(Rect bounds, Rect workArea) {
    final maximumLeft = workArea.right - bounds.width;
    final maximumTop = workArea.bottom - bounds.height;
    return Rect.fromLTWH(
      _clampAxis(bounds.left, workArea.left, maximumLeft),
      _clampAxis(bounds.top, workArea.top, maximumTop),
      bounds.width,
      bounds.height,
    );
  }

  /// Clamps [value] into `[lower, upper]`, tolerating an inverted range
  /// (the window being larger than the work area, which the trust floor can
  /// now produce) instead of letting `num.clamp` throw an ArgumentError.
  static double _clampAxis(double value, double lower, double upper) {
    if (upper < lower) {
      return lower;
    }
    return value.clamp(lower, upper).toDouble();
  }
}
