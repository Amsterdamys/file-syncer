import Cocoa
import FlutterMacOS
import UserNotifications

/// The macOS side of the `screensync/shell` channel: everything the Dart
/// code can't do itself.
final class Shell: NSObject {
  private let channel: FlutterMethodChannel
  private var askPanel: NSPanel?
  private var askResult: FlutterResult?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "screensync/shell", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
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
      chooseFolder(current: args["current"] as? String ?? "", result)
    case "showInFinder":
      Shell.reveal(folder: args["folder"] as? String ?? "",
                   names: args["names"] as? [String] ?? [])
      result(nil)
    case "ask":
      showAsk(text: args["text"] as? String ?? "", result)
    case "closeAsk":
      finishAsk(false)
      result(nil)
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

  private func chooseFolder(current: String, _ result: @escaping FlutterResult) {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.allowsMultipleSelection = false
    panel.prompt = "Choose"
    panel.message = "Choose where screenshots from your phone are saved"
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

  // MARK: The "Ask me first" pop-up

  private func showAsk(text: String, _ result: @escaping FlutterResult) {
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

    let save = NSButton(title: "Save", target: self, action: #selector(askSave))
    save.frame = NSRect(x: width - 110, y: 14, width: 90, height: 32)
    let decline = NSButton(title: "Decline", target: self, action: #selector(askDecline))
    decline.frame = NSRect(x: width - 206, y: 14, width: 90, height: 32)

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
