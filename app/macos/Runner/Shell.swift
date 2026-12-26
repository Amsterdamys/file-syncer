import Cocoa
import FlutterMacOS
import QuickLookThumbnailing
import UserNotifications

/// The macOS side of the `screensync/shell` channel: everything the Dart
/// code can't do itself.
final class Shell: NSObject {
  private let channel: FlutterMethodChannel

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

  /// The app menu's "Settings…" (⌘,): the Dart side opens its Settings
  /// page.
  func openSettings() {
    channel.invokeMethod("openSettings", arguments: nil)
  }

  /// The Help menu's own item: the Dart side opens the guide.
  func openHelp() {
    channel.invokeMethod("openHelp", arguments: nil)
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

  /// The small picture Quick Look makes of a file, as Finder shows it: of
  /// a film one of its frames, of a document its first page. `nil` for a
  /// file it has none for, rather than the icon of its kind. Quick Look
  /// reads the file in a process of its own.
  private func smallPicture(of path: String, side: Int, _ result: @escaping FlutterResult) {
    guard !path.isEmpty, side > 0 else { return result(nil) }
    let request = QLThumbnailGenerator.Request(
      fileAt: URL(fileURLWithPath: path),
      size: CGSize(width: side, height: side),
      scale: 1,
      representationTypes: .thumbnail)
    QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { made, _ in
      let bytes = made.flatMap { picture -> Data? in
        let opaque: [CGImageAlphaInfo] = [.none, .noneSkipFirst, .noneSkipLast]
        let jpeg = opaque.contains(picture.cgImage.alphaInfo)
        return NSBitmapImageRep(cgImage: picture.cgImage).representation(
          using: jpeg ? .jpeg : .png,
          properties: jpeg ? [.compressionFactor: 0.85] : [:])
      }
      DispatchQueue.main.async {
        result(bytes.map { FlutterStandardTypedData(bytes: $0) })
      }
    }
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
        settings: args["settings"] as? String ?? "Settings…",
        quit: args["quit"] as? String ?? "Quit",
        titles: args["titles"] as? [String: String] ?? [:])
      result(nil)
    case "setAppearance":
      // The title bar, the menus and the system's dialogs take the look
      // chosen in the app; "system", or anything else, follows macOS.
      switch args["appearance"] as? String {
      case "light": NSApp.appearance = NSAppearance(named: .aqua)
      case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
      default: NSApp.appearance = nil
      }
      result(nil)
    case "showInFinder":
      Shell.reveal(folder: args["folder"] as? String ?? "",
                   names: args["names"] as? [String] ?? [])
      result(nil)
    case "showWindow":
      // A question about incoming files or a received text is a page
      // inside the window: it comes forward as "Open File Syncer" does.
      (NSApp.delegate as? AppDelegate)?.showMainWindow()
      result(nil)
    case "zoomWindow":
      let app = NSApp.delegate as? AppDelegate
      (app?.mainFlutterWindow as? MainFlutterWindow)?.barDoubleClicked()
      result(nil)
    case "smallPicture":
      smallPicture(of: args["path"] as? String ?? "",
                   side: args["side"] as? Int ?? 0, result)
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
    // With no folder given (a folder to send), the panel opens where the
    // system last was.
    if !current.isEmpty {
      // The folder may not exist yet: start in the nearest one that does.
      var start = URL(fileURLWithPath: current, isDirectory: true)
      while !FileManager.default.fileExists(atPath: start.path) && start.path != "/" {
        start.deleteLastPathComponent()
      }
      panel.directoryURL = start
    }
    NSApp.activate(ignoringOtherApps: true)
    panel.begin { response in
      result(response == .OK ? panel.url?.path : nil)
    }
  }

  // MARK: File chooser

  /// The files to send: any kind, any number, and folders, whose files the
  /// Dart side then lists. An empty list when cancelled.
  private func chooseFiles(prompt: String, message: String, _ result: @escaping FlutterResult) {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = true
    panel.allowsMultipleSelection = true
    panel.prompt = prompt
    panel.message = message
    NSApp.activate(ignoringOtherApps: true)
    panel.begin { response in
      result(response == .OK ? panel.urls.map { $0.path } : [])
    }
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

/// The colour of the window's title bar (`MainFlutterWindow`), which
/// stands over the app's own bar: its light and its dark value, the
/// colours of the app's page (`Palette.paper`). Used while drawing, it
/// follows the look the app has: the system's, or the one chosen in the
/// settings (`setAppearance`).
enum Tint {
  static let bar = pair(0xFAF9FD, 0x151421)

  private static func pair(_ light: Int, _ dark: Int) -> NSColor {
    return NSColor(name: nil) { appearance in
      solid(appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
    }
  }

  private static func solid(_ hex: Int) -> NSColor {
    return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                   green: CGFloat((hex >> 8) & 0xFF) / 255,
                   blue: CGFloat(hex & 0xFF) / 255,
                   alpha: 1)
  }
}
