import Cocoa
import FlutterMacOS
import UserNotifications

/// The macOS side of the `screensync/shell` channel: everything the Dart
/// code can't do itself.
final class Shell: NSObject {
  private let channel: FlutterMethodChannel
  private var askPanel: NSPanel?
  private var askResult: FlutterResult?
  private var textPanel: NSPanel?
  private var textResult: FlutterResult?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "screensync/shell", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  /// Puts buttons in a row that ends at `fromRight`, the first one
  /// rightmost, each as wide as its title needs (titles differ in length
  /// between languages) and at least 90 wide.
  static func layOut(_ buttons: [NSButton], fromRight right: CGFloat) {
    var x = right
    for button in buttons {
      button.sizeToFit()
      let width = max(90, button.frame.width + 12)
      x -= width
      button.frame = NSRect(x: x, y: 14, width: width, height: 32)
      x -= 6
    }
  }

  /// The menu bar's "Show folder": the Dart side knows which folder.
  func showFolderFromMenu() {
    channel.invokeMethod("showFolder", arguments: nil)
  }

  /// Opens `folder` in Finder with the `names` that still exist selected;
  /// with none of them left, just opens the folder.
  static func reveal(folder: String, names: [String]) {
    let base = URL(fileURLWithPath: folder, isDirectory: true)
    let urls = names
      .map { base.appendingPathComponent($0) }
      .filter { FileManager.default.fileExists(atPath: $0.path) }
    if urls.isEmpty {
      NSWorkspace.shared.open(base)
    } else {
      NSWorkspace.shared.activateFileViewerSelecting(urls)
    }
    // From an app in the background, the call above selects the files but
    // leaves Finder behind other windows. Opening Finder itself brings it
    // forward.
    let finder = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
    let config = NSWorkspace.OpenConfiguration()
    config.activates = true
    NSWorkspace.shared.openApplication(at: finder, configuration: config)
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "chooseFolder":
      chooseFolder(current: args["current"] as? String ?? "",
                   prompt: args["prompt"] as? String ?? "Choose",
                   message: args["message"] as? String ?? "", result)
    case "chooseFiles":
      chooseFiles(prompt: args["prompt"] as? String ?? "Send",
                  message: args["message"] as? String ?? "", result)
    case "setMenu":
      (NSApp.delegate as? AppDelegate)?.setMenu(
        open: args["open"] as? String ?? "Open File Syncer",
        showFolder: args["showFolder"] as? String ?? "Show folder",
        quit: args["quit"] as? String ?? "Quit")
      result(nil)
    case "showInFinder":
      Shell.reveal(folder: args["folder"] as? String ?? "",
                   names: args["names"] as? [String] ?? [])
      result(nil)
    case "ask":
      showAsk(text: args["text"] as? String ?? "",
              save: args["save"] as? String ?? "Save",
              decline: args["decline"] as? String ?? "Decline", result)
    case "closeAsk":
      finishAsk(false)
      result(nil)
    case "showText":
      showText(title: args["title"] as? String ?? "",
               text: args["text"] as? String ?? "",
               copy: args["copy"] as? String ?? "Copy",
               save: args["save"] as? String ?? "Save as file",
               close: args["close"] as? String ?? "Close", result)
    case "copyText":
      let pasteboard = NSPasteboard.general
      pasteboard.clearContents()
      pasteboard.setString(args["text"] as? String ?? "", forType: .string)
      result(nil)
    case "allowNotifications":
      UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
        DispatchQueue.main.async { result(granted) }
      }
    case "notify":
      notify(title: args["title"] as? String ?? "",
             body: args["body"] as? String ?? "",
             folder: args["folder"] as? String ?? "",
             names: args["names"] as? [String] ?? [],
             result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: Folder chooser

  private func chooseFolder(current: String, prompt: String, message: String,
                            _ result: @escaping FlutterResult) {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.allowsMultipleSelection = false
    panel.prompt = prompt
    panel.message = message
    // The folder may not exist yet: start in the nearest one that does.
    var start = URL(fileURLWithPath: current, isDirectory: true)
    while !FileManager.default.fileExists(atPath: start.path) && start.path != "/" {
      start.deleteLastPathComponent()
    }
    panel.directoryURL = start
    NSApp.activate(ignoringOtherApps: true)
    panel.begin { response in
      result(response == .OK ? panel.url?.path : nil)
    }
  }

  // MARK: File chooser

  /// The files to send: any kind, any number. An empty list when cancelled.
  private func chooseFiles(prompt: String, message: String, _ result: @escaping FlutterResult) {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = false
    panel.canChooseFiles = true
    panel.allowsMultipleSelection = true
    panel.prompt = prompt
    panel.message = message
    NSApp.activate(ignoringOtherApps: true)
    panel.begin { response in
      result(response == .OK ? panel.urls.map { $0.path } : [])
    }
  }

  // MARK: The "Ask me first" pop-up

  private func showAsk(text: String, save saveTitle: String, decline declineTitle: String,
                       _ result: @escaping FlutterResult) {
    finishAsk(false)  // one at a time

    let width: CGFloat = 420
    let height: CGFloat = 132
    let panel = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: width, height: height),
      styleMask: [.titled, .nonactivatingPanel],
      backing: .buffered,
      defer: false)
    panel.title = "File Syncer"
    panel.isFloatingPanel = true
    panel.level = .floating
    // The pop-up never takes the keyboard: a key typed into another app at
    // that moment must not answer it. Only a click does.
    panel.becomesKeyOnlyIfNeeded = true
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

    let icon = NSImageView(frame: NSRect(x: 20, y: height - 84, width: 64, height: 64))
    icon.image = NSApp.applicationIconImage
    icon.imageScaling = .scaleProportionallyUpOrDown

    let label = NSTextField(wrappingLabelWithString: text)
    label.font = NSFont.systemFont(ofSize: 14, weight: .medium)
    label.frame = NSRect(x: 100, y: height - 84, width: width - 120, height: 60)

    let save = NSButton(title: saveTitle, target: self, action: #selector(askSave))
    let decline = NSButton(title: declineTitle, target: self, action: #selector(askDecline))
    Shell.layOut([save, decline], fromRight: width - 20)

    for view in [icon, label, decline, save] {
      panel.contentView?.addSubview(view)
    }
    panel.center()
    askPanel = panel
    askResult = result
    // Shown above everything without bringing the app forward, so it also
    // appears when the app was started hidden at login.
    NSApp.unhide(nil)
    panel.orderFrontRegardless()
  }

  @objc private func askSave() { finishAsk(true) }

  @objc private func askDecline() { finishAsk(false) }

  private func finishAsk(_ save: Bool) {
    guard let result = askResult else { return }
    askResult = nil
    askPanel?.orderOut(nil)
    askPanel = nil
    result(save)
  }

  // MARK: A received text

  /// Shows a text that arrived, with Close, Save as file and Copy. The
  /// result is the button clicked: "close", "save" or "copy".
  private func showText(title: String, text: String, copy copyTitle: String,
                        save saveTitle: String, close closeTitle: String,
                        _ result: @escaping FlutterResult) {
    finishText("close")  // one at a time; the Dart side queues them

    let width: CGFloat = 480
    let height: CGFloat = 320
    let panel = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: width, height: height),
      styleMask: [.titled, .nonactivatingPanel],
      backing: .buffered,
      defer: false)
    panel.title = "File Syncer"
    panel.isFloatingPanel = true
    panel.level = .floating
    // Like the question: a key typed into another app must not answer it.
    panel.becomesKeyOnlyIfNeeded = true
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

    let heading = NSTextField(labelWithString: title)
    heading.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
    heading.lineBreakMode = .byTruncatingTail
    heading.frame = NSRect(x: 20, y: height - 40, width: width - 40, height: 20)

    let scroll = NSScrollView(frame: NSRect(x: 20, y: 60, width: width - 40, height: height - 112))
    scroll.hasVerticalScroller = true
    scroll.borderType = .bezelBorder
    let view = NSTextView(frame: NSRect(origin: .zero, size: scroll.contentSize))
    view.isEditable = false
    view.isSelectable = true
    view.isRichText = false
    view.font = NSFont.systemFont(ofSize: 13)
    view.textContainerInset = NSSize(width: 6, height: 6)
    view.isVerticallyResizable = true
    view.autoresizingMask = [.width]
    view.textContainer?.widthTracksTextView = true
    view.string = text
    scroll.documentView = view

    let copy = NSButton(title: copyTitle, target: self, action: #selector(textCopy))
    let save = NSButton(title: saveTitle, target: self, action: #selector(textSave))
    Shell.layOut([copy, save], fromRight: width - 20)
    let close = NSButton(title: closeTitle, target: self, action: #selector(textClose))
    close.sizeToFit()
    close.frame = NSRect(x: 20, y: 14, width: max(90, close.frame.width + 12), height: 32)

    for view in [heading, scroll, close, save, copy] as [NSView] {
      panel.contentView?.addSubview(view)
    }
    panel.center()
    textPanel = panel
    textResult = result
    NSApp.unhide(nil)
    panel.orderFrontRegardless()
  }

  @objc private func textCopy() { finishText("copy") }

  @objc private func textSave() { finishText("save") }

  @objc private func textClose() { finishText("close") }

  private func finishText(_ action: String) {
    guard let result = textResult else { return }
    textResult = nil
    textPanel?.orderOut(nil)
    textPanel = nil
    result(action)
  }

  // MARK: Notifications

  private func notify(title: String, body: String, folder: String, names: [String],
                      _ result: @escaping FlutterResult) {
    let center = UNUserNotificationCenter.current()
    center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
      guard granted else {
        DispatchQueue.main.async { result(false) }
        return
      }
      let content = UNMutableNotificationContent()
      content.title = title
      content.body = body
      content.sound = .default
      content.userInfo = ["folder": folder, "names": names]
      let request = UNNotificationRequest(
        identifier: UUID().uuidString, content: content, trigger: nil)
      center.add(request) { error in
        DispatchQueue.main.async { result(error == nil) }
      }
    }
  }
}
