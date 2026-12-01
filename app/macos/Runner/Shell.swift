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
      showAsk(title: args["title"] as? String ?? "",
              detail: args["detail"] as? String ?? "",
              count: args["count"] as? String ?? "",
              size: args["size"] as? String ?? "",
              text: args["text"] as? String ?? "",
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

  /// Asks whether to save what another device wants to send. With a `title`
  /// the pop-up is the design's: the heading, the `detail` line under it and
  /// the box with the `count` and the `size`. Without one, the whole question
  /// arrives as `text` (a Dart side from before the redesign) and is shown
  /// alone, with no box.
  private func showAsk(title: String, detail: String, count: String, size: String,
                       text: String, save saveTitle: String, decline declineTitle: String,
                       _ result: @escaping FlutterResult) {
    finishAsk(false)  // one at a time

    let decline = PanelButton(declineTitle, target: self, action: #selector(askDecline))
    let save = PanelButton(saveTitle, look: .primary, target: self, action: #selector(askSave))
    let card = Card(fitting: [decline, save])
    if title.isEmpty {
      card.addQuestion(text)
    } else {
      card.addHeading(title)
      card.addDetail(detail)
      card.addParcel(count: count, size: size)
    }
    card.addButtons(right: [decline, save])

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

    let close = PanelButton(closeTitle, look: .quiet, target: self, action: #selector(textClose))
    let save = PanelButton(saveTitle, target: self, action: #selector(textSave))
    let copy = PanelButton(copyTitle, look: .primary, symbol: .copy,
                           target: self, action: #selector(textCopy))
    let card = Card(fitting: [close, save, copy])
    card.addHeading(title)
    card.addText(text)
    card.addButtons(left: [close], right: [save, copy])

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

/// The design's colours (`designs/redesign/studio.css`), each with its light
/// and its dark value. Used while drawing, they follow the appearance of the
/// view that draws, and so the system's light or dark setting.
private enum Tint {
  static let paper = pair(0xF8F6F1, 0x19212D)
  static let surface = pair(0xFFFEFA, 0x222E3B)
  static let ink = pair(0x19283B, 0xF3F1E9)
  static let muted = pair(0x596371, 0xB1BCC8)
  static let line = pair(0xD8DAD7, 0x42505C)
  static let accent = pair(0xAC3E17, 0xFFA877)
  /// A label on the accent colour.
  static let onAccent = pair(0xFFFEFA, 0x26190F)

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

/// The design's line symbols (`designs/redesign/icons.js`), on their grid of
/// 24 with y growing downwards.
private enum Symbol {
  case file, copy

  private var outline: NSBezierPath {
    let path = NSBezierPath()
    switch self {
    case .file:
      path.move(to: NSPoint(x: 6, y: 2.7))
      path.line(to: NSPoint(x: 13.6, y: 2.7))
      path.line(to: NSPoint(x: 19, y: 8.1))
      path.line(to: NSPoint(x: 19, y: 20.2))
      path.curve(to: NSPoint(x: 17.7, y: 21.5),
                 controlPoint1: NSPoint(x: 19, y: 20.9), controlPoint2: NSPoint(x: 18.4, y: 21.5))
      path.line(to: NSPoint(x: 6, y: 21.5))
      path.curve(to: NSPoint(x: 4.7, y: 20.2),
                 controlPoint1: NSPoint(x: 5.2, y: 21.5), controlPoint2: NSPoint(x: 4.7, y: 20.9))
      path.line(to: NSPoint(x: 4.7, y: 4))
      path.curve(to: NSPoint(x: 6, y: 2.7),
                 controlPoint1: NSPoint(x: 4.7, y: 3.2), controlPoint2: NSPoint(x: 5.2, y: 2.7))
      path.close()
      path.move(to: NSPoint(x: 13, y: 3))
      path.line(to: NSPoint(x: 13, y: 8.8))
      path.line(to: NSPoint(x: 18.8, y: 8.8))
    case .copy:
      path.appendRoundedRect(NSRect(x: 8, y: 8, width: 12.5, height: 13), xRadius: 2, yRadius: 2)
      path.move(to: NSPoint(x: 16, y: 5))
      path.appendArc(from: NSPoint(x: 16, y: 3), to: NSPoint(x: 14.5, y: 3), radius: 1.5)
      path.appendArc(from: NSPoint(x: 3, y: 3), to: NSPoint(x: 3, y: 4.5), radius: 1.5)
      path.appendArc(from: NSPoint(x: 3, y: 16), to: NSPoint(x: 4.5, y: 16), radius: 1.5)
      path.line(to: NSPoint(x: 5, y: 16))
    }
    return path
  }

  /// Draws the symbol into the square `box` of a view whose y grows
  /// downwards.
  func draw(in box: NSRect, color: NSColor) {
    let path = outline
    var fit = AffineTransform(translationByX: box.minX, byY: box.minY)
    fit.scale(box.width / 24)
    path.transform(using: fit)
    path.lineWidth = 1.75 * box.width / 24
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    color.setStroke()
    path.stroke()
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
  }

  override var canBecomeKey: Bool { return takesKeys }

  override var canBecomeMain: Bool { return false }
}

/// A button of the pop-ups, drawn in the design's colours and as wide as its
/// label needs (labels differ in length between languages). It answers a
/// click only. It never takes the keyboard and is nobody's default button, so
/// a key meant for another app cannot press it.
private final class PanelButton: NSControl {
  enum Look {
    /// The answer the pop-up leads to: filled with the accent colour.
    case primary
    /// Bordered, on the surface colour.
    case plain
    /// The words alone.
    case quiet
  }

  private let label: String
  private let look: Look
  private let symbol: Symbol?
  private var hovered = false { didSet { needsDisplay = true } }
  private var pressed = false { didSet { needsDisplay = true } }

  init(_ label: String, look: Look = .plain, symbol: Symbol? = nil,
       target: AnyObject, action: Selector) {
    self.label = label
    self.look = look
    self.symbol = symbol
    super.init(frame: .zero)
    self.target = target
    self.action = action
    // `.m-btn`: 32 high; on each side 14 of border and padding. A quiet
    // one starts at its first letter.
    var width = ceil(words.size().width) + (look == .quiet ? 15 : 28)
    if symbol != nil { width += 15 + 7 }
    setFrameSize(NSSize(width: width, height: 32))
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityLabel(label)
  }

  required init?(coder: NSCoder) { return nil }

  private var words: NSAttributedString {
    var color = look == .primary ? Tint.onAccent : Tint.ink
    var attributes: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 12.5, weight: .semibold)
    ]
    if look == .quiet {
      if pressed { color = Tint.muted }
      if hovered { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
    }
    attributes[.foregroundColor] = color
    return NSAttributedString(string: label, attributes: attributes)
  }

  override var isFlipped: Bool { return true }

  override func draw(_ dirtyRect: NSRect) {
    let shape = NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8)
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
      NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 7.5, yRadius: 7.5).stroke()
    case .quiet:
      break
    }
    let words = self.words
    let size = words.size()
    var x: CGFloat = look == .quiet ? 1 : 14
    if let symbol = symbol {
      symbol.draw(in: NSRect(x: x, y: (bounds.height - 15) / 2, width: 15, height: 15),
                  color: look == .primary ? Tint.onAccent : Tint.ink)
      x += 15 + 7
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

/// A rounded box on the paper colour with a thin border: the box with the
/// count, and the frame around a received text. `extra` draws on top of it.
private final class Box: NSView {
  private let radius: CGFloat
  private let extra: () -> Void

  init(frame: NSRect, radius: CGFloat, extra: @escaping () -> Void = {}) {
    self.radius = radius
    self.extra = extra
    super.init(frame: frame)
  }

  required init?(coder: NSCoder) { return nil }

  override var isFlipped: Bool { return true }

  override func draw(_ dirtyRect: NSRect) {
    Tint.paper.setFill()
    NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
    Tint.line.setStroke()
    NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
                 xRadius: radius - 0.5, yRadius: radius - 0.5).stroke()
    extra()
  }
}

/// The body of a pop-up: a rounded card in the surface colour with the
/// source line at its top (the app's icon and name). The rest is added from
/// the top down, the buttons last: they end the card and give it its height.
/// The measures are those of `.m-float` in `designs/redesign/mac.css`; y
/// grows downwards.
private final class Card: NSView {
  /// From the card's edge to what is in it: 1 of border and 19 of padding.
  private static let side: CGFloat = 20
  /// Where the next part starts.
  private var y: CGFloat = 33

  /// A card 425 wide, or as wide as the row of `buttons` needs.
  init(fitting buttons: [PanelButton]) {
    let row = buttons.reduce(CGFloat(0)) { $0 + $1.frame.width } + 7 * CGFloat(max(0, buttons.count - 1))
    let width = max(425, row + 12 + 2 * Card.side)
    super.init(frame: NSRect(x: 0, y: 0, width: width, height: y))

    // The design's icon is 20 with a tile of 18; the Mac's app icon keeps
    // more air around its tile, so it is drawn a little larger to match.
    let icon = NSImageView(frame: NSRect(x: 16, y: 12, width: 22, height: 22))
    icon.image = NSApp.applicationIconImage
    icon.imageScaling = .scaleProportionallyUpOrDown
    addSubview(icon)
    let name = Card.words("File Syncer", size: 11, weight: .semibold, color: Tint.muted)
    name.sizeToFit()
    name.setFrameOrigin(NSPoint(x: 43, y: 23 - (name.frame.height / 2).rounded()))
    addSubview(name)
  }

  required init?(coder: NSCoder) { return nil }

  override var isFlipped: Bool { return true }

  override func draw(_ dirtyRect: NSRect) {
    Tint.surface.setFill()
    NSBezierPath(roundedRect: bounds, xRadius: 15, yRadius: 15).fill()
    // A hairline of ink, 13 % strong.
    Tint.ink.withAlphaComponent(0.13).setStroke()
    NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 14.5, yRadius: 14.5).stroke()
  }

  /// The heading: large and tight. A long one (a long device name) wraps,
  /// up to three lines.
  func addHeading(_ text: String) {
    guard !text.isEmpty else { return }
    let field = Card.words(text, size: 24, weight: .semibold, color: Tint.ink, kern: -1, wraps: true)
    field.maximumNumberOfLines = 3
    field.cell?.truncatesLastVisibleLine = true
    y += 15
    y += put(field)
  }

  /// The line under the heading.
  func addDetail(_ text: String) {
    guard !text.isEmpty else { return }
    y += 8
    y += put(Card.words(text, size: 13, weight: .regular, color: Tint.muted, lineGap: 4, wraps: true)) + 2
  }

  /// The whole question as one sentence, for a pop-up without a heading.
  func addQuestion(_ text: String) {
    y += 15
    y += put(Card.words(text, size: 14, weight: .medium, color: Tint.ink, lineGap: 3, wraps: true)) + 2
  }

  /// The box that says how much is coming: a file symbol, the count, a thin
  /// divider and the size. Nothing when both are empty.
  func addParcel(count: String, size: String) {
    guard !count.isEmpty || !size.isEmpty else { return }
    y += 15
    let frame = NSRect(x: Card.side, y: y, width: bounds.width - 2 * Card.side, height: 51)
    let countField = Card.words(count, size: 13, weight: .bold, color: Tint.ink)
    let sizeField = Card.words(size, size: 12, weight: .regular, color: Tint.muted)
    countField.sizeToFit()
    sizeField.sizeToFit()
    // In the box: 14 of border and padding, the symbol (23), then 10
    // between the parts. A text field keeps 2 of air beside its words.
    let inner = frame.width - 14
    var x: CGFloat = 14 + 23 + 10
    var divider: CGFloat?
    if !count.isEmpty {
      countField.frame = NSRect(x: x - 2, y: ((51 - countField.frame.height) / 2).rounded(),
                                width: min(countField.frame.width, inner - x + 2),
                                height: countField.frame.height)
      x = countField.frame.maxX - 2 + 10
    }
    if !count.isEmpty && !size.isEmpty {
      divider = x
      x += 1 + 10
    }
    if !size.isEmpty {
      sizeField.frame = NSRect(x: x - 2, y: ((51 - sizeField.frame.height) / 2).rounded(),
                               width: max(0, min(sizeField.frame.width, inner - x + 2)),
                               height: sizeField.frame.height)
    }
    let box = Box(frame: frame, radius: 9) {
      Symbol.file.draw(in: NSRect(x: 14, y: 14, width: 23, height: 23), color: Tint.accent)
      if let divider = divider {
        Tint.line.setFill()
        NSRect(x: divider, y: 19, width: 1, height: 13).fill()
      }
    }
    if !count.isEmpty { box.addSubview(countField) }
    if !size.isEmpty { box.addSubview(sizeField) }
    addSubview(box)
    y += frame.height
  }

  /// A received text on the paper colour. It can be selected, and scrolls
  /// when it is long.
  func addText(_ text: String) {
    y += 14
    let box = Box(frame: NSRect(x: Card.side, y: y, width: bounds.width - 2 * Card.side, height: 124),
                  radius: 8)
    let scroll = NSScrollView(frame: box.bounds.insetBy(dx: 1, dy: 1))
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.borderType = .noBorder
    scroll.drawsBackground = false
    // Keeps a scroll bar off the box's rounded corners.
    scroll.wantsLayer = true
    scroll.layer?.cornerRadius = 7
    scroll.layer?.masksToBounds = true
    let view = NSTextView(frame: NSRect(origin: .zero, size: scroll.contentSize))
    view.isEditable = false
    view.isSelectable = true
    view.isRichText = false
    view.drawsBackground = false
    view.textContainerInset = NSSize(width: 15, height: 17)
    view.textContainer?.lineFragmentPadding = 0
    view.isVerticallyResizable = true
    view.autoresizingMask = [.width]
    view.textContainer?.widthTracksTextView = true
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineSpacing = 4
    view.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: [
      .font: NSFont.systemFont(ofSize: 14),
      .foregroundColor: Tint.ink,
      .paragraphStyle: paragraph,
    ]))
    scroll.documentView = view
    box.addSubview(scroll)
    addSubview(box)
    y += box.frame.height
  }

  /// The row of buttons that ends the card: `left` from the left edge,
  /// `right` up to the right edge, each in the order given.
  func addButtons(left: [PanelButton] = [], right: [PanelButton]) {
    y += 19
    var x = Card.side
    for button in left {
      button.setFrameOrigin(NSPoint(x: x, y: y))
      addSubview(button)
      x += button.frame.width + 7
    }
    x = bounds.width - Card.side
    for button in right.reversed() {
      x -= button.frame.width
      button.setFrameOrigin(NSPoint(x: x, y: y))
      addSubview(button)
      x -= 7
    }
    y += 32 + 18
    setFrameSize(NSSize(width: bounds.width, height: y))
  }

  /// Puts a wrapping text across the card at `y`, as high as it needs, and
  /// gives that height.
  private func put(_ field: NSTextField) -> CGFloat {
    // A text field keeps 2 of air beside its words.
    let width = bounds.width - 2 * Card.side + 4
    let needed = field.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: 10_000))
    let height = ceil(needed?.height ?? 0)
    field.frame = NSRect(x: Card.side - 2, y: y, width: width, height: height)
    addSubview(field)
    return height
  }

  /// Words that are only read: they cannot be selected and take no click.
  private static func words(_ text: String, size: CGFloat, weight: NSFont.Weight, color: NSColor,
                            kern: CGFloat = 0, lineGap: CGFloat = 0,
                            wraps: Bool = false) -> NSTextField {
    let field = wraps ? NSTextField(wrappingLabelWithString: "") : NSTextField(labelWithString: "")
    field.isSelectable = false
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineSpacing = lineGap
    paragraph.lineBreakMode = wraps ? .byWordWrapping : .byTruncatingTail
    field.attributedStringValue = NSAttributedString(string: text, attributes: [
      .font: NSFont.systemFont(ofSize: size, weight: weight),
      .foregroundColor: color,
      .kern: kern,
      .paragraphStyle: paragraph,
    ])
    return field
  }
}
