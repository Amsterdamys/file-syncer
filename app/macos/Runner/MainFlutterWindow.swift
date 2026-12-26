import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow, NSWindowDelegate {
  private(set) var shell: Shell?
  private(set) var drops: Drops?

  override func awakeFromNib() {
    // Start Dart now: a view controller alone starts it only when its view
    // first appears, which never happens when the app starts hidden at login.
    let engine = FlutterEngine(name: "main", project: FlutterDartProject())
    engine.run(withEntrypoint: nil)
    let flutterViewController = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
    self.contentViewController = flutterViewController
    // The title still names the window (the Window menu, Mission Control,
    // VoiceOver), but the title bar shows none: it has the colour of the
    // app's bar under it, which holds the app's mark and name, and the two
    // read as one bar.
    self.title = "File Syncer"
    self.titleVisibility = .hidden
    self.titlebarAppearsTransparent = true
    self.titlebarSeparatorStyle = .none
    self.backgroundColor = Tint.bar
    // The design's window, and the smallest it lays out in: the content,
    // under the title bar.
    self.contentMinSize = NSSize(width: 420, height: 540)
    self.setContentSize(NSSize(width: 810, height: 620))
    self.center()
    self.isReleasedWhenClosed = false
    // macOS must not bring the window back by itself after a login start.
    self.isRestorable = false
    self.delegate = self

    RegisterGeneratedPlugins(registry: flutterViewController)
    shell = Shell(messenger: engine.binaryMessenger)
    // Files dragged from Finder: the window is the place to drop on.
    drops = Drops(messenger: engine.binaryMessenger)
    self.registerForDraggedTypes([.fileURL])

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

  /// The Edit menu's Paste, and with it ⌘V, while no text is being typed:
  /// the files that were copied elsewhere.
  @objc func paste(_ sender: Any?) {
    drops?.paste()
  }

  override func validateMenuItem(_ item: NSMenuItem) -> Bool {
    if item.action == #selector(paste(_:)) { return drops?.canPaste ?? false }
    return super.validateMenuItem(item)
  }

  /// The system's title bar: a window whose title bar is transparent, as
  /// this one's is, gets no answer to a double-click there from macOS
  /// (seen on macOS 27). Where macOS did answer, the window has another
  /// size by now, or is in the Dock, and nothing is done twice.
  override func sendEvent(_ event: NSEvent) {
    guard event.type == .leftMouseUp, event.clickCount == 2, inTitleBar(event) else {
      if event.type == .leftMouseDown { sizeAtPress = frame.size }
      return super.sendEvent(event)
    }
    super.sendEvent(event)
    if frame.size == sizeAtPress, !isMiniaturized { barDoubleClicked() }
  }

  /// The window's size when the mouse was last pressed in it.
  private var sizeAtPress = NSSize.zero

  /// Whether `event` is on the title bar, beside its three buttons.
  private func inTitleBar(_ event: NSEvent) -> Bool {
    let at = event.locationInWindow
    guard at.y >= contentLayoutRect.maxY, at.y <= frame.height else { return false }
    let buttons: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
    return !buttons.contains { kind in
      guard let button = standardWindowButton(kind) else { return false }
      return button.convert(button.bounds, to: nil).insetBy(dx: -4, dy: -4).contains(at)
    }
  }

  /// A double-click on the title bar, or on the app's own bar, which
  /// stands under it and looks like a part of it: what the user's Mac does
  /// at a double-click on a title bar (System Settings, Desktop & Dock).
  func barDoubleClicked() {
    guard !styleMask.contains(.fullScreen) else { return }
    switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
    case "Minimize": miniaturize(nil)
    case "None": break
    default: zoom(nil)
    }
  }

  // What the system tells a window that files are dragged over: no view
  // of it takes them, so they come here.
  @objc func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    drops?.entered(sender) ?? []
  }

  @objc func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    drops?.updated(sender) ?? []
  }

  @objc func draggingExited(_ sender: NSDraggingInfo?) {
    drops?.exited()
  }

  @objc func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { true }

  @objc func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    drops?.dropped(sender) ?? false
  }
}
