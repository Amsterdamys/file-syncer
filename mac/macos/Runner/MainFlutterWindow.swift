import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow, NSWindowDelegate {
  private(set) var shell: Shell?

  override func awakeFromNib() {
    // Start Dart now: a view controller alone starts it only when its view
    // first appears, which never happens when the app starts hidden at login.
    let engine = FlutterEngine(name: "main", project: FlutterDartProject())
    engine.run(withEntrypoint: nil)
    let flutterViewController = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
    self.contentViewController = flutterViewController
    self.title = "Screenshot Sync"
    // Resizable, but never smaller than its content needs.
    self.contentMinSize = NSSize(width: 460, height: 490)
    self.setContentSize(NSSize(width: 460, height: 490))
    self.center()
    self.isReleasedWhenClosed = false
    // macOS must not bring the window back by itself after a login start.
    self.isRestorable = false
    self.delegate = self

    RegisterGeneratedPlugins(registry: flutterViewController)
    shell = Shell(messenger: engine.binaryMessenger)

    super.awakeFromNib()

    // Started at login the app stays in the menu bar; otherwise it opens
    // like any other app.
    if CommandLine.arguments.contains("--background") {
      NSApp.setActivationPolicy(.accessory)
    } else {
      DispatchQueue.main.async {
        (NSApp.delegate as? AppDelegate)?.showMainWindow()
      }
    }
  }

  /// Closing the window hides it and takes the app out of the Dock; the app
  /// keeps running behind its menu bar icon.
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    self.orderOut(nil)
    NSApp.setActivationPolicy(.accessory)
    return false
  }
}
