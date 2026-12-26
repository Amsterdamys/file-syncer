import Cocoa
import UniformTypeIdentifiers

/// File Syncer in the Share menu of Finder and of other apps: hands the
/// files and folders to the app, which lists them for sending. It shows
/// nothing of its own and sends nothing.
///
/// An extension has to live in a sandbox. It opens the app with the files,
/// as Finder opens a document; macOS lets a sandboxed program do so only
/// with an app that claims such files (`CFBundleDocumentTypes` in the
/// app's Info.plist, with the rank "None": the app is not offered under
/// Open With).
@objc(ShareViewController)
final class ShareViewController: NSViewController {
  override func loadView() {
    view = NSView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
    let providers = items.flatMap { $0.attachments ?? [] }
    // In the order they were chosen, whichever is read first.
    var found = [URL?](repeating: nil, count: providers.count)
    let reading = DispatchGroup()
    for (index, provider) in providers.enumerated()
    where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
      reading.enter()
      _ = provider.loadObject(ofClass: URL.self) { url, _ in
        DispatchQueue.main.async {
          if let url = url, url.isFileURL { found[index] = url }
          reading.leave()
        }
      }
    }
    reading.notify(queue: .main) { [weak self] in
      self?.hand(over: found.compactMap { $0 })
    }
  }

  private func hand(over files: [URL]) {
    guard !files.isEmpty else { return finish(CocoaError(.fileReadUnknown)) }
    // File Syncer.app/Contents/PlugIns/Share.appex
    let app = Bundle.main.bundleURL
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let how = NSWorkspace.OpenConfiguration()
    how.activates = true
    NSWorkspace.shared.open(files, withApplicationAt: app, configuration: how) { _, error in
      DispatchQueue.main.async { self.finish(error) }
    }
  }

  private func finish(_ error: Error?) {
    if let error = error {
      extensionContext?.cancelRequest(withError: error)
    } else {
      extensionContext?.completeRequest(returningItems: nil)
    }
  }
}
