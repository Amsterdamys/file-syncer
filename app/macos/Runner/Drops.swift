import Cocoa
import FlutterMacOS

/// Files that come into the window from Finder or another app, dragged,
/// pasted or shared: the macOS side of the `screensync/drops` channel. The window itself is the
/// place to drop on (`MainFlutterWindow` registers for files and hands
/// what the system tells it to this), so nothing lies over Flutter's
/// view. The Dart side says when drops are taken (`accept`); only then
/// does the pointer show that one is possible. It is told when files
/// come over the window (`entered`), leave it (`exited`) and are let go
/// there (`dropped`, with their paths).
///
/// Pasted: the Dart side asks for the files on the clipboard (`copied`),
/// and is told when Paste is chosen in the Edit menu (`paste`). Shared:
/// the Share menu's extension (`Share/ShareViewController.swift`) opens
/// the app with the files; they wait here, the Dart side is told
/// (`shared`) and takes them (`takeShared`).
final class Drops {
  private let channel: FlutterMethodChannel
  private(set) var accepts = false
  private var shared: [String] = []

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "screensync/drops", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      if call.method == "accept" {
        let args = call.arguments as? [String: Any] ?? [:]
        self?.accepts = args["on"] as? Bool ?? false
        result(nil)
      } else if call.method == "copied" {
        result(Drops.paths(NSPasteboard.general))
      } else if call.method == "takeShared" {
        result(self?.shared ?? [])
        self?.shared = []
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func paths(_ pasteboard: NSPasteboard) -> [String] {
    let urls = pasteboard.readObjects(
      forClasses: [NSURL.self],
      options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    return urls.map { $0.path }
  }

  private func paths(_ sender: NSDraggingInfo) -> [String] {
    Drops.paths(sender.draggingPasteboard)
  }

  /// Whether Paste in the Edit menu does something now: also when no
  /// file was copied, which the app then says. A menu's ⌘V is taken by
  /// the menu before Flutter hears of it.
  var canPaste: Bool { accepts }

  func paste() {
    channel.invokeMethod("paste", arguments: nil)
  }

  /// Files another app hands over to be sent. Before the Dart side runs
  /// nobody hears `shared`; it asks by itself when it has started.
  func share(_ urls: [URL]) {
    let files = urls.filter(\.isFileURL).map(\.path)
    guard !files.isEmpty else { return }
    shared += files
    channel.invokeMethod("shared", arguments: nil)
  }

  func entered(_ sender: NSDraggingInfo) -> NSDragOperation {
    guard accepts, !paths(sender).isEmpty else { return [] }
    channel.invokeMethod("entered", arguments: nil)
    return .copy
  }

  func updated(_ sender: NSDraggingInfo) -> NSDragOperation {
    accepts ? .copy : []
  }

  func exited() {
    channel.invokeMethod("exited", arguments: nil)
  }

  func dropped(_ sender: NSDraggingInfo) -> Bool {
    let files = paths(sender)
    guard accepts, !files.isEmpty else {
      exited()
      return false
    }
    channel.invokeMethod("dropped", arguments: files)
    return true
  }
}
