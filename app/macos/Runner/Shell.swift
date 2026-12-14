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

  /// The menu bar's "Show folder": the Dart side knows which folder.
  func showFolderFromMenu() {
    channel.invokeMethod("showFolder", arguments: nil)
  }

  /// The app menu's "Settings…" (⌘,): the Dart side opens its Settings
  /// page.
  func openSettings() {
    channel.invokeMethod("openSettings", arguments: nil)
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
        settings: args["settings"] as? String ?? "Settings…",
        quit: args["quit"] as? String ?? "Quit")
      result(nil)
    case "showInFinder":
      Shell.reveal(folder: args["folder"] as? String ?? "",
                   names: args["names"] as? [String] ?? [])
      result(nil)
    case "ask":
      showAsk(Question(args),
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

  // MARK: The "Ask me first" pop-up

  /// Asks whether to save what another device wants to send: what it comes
  /// to, who sends it, the files the sender listed and the folder they would
  /// go to, over Decline and Save.
  private func showAsk(_ question: Question, save saveTitle: String,
                       decline declineTitle: String, _ result: @escaping FlutterResult) {
    finishAsk(false)  // one at a time

    let decline = PanelButton(declineTitle, size: .large, target: self,
                              action: #selector(askDecline))
    let save = PanelButton(saveTitle, look: .primary, size: .large, symbol: .download,
                           target: self, action: #selector(askSave))
    let card = Card(asking: question, decline: decline, save: save)

    // The question can never take the keyboard: a key typed into another
    // app at that moment must not answer it. Only a click does.
    let panel = FloatingPanel(card, takesKeys: false)
    askPanel = panel
    askResult = result
    // Shown above everything without bringing the app forward, so it also
    // appears when the app was started hidden at login.
    NSApp.unhide(nil)
    panel.orderFrontRegardless()
    panel.invalidateShadow()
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

    let close = PanelButton(closeTitle, look: .link, size: .small, target: self,
                            action: #selector(textClose))
    let save = PanelButton(saveTitle, size: .small, target: self, action: #selector(textSave))
    let copy = PanelButton(copyTitle, look: .primary, size: .small, symbol: .copy,
                           target: self, action: #selector(textCopy))
    let card = Card(title: title, text: text, close: close, save: save, copy: copy)

    // Like the question, it does not take the keyboard by appearing, and no
    // key presses a button. Only after a click into the text may it have the
    // keyboard, so that the selected part can be copied with ⌘C.
    let panel = FloatingPanel(card, takesKeys: true)
    textPanel = panel
    textResult = result
    NSApp.unhide(nil)
    panel.orderFrontRegardless()
    panel.invalidateShadow()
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

// MARK: - What the two pop-ups are made of
//
// They are drawn as the approved desktop design draws them
// (`designs/desktop/screens/mac-incoming-offer.png` and
// `mac-received-text.png`), with the measures of its style sheets:
// `designs/mobile/transfers.css` for the question,
// `designs/desktop/preferences.css` for a text, and
// `designs/desktop/desktop.css` for the frame and the bar. In all of them
// y grows downwards.

/// What the question about incoming files says, as the Dart side sends it
/// (`ChannelShell.ask` in `app/lib/src/shell.dart`).
private struct Question {
  /// "Save incoming files?", and what the files come to: "3 files · 50.2 MB".
  let title: String
  let meta: String
  /// "From", and the name of the device that sends them.
  let fromTitle: String
  let from: String
  /// "Files", the first four files the sender listed, and how many more
  /// come with them ("and 2 more"; empty when none do). A sender that
  /// listed none has no files here.
  let filesTitle: String
  let files: [IncomingFile]
  let more: String
  /// "Save to", and the folder as the user knows it: "~/Documents/…".
  let saveToTitle: String
  let folder: String

  init(_ args: [String: Any]) {
    func words(_ key: String) -> String { return args[key] as? String ?? "" }
    title = words("title")
    meta = words("meta")
    fromTitle = words("fromTitle")
    from = words("from")
    filesTitle = words("filesTitle")
    files = (args["files"] as? [Any] ?? []).compactMap(IncomingFile.init)
    more = words("more")
    saveToTitle = words("saveToTitle")
    folder = words("folder")
  }
}

/// One file of the question: its name, its size in words, and what kind
/// of file its name says it is.
private struct IncomingFile {
  enum Kind: String {
    case image, video, other
  }

  let name: String
  let size: String
  let kind: Kind

  init?(_ item: Any) {
    guard let file = item as? [String: Any], let name = file["name"] as? String else {
      return nil
    }
    self.name = name
    size = file["size"] as? String ?? ""
    kind = Kind(rawValue: file["kind"] as? String ?? "") ?? .other
  }
}

/// The desktop design's colours, each with its light and its dark value,
/// under the names the app's own palette gives them (`Palette.desktopLight`
/// and `Palette.desktopDark` in `app/lib/src/design.dart`): a pop-up has the
/// colours of the window. Used while drawing, they follow the appearance of
/// the view that draws, and so the system's light or dark setting.
enum Tint {
  /// The page: the ground of the question, and the box of a received text.
  static let paper = pair(0xF7F7F5, 0x191A21)
  /// The bar at the top; also the window's title bar (`MainFlutterWindow`),
  /// over the app's own bar.
  static let bar = pair(0xFFFFFF, 0x252630)
  /// What lies on the page: the list, the name, the buttons and the foot;
  /// the ground of a received text.
  static let surface = pair(0xFFFFFF, 0x22242E)
  /// The ground of a file's tile.
  static let soft = pair(0xF1F1F5, 0x2B2E38)
  static let ink = pair(0x181C26, 0xF3F2F8)
  static let muted = pair(0x596172, 0xB3B6C6)
  static let line = pair(0xD9DCE2, 0x424550)
  static let accent = pair(0x4D43AC, 0xB2A7FF)
  /// A label on the accent colour.
  static let onAccent = pair(0xFFFFFF, 0x211C3B)
  /// The ground of a film's tile.
  static let tint = pair(0xEFEDFC, 0x312E47)
  /// A picture's symbol, and the ground of its tile.
  static let good = pair(0x097256, 0x83DBB9)
  static let goodSoft = pair(0xE7F4EF, 0x203B34)
  /// The edge round a pop-up: the design's frame of a window
  /// (`designs/desktop/desktop.css`). The app's own window has none in its
  /// palette, as macOS draws that window's edge.
  static let frame = pair(0x97999E, 0x4C4C55)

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

/// The design's line symbols (`app/lib/src/symbols.dart`, from
/// `designs/mobile/symbols.js`) and the app's mark, on their grid of 24
/// with y growing downwards.
private enum Symbol {
  case file, copy, folder, download, image, film
  /// The app's mark, which stands for a device: a phone in front of a
  /// screen that shows an arrow. Its phone is filled.
  case mark

  /// What is drawn as lines, and what is filled.
  private var shape: (lines: NSBezierPath, solid: NSBezierPath?) {
    func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { return NSPoint(x: x, y: y) }
    let path = NSBezierPath()
    var solid: NSBezierPath?
    switch self {
    case .file:
      path.move(to: p(6, 2.7))
      path.line(to: p(13.6, 2.7))
      path.line(to: p(19, 8.1))
      path.line(to: p(19, 20.2))
      path.curve(to: p(17.7, 21.5), controlPoint1: p(19, 20.9), controlPoint2: p(18.4, 21.5))
      path.line(to: p(6, 21.5))
      path.curve(to: p(4.7, 20.2), controlPoint1: p(5.2, 21.5), controlPoint2: p(4.7, 20.9))
      path.line(to: p(4.7, 4))
      path.curve(to: p(6, 2.7), controlPoint1: p(4.7, 3.2), controlPoint2: p(5.2, 2.7))
      path.close()
      path.move(to: p(13, 3))
      path.line(to: p(13, 8.8))
      path.line(to: p(18.8, 8.8))
    case .copy:
      path.appendRoundedRect(NSRect(x: 8, y: 8, width: 12.5, height: 13), xRadius: 2, yRadius: 2)
      path.move(to: p(16, 5))
      path.appendArc(from: p(16, 3), to: p(14.5, 3), radius: 1.5)
      path.appendArc(from: p(3, 3), to: p(3, 4.5), radius: 1.5)
      path.appendArc(from: p(3, 16), to: p(4.5, 16), radius: 1.5)
      path.line(to: p(5, 16))
    case .folder:
      path.move(to: p(3, 7))
      path.line(to: p(3, 5))
      path.curve(to: p(4.7, 3.3), controlPoint1: p(3, 4), controlPoint2: p(3.7, 3.3))
      path.line(to: p(9.7, 3.3))
      path.line(to: p(12, 6))
      path.line(to: p(19.3, 6))
      path.curve(to: p(21, 7.7), controlPoint1: p(20.3, 6), controlPoint2: p(21, 6.7))
      path.line(to: p(21, 18))
      path.curve(to: p(19.3, 19.7), controlPoint1: p(21, 19), controlPoint2: p(20.3, 19.7))
      path.line(to: p(4.7, 19.7))
      path.curve(to: p(3, 18), controlPoint1: p(3.7, 19.7), controlPoint2: p(3, 19))
      path.close()
      path.move(to: p(3, 9))
      path.line(to: p(21, 9))
    case .download:
      path.move(to: p(12, 3))
      path.line(to: p(12, 15))
      path.move(to: p(7, 10))
      path.line(to: p(12, 15))
      path.line(to: p(17, 10))
      path.move(to: p(4, 16))
      path.line(to: p(4, 20))
      path.line(to: p(20, 20))
      path.line(to: p(20, 16))
    case .image:
      path.appendRoundedRect(NSRect(x: 3, y: 3, width: 18, height: 18), xRadius: 2.5, yRadius: 2.5)
      path.appendOval(in: NSRect(x: 6.8, y: 6.8, width: 2.4, height: 2.4))
      path.move(to: p(4, 18))
      path.line(to: p(9, 13))
      path.line(to: p(12, 16))
      path.line(to: p(16.5, 10))
      path.line(to: p(20.5, 15))
    case .film:
      path.appendRoundedRect(NSRect(x: 3, y: 4, width: 18, height: 16), xRadius: 2, yRadius: 2)
      for x in [CGFloat(7), 17] {
        path.move(to: p(x, 4))
        path.line(to: p(x, 20))
      }
      for (from, y) in [(CGFloat(3), CGFloat(9)), (3, 15), (17, 9), (17, 15)] {
        path.move(to: p(from, y))
        path.line(to: p(from + 4, y))
      }
    case .mark:
      // The screen, with its foot.
      path.move(to: p(6.4, 8.3))
      path.line(to: p(6.4, 5.8))
      path.curve(to: p(8.2, 4), controlPoint1: p(6.4, 4.8), controlPoint2: p(7.2, 4))
      path.line(to: p(20.2, 4))
      path.curve(to: p(22, 5.8), controlPoint1: p(21.2, 4), controlPoint2: p(22, 4.8))
      path.line(to: p(22, 14.8))
      path.curve(to: p(20.2, 16.6), controlPoint1: p(22, 15.8), controlPoint2: p(21.2, 16.6))
      path.line(to: p(12.2, 16.6))
      path.move(to: p(15.6, 16.8))
      path.line(to: p(15.6, 19.4))
      path.move(to: p(12.7, 19.4))
      path.line(to: p(18.5, 19.4))
      // The arrow on the screen.
      path.move(to: p(13, 7.6))
      path.line(to: p(15.9, 10.4))
      path.line(to: p(13, 13.2))
      // The phone, with its button left open.
      let phone = NSBezierPath(roundedRect: NSRect(x: 1.6, y: 10, width: 8.8, height: 11.6),
                               xRadius: 1.9, yRadius: 1.9)
      phone.appendRoundedRect(NSRect(x: 4.55, y: 18.7, width: 2.9, height: 1.3),
                              xRadius: 0.65, yRadius: 0.65)
      phone.windingRule = .evenOdd
      solid = phone
    }
    return (path, solid)
  }

  /// Draws the symbol into the square `box` of a view whose y grows
  /// downwards.
  func draw(in box: NSRect, color: NSColor) {
    let (lines, solid) = shape
    var fit = AffineTransform(translationByX: box.minX, byY: box.minY)
    fit.scale(box.width / 24)
    lines.transform(using: fit)
    lines.lineWidth = (self == .mark ? 1.85 : 1.75) * box.width / 24
    lines.lineCapStyle = .round
    lines.lineJoinStyle = .round
    color.setStroke()
    lines.stroke()
    if let solid = solid {
      solid.transform(using: fit)
      color.setFill()
      solid.fill()
    }
  }
}

/// A pop-up that floats above other apps, on every space and over
/// full-screen apps, and never brings this app forward. It has no title bar:
/// the card inside draws all of it, the rounded corners too.
private final class FloatingPanel: NSPanel {
  private let takesKeys: Bool

  /// With `takesKeys` the panel may have the keyboard once something inside
  /// that needs it (a text to select) was clicked. Without, never.
  init(_ card: Card, takesKeys: Bool) {
    self.takesKeys = takesKeys
    super.init(contentRect: NSRect(origin: .zero, size: card.frame.size),
               styleMask: [.borderless, .nonactivatingPanel],
               backing: .buffered,
               defer: false)
    title = "File Syncer"
    isFloatingPanel = true
    level = .floating
    // A pop-up does not take the keyboard by appearing: a key typed into
    // another app at that moment must not answer it.
    becomesKeyOnlyIfNeeded = true
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    // The window itself is clear; its shadow follows the card's shape.
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    // No title bar to hold it by: it moves by its background.
    isMovableByWindowBackground = true
    contentView = card
    center()
    // A tall question stays whole on the screen: its buttons never go
    // under the Dock, its top never under the menu bar.
    if let visible = screen?.visibleFrame {
      var origin = frame.origin
      origin.y = min(max(origin.y, visible.minY), visible.maxY - frame.height)
      setFrameOrigin(origin)
    }
  }

  override var canBecomeKey: Bool { return takesKeys }

  override var canBecomeMain: Bool { return false }
}

/// A button of the pop-ups, drawn in the design's colours, as wide as its
/// words need (they differ in length between languages) unless it is given
/// more; its symbol and words stand in its middle. It answers a click only.
/// It never takes the keyboard and is nobody's default button, so a key
/// meant for another app cannot press it.
private final class PanelButton: NSControl {
  enum Look {
    /// The answer the pop-up leads to: filled with the accent colour.
    case primary
    /// Framed, on the surface colour.
    case plain
    /// The words alone, in the accent colour.
    case link
  }

  /// The question's buttons, as the design's `.tx-btn`: 48 high, rounded
  /// 10, words of 14, 12 of padding and the frame on each side, a symbol of
  /// 17. A text's, as its `.dp-button`: 34 high, rounded 8, words of 13, 11
  /// of padding and the frame (a link: 3 and none), a symbol of 16.
  enum Size {
    case large, small
  }

  private let label: String
  private let look: Look
  private let symbol: Symbol?
  private let radius: CGFloat
  private let face: NSFont
  private let kern: CGFloat
  private let symbolSize: CGFloat
  private var hovered = false { didSet { needsDisplay = true } }
  private var pressed = false { didSet { needsDisplay = true } }

  /// As wide as the symbol and the words need, with what stands at each
  /// side of them.
  let naturalWidth: CGFloat

  init(_ label: String, look: Look = .plain, size: Size, symbol: Symbol? = nil,
       target: AnyObject, action: Selector) {
    self.label = label
    self.look = look
    self.symbol = symbol
    let large = size == .large
    radius = large ? 10 : 8
    face = NSFont.systemFont(ofSize: large ? 14 : 13, weight: .semibold)
    kern = large ? -0.14 : 0
    symbolSize = large ? 17 : 16
    let side: CGFloat = large ? 13 : (look == .link ? 3 : 12)
    let words = NSAttributedString(string: label, attributes: [.font: face, .kern: kern])
    naturalWidth = ceil(words.size().width) + 2 * side + (symbol == nil ? 0 : symbolSize + 7)
    super.init(frame: NSRect(x: 0, y: 0, width: naturalWidth, height: large ? 48 : 34))
    self.target = target
    self.action = action
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityLabel(label)
  }

  required init?(coder: NSCoder) { return nil }

  /// The colour of the words and of the symbol.
  private var foreground: NSColor {
    switch look {
    case .primary: return Tint.onAccent
    case .plain: return Tint.ink
    case .link: return pressed ? Tint.muted : Tint.accent
    }
  }

  private var words: NSAttributedString {
    var attributes: [NSAttributedString.Key: Any] = [
      .font: face,
      .kern: kern,
      .foregroundColor: foreground,
    ]
    if look == .link && hovered {
      attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
    }
    return NSAttributedString(string: label, attributes: attributes)
  }

  override var isFlipped: Bool { return true }

  override func draw(_ dirtyRect: NSRect) {
    let shape = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
    switch look {
    case .primary:
      Tint.accent.setFill()
      shape.fill()
      if hovered || pressed {
        NSColor.black.withAlphaComponent(pressed ? 0.14 : 0.06).setFill()
        shape.fill()
      }
    case .plain:
      Tint.surface.setFill()
      shape.fill()
      if hovered || pressed {
        Tint.accent.withAlphaComponent(pressed ? 0.16 : 0.08).setFill()
        shape.fill()
      }
      Tint.line.setStroke()
      NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
                   xRadius: radius - 0.5, yRadius: radius - 0.5).stroke()
    case .link:
      break
    }
    let words = self.words
    let size = words.size()
    let lead = symbol == nil ? 0 : symbolSize + 7
    var x = ((bounds.width - lead - ceil(size.width)) / 2).rounded()
    if let symbol = symbol {
      symbol.draw(in: NSRect(x: x, y: ((bounds.height - symbolSize) / 2).rounded(),
                             width: symbolSize, height: symbolSize),
                  color: foreground)
      x += lead
    }
    words.draw(at: NSPoint(x: x, y: ((bounds.height - size.height) / 2).rounded()))
  }

  // Only a click presses it, also while another app has the keyboard.

  override var acceptsFirstResponder: Bool { return false }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { return true }

  override var mouseDownCanMoveWindow: Bool { return false }

  override func mouseDown(with event: NSEvent) {
    pressed = true
  }

  override func mouseDragged(with event: NSEvent) {
    pressed = bounds.contains(convert(event.locationInWindow, from: nil))
  }

  override func mouseUp(with event: NSEvent) {
    let inside = pressed && bounds.contains(convert(event.locationInWindow, from: nil))
    pressed = false
    if inside { press() }
  }

  /// VoiceOver's way of clicking.
  override func accessibilityPerformPress() -> Bool {
    press()
    return true
  }

  private func press() {
    sendAction(action, to: target)
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    for area in trackingAreas { removeTrackingArea(area) }
    addTrackingArea(NSTrackingArea(
      rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
      owner: self, userInfo: nil))
  }

  override func mouseEntered(with event: NSEvent) { hovered = true }

  override func mouseExited(with event: NSEvent) { hovered = false }
}

/// A part of a pop-up that draws what it is given into its bounds, with y
/// growing downwards. A click on it moves the pop-up, as one on the ground
/// does.
private final class Drawn: NSView {
  private let drawing: (NSRect) -> Void

  init(frame: NSRect, drawing: @escaping (NSRect) -> Void) {
    self.drawing = drawing
    super.init(frame: frame)
  }

  required init?(coder: NSCoder) { return nil }

  override var isFlipped: Bool { return true }

  override func draw(_ dirtyRect: NSRect) {
    drawing(bounds)
  }
}

/// Fills `rect`, rounded by `radius`, with `fill`, and draws a line of the
/// line colour round it, inside it.
private func frameBox(_ rect: NSRect, radius: CGFloat, fill: NSColor) {
  fill.setFill()
  NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
  Tint.line.setStroke()
  NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5),
               xRadius: radius - 0.5, yRadius: radius - 0.5).stroke()
}

/// A text field keeps 2 of air beside its words, on each side.
private let air: CGFloat = 2

/// Words that are only read: they cannot be selected and take no click.
/// `lineHeight` is the design's line height, a multiple of `size`: the
/// lines then stand as far apart as there, each with its words in its
/// middle. (A heading the design sets tighter than the typeface does goes
/// through `placeHeading`.) A wrapping one breaks between words, and inside
/// a word too long for its line.
private func words(_ text: String, size: CGFloat, weight: NSFont.Weight = .regular,
                   color: NSColor, kern: CGFloat = 0, lineHeight: CGFloat? = nil,
                   wraps: Bool = true) -> NSTextField {
  let field = wraps ? NSTextField(wrappingLabelWithString: "") : NSTextField(labelWithString: "")
  field.isSelectable = false
  let font = NSFont.systemFont(ofSize: size, weight: weight)
  let paragraph = NSMutableParagraphStyle()
  paragraph.lineBreakMode = wraps ? .byWordWrapping : .byTruncatingTail
  var attributes: [NSAttributedString.Key: Any] = [
    .font: font,
    .foregroundColor: color,
    .kern: kern,
  ]
  if let multiple = lineHeight {
    let line = size * multiple
    let natural = NSLayoutManager().defaultLineHeight(for: font)
    if line > natural {
      paragraph.minimumLineHeight = line
      paragraph.maximumLineHeight = line
      // A text field puts what a line has over the typeface's own height
      // above the words; the design puts half of it under them.
      attributes[.baselineOffset] = (line - natural) / 2
    }
  }
  attributes[.paragraphStyle] = paragraph
  field.attributedStringValue = NSAttributedString(string: text, attributes: attributes)
  return field
}

/// Puts a heading into `view`, bold in the ink colour, with its words at
/// `x`, `y` and `width` wide; gives the room it takes. The design sets its
/// lines tighter than the typeface does (`lineHeight`, a multiple of
/// `size`), which would cut off the tops of its letters: it keeps the
/// typeface's line, set as far up as its first line stands in the design,
/// and takes as much room as one line takes there.
private func placeHeading(_ text: String, size: CGFloat, kern: CGFloat, lineHeight: CGFloat,
                          in view: NSView, x: CGFloat, y: CGFloat, width: CGFloat) -> CGFloat {
  let font = NSFont.systemFont(ofSize: size, weight: .bold)
  let tighter = max(0, NSLayoutManager().defaultLineHeight(for: font) - size * lineHeight)
  let field = words(text, size: size, weight: .bold, color: Tint.ink, kern: kern)
  let height = place(field, in: view, x: x, y: y - (tighter / 2).rounded(), width: width)
  return (height - tighter).rounded()
}

/// How high `field` is with `width` for its words.
private func heightOf(_ field: NSTextField, width: CGFloat) -> CGFloat {
  let size = field.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: width + 2 * air,
                                                    height: 10_000))
  return ceil(size?.height ?? 0)
}

/// How wide `field`'s words are on one line.
private func widthOf(_ field: NSTextField) -> CGFloat {
  let size = field.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: 100_000, height: 10_000))
  return max(0, ceil(size?.width ?? 0) - 2 * air)
}

/// Puts `field` into `view` with its words at `x`, `y` and `width` wide,
/// as high as they need there; gives that height.
@discardableResult
private func place(_ field: NSTextField, in view: NSView, x: CGFloat, y: CGFloat,
                   width: CGFloat) -> CGFloat {
  let height = heightOf(field, width: width)
  field.frame = NSRect(x: x - air, y: y, width: width + 2 * air, height: height)
  view.addSubview(field)
  return height
}

/// The name of the device that sends, in a frame with the app's mark
/// before it, as the design's `.tx-people li`: rounded 9, 7 and 9 of
/// padding, the mark 18 and 7 after it. A name too long for `room` wraps.
private func nameChip(_ name: String, room: CGFloat) -> NSView {
  let label = words(name, size: 14, weight: .semibold, color: Tint.ink, lineHeight: 1.3)
  let before: CGFloat = 1 + 9 + 18 + 7
  let after: CGFloat = 9 + 1
  let width = min(widthOf(label), room - before - after)
  let height = heightOf(label, width: width)
  let inner = max(18, height)
  let chip = Drawn(frame: NSRect(x: 0, y: 0, width: before + width + after,
                                 height: inner + 2 * (1 + 7))) { bounds in
    frameBox(bounds, radius: 9, fill: Tint.surface)
    Symbol.mark.draw(in: NSRect(x: 1 + 9, y: ((bounds.height - 18) / 2).rounded(),
                                width: 18, height: 18),
                     color: Tint.muted)
  }
  place(label, in: chip, x: before, y: 1 + 7 + ((inner - height) / 2).rounded(), width: width)
  return chip
}

/// The files of the question, as the design's `.tx-file-list`: in a frame
/// rounded 15 on the surface colour, with a line between them, each a row
/// at least 61 high with 9 and 12 of padding: the file's tile (33 by 38),
/// and 10 after it its name over its size.
private func fileList(_ files: [IncomingFile], width: CGFloat) -> NSView {
  let textX: CGFloat = 1 + 12 + 33 + 10
  let textWidth = width - textX - 12 - 1
  var labels: [(NSTextField, NSRect)] = []
  var tiles: [(NSRect, IncomingFile.Kind)] = []
  var lines: [CGFloat] = []
  var y: CGFloat = 1
  for (index, file) in files.enumerated() {
    if index > 0 {
      lines.append(y)
      y += 1
    }
    let name = words(file.name, size: 15, weight: .semibold, color: Tint.ink, kern: -0.27,
                     lineHeight: 1.25)
    let size = words(file.size, size: 12, color: Tint.muted, lineHeight: 1.3)
    let nameHeight = heightOf(name, width: textWidth)
    let sizeHeight = heightOf(size, width: textWidth)
    let text = nameHeight + 3 + sizeHeight
    let row = max(61, text + 2 * 9)
    let top = y + ((row - text) / 2).rounded()
    labels.append((name, NSRect(x: textX - air, y: top,
                                width: textWidth + 2 * air, height: nameHeight)))
    labels.append((size, NSRect(x: textX - air, y: top + nameHeight + 3,
                                width: textWidth + 2 * air, height: sizeHeight)))
    tiles.append((NSRect(x: 1 + 12, y: y + ((row - 38) / 2).rounded(), width: 33, height: 38),
                  file.kind))
    y += row
  }
  let list = Drawn(frame: NSRect(x: 0, y: 0, width: width, height: y + 1)) { bounds in
    frameBox(bounds, radius: 15, fill: Tint.surface)
    Tint.line.setFill()
    for line in lines {
      NSRect(x: 1, y: line, width: bounds.width - 2, height: 1).fill(using: .sourceOver)
    }
    for (tile, kind) in tiles {
      fileTile(tile, kind: kind)
    }
  }
  for (field, frame) in labels {
    field.frame = frame
    list.addSubview(field)
  }
  return list
}

/// A file's tile, as the window draws it (`FileTile` in
/// `app/lib/src/transfer_parts.dart`): a picture on the good colour's soft
/// ground, a film on the tint, any other file on the soft colour, each
/// with its symbol of 21 in the middle, rounded 8.
private func fileTile(_ rect: NSRect, kind: IncomingFile.Kind) {
  let back: NSColor, front: NSColor, symbol: Symbol
  switch kind {
  case .image: (back, front, symbol) = (Tint.goodSoft, Tint.good, .image)
  case .video: (back, front, symbol) = (Tint.tint, Tint.accent, .film)
  case .other: (back, front, symbol) = (Tint.soft, Tint.muted, .file)
  }
  back.setFill()
  NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8).fill()
  symbol.draw(in: NSRect(x: rect.midX - 10.5, y: rect.midY - 10.5, width: 21, height: 21),
              color: front)
}

/// The folder, as the design's `.tx-save-folder`: its symbol of 16 and,
/// 7 after it, its name, both muted; the symbol stands across from the
/// middle of the name.
private func folderLine(_ folder: String, width: CGFloat) -> NSView {
  let label = words(folder, size: 13, color: Tint.muted, lineHeight: 1.45)
  let textWidth = width - 16 - 7
  let height = heightOf(label, width: textWidth)
  let total = max(16, height)
  let line = Drawn(frame: NSRect(x: 0, y: 0, width: width, height: total)) { bounds in
    Symbol.folder.draw(in: NSRect(x: 0, y: ((bounds.height - 16) / 2).rounded(),
                                  width: 16, height: 16),
                       color: Tint.muted)
  }
  place(label, in: line, x: 16 + 7, y: ((total - height) / 2).rounded(), width: textWidth)
  return line
}

/// What the question shows between its bar and its foot, as the design's
/// `.tx-scroll`: 26 of air over it, 20 at its sides and under it.
private final class QuestionSheet: NSView {
  private static let side: CGFloat = 20

  init(_ question: Question, width: CGFloat) {
    super.init(frame: NSRect(x: 0, y: 0, width: width, height: 0))
    let side = QuestionSheet.side
    let inner = width - 2 * side
    var y: CGFloat = 26

    // `.tx-head`: the heading and, 8 under it, what the files come to;
    // 23 under these the sections, 21 apart.
    y += placeHeading(question.title, size: 35, kern: -1.75, lineHeight: 1.09,
                      in: self, x: side, y: y, width: inner)
    if !question.meta.isEmpty {
      y += 8
      y += place(words(question.meta, size: 14, color: Tint.muted, lineHeight: 1.4),
                 in: self, x: side, y: y, width: inner)
    }
    y += 23

    // Who sends.
    y += sectionTitle(question.fromTitle, y: y, width: inner)
    y += put(nameChip(question.from, room: inner), y: y)

    // The files the sender listed, and how many more come.
    if !question.files.isEmpty {
      y += 21
      y += sectionTitle(question.filesTitle, y: y, width: inner)
      y += put(fileList(question.files, width: inner), y: y)
      if !question.more.isEmpty {
        y += 8
        y += place(words(question.more, size: 13, color: Tint.muted, lineHeight: 1.45),
                   in: self, x: side, y: y, width: inner)
      }
    }

    // Where they go.
    y += 21
    y += sectionTitle(question.saveToTitle, y: y, width: inner)
    y += put(folderLine(question.folder, width: inner), y: y)

    setFrameSize(NSSize(width: width, height: y + 20))
  }

  required init?(coder: NSCoder) { return nil }

  override var isFlipped: Bool { return true }

  /// The heading of a section, as the design's `.tx-section-title h2`,
  /// with 8 under it; gives the height of both.
  private func sectionTitle(_ text: String, y: CGFloat, width: CGFloat) -> CGFloat {
    let title = words(text, size: 16, weight: .bold, color: Tint.ink, kern: -0.4, lineHeight: 1.3)
    return place(title, in: self, x: QuestionSheet.side, y: y, width: width) + 8
  }

  /// Puts `part` at the left at `y`; gives its height.
  private func put(_ part: NSView, y: CGFloat) -> CGFloat {
    part.setFrameOrigin(NSPoint(x: QuestionSheet.side, y: y))
    addSubview(part)
    return part.frame.height
  }
}

/// The body of a pop-up: rounded 12, with the design's frame of a window
/// round it and, at its top, the bar with the app's icon and name
/// (`.desk-window` and `#windowbar` in `designs/desktop/desktop.css`).
private final class Card: NSView {
  /// As wide as the design's panels, unless the buttons need more.
  private static let width: CGFloat = 480
  /// The frame round the card.
  private static let edge: CGFloat = 1
  /// Where the bar ends: the frame, the bar (48) and the line under it.
  private static let barEnd: CGFloat = 50

  /// The colour under the bar.
  private let ground: NSColor
  /// Where the question's foot begins, with its line; none for a text.
  private var footTop: CGFloat?

  private init(width: CGFloat, ground: NSColor) {
    self.ground = ground
    super.init(frame: NSRect(x: 0, y: 0, width: width, height: Card.barEnd))
    // The design's icon is 20 with a tile of 18, 18 from the edge; the
    // Mac's app icon keeps more air around its tile, so it is drawn a
    // little larger to match.
    let icon = NSImageView(frame: NSRect(x: Card.edge + 18 - 1, y: Card.edge + 13,
                                         width: 22, height: 22))
    icon.image = NSApp.applicationIconImage
    icon.imageScaling = .scaleProportionallyUpOrDown
    addSubview(icon)
    let name = words("File Syncer", size: 13, weight: .bold, color: Tint.ink, kern: -0.35,
                     wraps: false)
    let height = heightOf(name, width: 1_000)
    place(name, in: self, x: Card.edge + 18 + 20 + 7,
          y: Card.edge + ((48 - height) / 2).rounded(), width: widthOf(name))
  }

  required init?(coder: NSCoder) { return nil }

  /// The question about incoming files: under the bar, what scrolls when
  /// the screen is too short for all of it (the heading, who sends, the
  /// files, the folder); at the bottom the foot with Decline and Save,
  /// half of it each (`.tx-foot`: 13 of padding over the buttons, 16 under
  /// them, 20 at the sides, 9 between them).
  convenience init(asking question: Question, decline: PanelButton, save: PanelButton) {
    let side: CGFloat = 20
    let between: CGFloat = 9
    let width = max(Card.width,
                    2 * (Card.edge + side) + 2 * max(decline.naturalWidth, save.naturalWidth)
                      + between)
    self.init(width: width, ground: Tint.paper)

    let sheet = QuestionSheet(question, width: width - 2 * Card.edge)
    let foot: CGFloat = 1 + 13 + 48 + 16
    let screen = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame.height ?? 800
    let room = max(160, screen - 2 * 40 - Card.barEnd - foot - Card.edge)
    let middle = min(sheet.frame.height, room)
    let scroll = NSScrollView(frame: NSRect(x: Card.edge, y: Card.barEnd,
                                            width: width - 2 * Card.edge, height: middle))
    scroll.drawsBackground = false
    scroll.contentView.drawsBackground = false
    scroll.borderType = .noBorder
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    if sheet.frame.height <= middle {
      scroll.verticalScrollElasticity = .none
    }
    scroll.documentView = sheet
    addSubview(scroll)

    let top = Card.barEnd + middle
    footTop = top
    let half = floor((width - 2 * (Card.edge + side) - between) / 2)
    decline.frame = NSRect(x: Card.edge + side, y: top + 1 + 13, width: half, height: 48)
    save.frame = NSRect(x: width - Card.edge - side - half, y: top + 1 + 13,
                        width: half, height: 48)
    addSubview(decline)
    addSubview(save)
    setFrameSize(NSSize(width: width, height: top + foot + Card.edge))
  }

  /// A text that arrived: under the bar the heading, the text in its box,
  /// and the buttons, Close at the left, Save as file and Copy at the
  /// right; 19 of air round them and 15 between them (`.dp-message-body`
  /// in `designs/desktop/preferences.css`).
  convenience init(title: String, text: String, close: PanelButton, save: PanelButton,
                   copy: PanelButton) {
    let pad: CGFloat = 19
    let row = close.naturalWidth + 12 + save.naturalWidth + 7 + copy.naturalWidth
    let width = max(Card.width, row + 2 * (Card.edge + pad))
    self.init(width: width, ground: Tint.surface)

    let left = Card.edge + pad
    let inner = width - 2 * left
    var y = Card.barEnd + pad
    y += placeHeading(title, size: 25, kern: -1.125, lineHeight: 1.13,
                      in: self, x: left, y: y, width: inner)
    y += 15
    // As high as the design's panel leaves it under a heading of one line.
    let quote = quoteBox(text, frame: NSRect(x: left, y: y, width: inner, height: 107))
    addSubview(quote)
    y += quote.frame.height + 15 + 4
    close.frame = NSRect(x: left, y: y, width: close.naturalWidth, height: 34)
    copy.frame = NSRect(x: width - left - copy.naturalWidth, y: y,
                        width: copy.naturalWidth, height: 34)
    save.frame = NSRect(x: copy.frame.minX - 7 - save.naturalWidth, y: y,
                        width: save.naturalWidth, height: 34)
    for button in [close, save, copy] {
      addSubview(button)
    }
    setFrameSize(NSSize(width: width, height: y + 34 + pad + Card.edge))
  }

  override var isFlipped: Bool { return true }

  override func draw(_ dirtyRect: NSRect) {
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: bounds, xRadius: 12, yRadius: 12).addClip()
    ground.setFill()
    bounds.fill(using: .sourceOver)
    Tint.bar.setFill()
    NSRect(x: 0, y: 0, width: bounds.width, height: Card.barEnd - 1).fill(using: .sourceOver)
    Tint.line.setFill()
    NSRect(x: 0, y: Card.barEnd - 1, width: bounds.width, height: 1).fill(using: .sourceOver)
    if let top = footTop {
      Tint.surface.setFill()
      NSRect(x: 0, y: top, width: bounds.width, height: bounds.height - top)
        .fill(using: .sourceOver)
      Tint.line.setFill()
      NSRect(x: 0, y: top, width: bounds.width, height: 1).fill(using: .sourceOver)
    }
    NSGraphicsContext.restoreGraphicsState()
    Tint.frame.setStroke()
    NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 11.5, yRadius: 11.5)
      .stroke()
  }
}

/// A received text, as the design's `.dp-message-body blockquote`: on the
/// page's colour in a frame rounded 9, 14 of air round its words, which
/// are 14 with lines 1.55 apart. It can be selected, and scrolls when it
/// is long.
private func quoteBox(_ text: String, frame: NSRect) -> NSView {
  let box = Drawn(frame: frame) { bounds in
    frameBox(bounds, radius: 9, fill: Tint.paper)
  }
  let scroll = NSScrollView(frame: box.bounds.insetBy(dx: 1, dy: 1))
  scroll.hasVerticalScroller = true
  scroll.autohidesScrollers = true
  scroll.borderType = .noBorder
  scroll.drawsBackground = false
  // Keeps a scroll bar off the box's rounded corners.
  scroll.wantsLayer = true
  scroll.layer?.cornerRadius = 8
  scroll.layer?.masksToBounds = true
  let font = NSFont.systemFont(ofSize: 14)
  let line = (14 * 1.55).rounded()
  let natural = NSLayoutManager().defaultLineHeight(for: font)
  let view = NSTextView(frame: NSRect(origin: .zero, size: scroll.contentSize))
  view.isEditable = false
  view.isSelectable = true
  view.isRichText = false
  view.drawsBackground = false
  // A text view puts what a line has over the typeface's own height above
  // the words, where the design puts half of it under them: the text
  // starts that half higher. (Moved down within the line instead, the
  // lines would stand closer.)
  view.textContainerInset = NSSize(width: 14, height: 14 - (line - natural) / 2)
  view.textContainer?.lineFragmentPadding = 0
  view.minSize = NSSize(width: 0, height: scroll.contentSize.height)
  view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                        height: CGFloat.greatestFiniteMagnitude)
  view.isVerticallyResizable = true
  view.autoresizingMask = [.width]
  view.textContainer?.widthTracksTextView = true
  let paragraph = NSMutableParagraphStyle()
  paragraph.minimumLineHeight = line
  paragraph.maximumLineHeight = line
  view.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: [
    .font: font,
    .foregroundColor: Tint.ink,
    .paragraphStyle: paragraph,
  ]))
  scroll.documentView = view
  box.addSubview(scroll)
  return box
}
