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

@main
class AppDelegate: FlutterAppDelegate {
  override init() {
    super.init()
    // Install from `init`: window-management plugins replace or forward the
    // application delegate before `applicationDidFinishLaunching` is sent.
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
