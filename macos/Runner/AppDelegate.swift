import Cocoa
import FlutterMacOS

extension NSCursor {
  private static var installDedupOnce: Void = {
    let selector = #selector(NSCursor.set)
    guard let method = class_getInstanceMethod(NSCursor.self, selector) else { return }
    let originalImplementation = method_getImplementation(method)
    let block: @convention(block) (NSCursor) -> Void = { cursor in
      // Flutter's macOS cursor coordinator invalidates cursor rects on every
      // mouse-move event over a platform view, and FlutterView re-applies its
      // cursor both immediately and at the end of the run-loop turn. On macOS
      // every `NSCursor.set` re-generates the cursor image (Accessibility
      // Foundation re-rasterizes its PDF representation and blends shadows)
      // even when the cursor has not changed, which saturates the main thread
      // during mouse movement. Re-setting the cursor that is already current
      // is a no-op, so skip it.
      if NSCursor.current === cursor { return }
      let original = unsafeBitCast(
        originalImplementation,
        to: (@convention(c) (NSCursor, Selector) -> Void).self
      )
      original(cursor, selector)
    }
    method_setImplementation(method, imp_implementationWithBlock(block))
  }()

  static func installSetDeduplication() {
    _ = installDedupOnce
  }
}

/// Works around Flutter engine issue #185394 (`FlutterBackBufferCache`
/// returning a cached surface of a stale size during A -> B -> A size changes,
/// e.g. while dragging a window across screens with different backing scales).
/// When `FlutterSurfaceManager` hands that mismatched Metal texture to Impeller,
/// `TextureMTL` invalidates itself, `RenderTarget` drops the color attachment,
/// and `impeller::Canvas::SetupRenderPass` dereferences a null texture on the
/// raster thread (EXC_BAD_ACCESS at 0x0 via
/// `EmbedderExternalViewEmbedder::SubmitFlutterView`).
///
/// Applies the single-size invariant from upstream PR #192522 at runtime:
/// purges cached surfaces whose `size` differs from the requested size before
/// calling the original `removeSurfaceForSize:`, and rejects a wrong-size
/// result (returning nil makes `surfaceForSize:` allocate a fresh surface).
/// Installed from `AppDelegate.init()` before any `FlutterSurfaceManager` runs.
enum FlutterBackBufferCacheSizeGuard {
  private static var originalRemoveSurfaceIMP: IMP?
  private static var surfacesIvar: Ivar?
  private static let sizeSelector = NSSelectorFromString("size")
  private static let removeSelector = NSSelectorFromString("removeSurfaceForSize:")
  private static let statsLock = NSLock()
  private static var filteredCount = 0

  private static func surfaceSize(_ object: AnyObject) -> CGSize? {
    guard let method = class_getInstanceMethod(type(of: object), sizeSelector) else {
      return nil
    }
    let fn = unsafeBitCast(
      method_getImplementation(method),
      to: (@convention(c) (AnyObject, Selector) -> CGSize).self
    )
    return fn(object, sizeSelector)
  }

  private static func recordFiltered(_ count: Int) {
    statsLock.lock()
    filteredCount += count
    let shouldLog = count > 0 && filteredCount <= 12
    statsLock.unlock()
    if shouldLog {
      NSLog(
        "[FlyNarwhal] BackBufferCacheSizeGuard filtered \(count) wrong-size cached surfaces (total \(filteredCount))"
      )
    }
  }

  static func install() {
    guard let cls = NSClassFromString("FlutterBackBufferCache"),
      let method = class_getInstanceMethod(cls, removeSelector),
      let ivar = class_getInstanceVariable(cls, "_surfaces")
    else {
      return
    }
    if let types = method_getTypeEncoding(method) {
      let encoding = String(cString: types)
      guard encoding.hasPrefix("@"),
        encoding.contains("CGSize") || encoding.contains("NSSize")
      else { return }
    }

    originalRemoveSurfaceIMP = method_getImplementation(method)
    surfacesIvar = ivar

    let imp: @convention(c) (AnyObject, Selector, CGSize) -> UnsafeMutableRawPointer? = { cache, _, size in
      objc_sync_enter(cache)
      defer { objc_sync_exit(cache) }

      let callOriginal: () -> UnsafeMutableRawPointer? = {
        let original = unsafeBitCast(
          FlutterBackBufferCacheSizeGuard.originalRemoveSurfaceIMP!,
          to: (@convention(c) (AnyObject, Selector, CGSize) -> UnsafeMutableRawPointer?).self
        )
        return original(cache, FlutterBackBufferCacheSizeGuard.removeSelector, size)
      }

      if let ivar = FlutterBackBufferCacheSizeGuard.surfacesIvar {
        let base = Unmanaged.passUnretained(cache).toOpaque()
        let slot = base.advanced(by: ivar_getOffset(ivar))
          .assumingMemoryBound(to: UnsafeMutableRawPointer?.self)
        if let rawSurfaces = slot.pointee {
          let surfaces: NSMutableArray = Unmanaged<NSMutableArray>.fromOpaque(rawSurfaces)
            .takeUnretainedValue()
          var mismatched: [UnsafeMutableRawPointer] = []
          for item in surfaces {
            let surface = item as AnyObject
            guard let sSize = FlutterBackBufferCacheSizeGuard.surfaceSize(surface)
            else { continue }
            if sSize.width != size.width || sSize.height != size.height {
              mismatched.append(Unmanaged.passUnretained(surface).toOpaque())
            }
          }
          if !mismatched.isEmpty {
            for ptr in mismatched {
              let object = Unmanaged<AnyObject>.fromOpaque(ptr).takeUnretainedValue()
              surfaces.remove(object)
            }
            FlutterBackBufferCacheSizeGuard.recordFiltered(mismatched.count)
          }
        }
      }

      guard let resultPtr = callOriginal() else { return nil }
      let result = Unmanaged<AnyObject>.fromOpaque(resultPtr).takeUnretainedValue()
      if let resultSize = FlutterBackBufferCacheSizeGuard.surfaceSize(result),
        resultSize.width != size.width || resultSize.height != size.height
      {
        FlutterBackBufferCacheSizeGuard.recordFiltered(1)
        return nil
      }
      return resultPtr
    }
    method_setImplementation(method, unsafeBitCast(imp, to: IMP.self))
  }
}

@main
class AppDelegate: FlutterAppDelegate {
  override init() {
    super.init()
    // Install from `init`: window-management plugins replace or forward the
    // application delegate before `applicationDidFinishLaunching` is sent.
    // The backbuffer guard must precede FlutterViewController/surface creation.
    FlutterBackBufferCacheSizeGuard.install()
    NSCursor.installSetDeduplication()
  }

  override func applicationDidBecomeActive(_ notification: Notification) {
    restoreMainWindowIfNeeded()
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag {
      restoreMainWindowIfNeeded()
    }
    return true
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    // Keep the app resident in Dock after the main window is closed.
    return false
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  private func restoreMainWindowIfNeeded() {
    guard let window = NSApp.mainWindow ?? NSApp.windows.first else {
      return
    }

    if window.isMiniaturized {
      window.deminiaturize(nil)
    }

    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
}
