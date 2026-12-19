import Cocoa
import FlutterMacOS

/// Files dragged onto the window from Finder or another app: the macOS
/// side of the `screensync/drops` channel. The window itself is the
/// place to drop on (`MainFlutterWindow` registers for files and hands
/// what the system tells it to this), so nothing lies over Flutter's
/// view. The Dart side says when drops are taken (`accept`); only then
/// does the pointer show that one is possible. It is told when files
/// come over the window (`entered`), leave it (`exited`) and are let go
/// there (`dropped`, with their paths).
final class Drops {
  private let channel: FlutterMethodChannel
  private var accepts = false

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "screensync/drops", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      if call.method == "accept" {
        let args = call.arguments as? [String: Any] ?? [:]
        self?.accepts = args["on"] as? Bool ?? false
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func paths(_ sender: NSDraggingInfo) -> [String] {
    let urls = sender.draggingPasteboard.readObjects(
      forClasses: [NSURL.self],
      options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    return urls.map { $0.path }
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
