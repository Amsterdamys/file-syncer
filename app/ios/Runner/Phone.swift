import Flutter
import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// What the app needs from iOS, over the channel `screensync/phone`:
///
/// - `model`: "iPad" or "iPhone", for the app's words.
/// - `deviceName`: the system's name for the device (since iOS 16 that is
///   "iPad" or "iPhone" for every app without Apple's special leave).
/// - `pickFiles` with `from` "photos" or "files": the system's picker for
///   the photo library or for the Files app. Answers with `paths`, the
///   copies in `Caches/picked` in the order they were picked, and
///   `failed`, how many picked items iOS could not hand over (a photo
///   that is only in iCloud, with no internet). Before photos are copied
///   out of the library it calls `preparing` back, so that the app can
///   say so.
/// - `pickFolder`: the Files app's picker for one folder. iOS lets the
///   app read a picked folder only while it holds the folder's
///   security-scoped access, so the folder is copied at once, with all
///   that lies in it, into `Caches/picked`. Answers with `path`, the
///   copy (absent when nothing was picked), and `failed`, how many of
///   its files could not be copied (kept in iCloud and not on the
///   device, or no room); with any failed there is no `path`. Calls
///   `preparing` back before it copies.
/// - `cancelPick`: stops that copying; the pick is answered with nothing.
/// - `hold` with `on`: asks iOS for the short while it gives an app that
///   left the screen with work under way, or gives it back.
/// - `openFolder` with `path`: the Files app, at that folder of the app.
/// - `openAddress` with `address`: a web page, in the device's browser.
///   Answers whether it opened.
/// - `shareText` with `text`: the system's sheet of apps to give it to.
final class Phone: NSObject {
  private let channel: FlutterMethodChannel

  /// The answer the pick under way is owed; one picker at a time.
  private var pending: FlutterResult?

  /// Whether a picker has said what was picked and the answer is being
  /// made: from then on a picker that goes away means nothing.
  private var answering = false

  /// Counts the picks, so that what an earlier one still has to say is
  /// not taken for the one under way.
  private var pickNumber = 0

  /// The photos being copied out of the library right now, and the way
  /// to stop them.
  private var copying: Copying?

  private var background: UIBackgroundTaskIdentifier = .invalid

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "screensync/phone", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any]
    switch call.method {
    case "model":
      result(UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone")
    case "deviceName":
      result(UIDevice.current.name)
    case "pickFiles":
      pick(from: arguments?["from"] as? String, result)
    case "pickFolder":
      pickFolder(result)
    case "cancelPick":
      cancelPick()
      result(nil)
    case "hold":
      hold(arguments?["on"] as? Bool == true)
      result(nil)
    case "openFolder":
      openFolder(arguments?["path"] as? String, result)
    case "openAddress":
      openAddress(arguments?["address"] as? String, result)
    case "shareText":
      shareText(arguments?["text"] as? String)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: Files to send

  private func pick(from: String?, _ result: @escaping FlutterResult) {
    guard pending == nil, let screen = topScreen() else {
      result(Phone.answer([], failed: 0))
      return
    }
    pickNumber += 1
    answering = false
    let picker: UIViewController
    pickingFolder = false
    if from == "photos" {
      // Without the library itself: the picker runs outside the app and
      // hands over only what was picked, so there is nothing to allow.
      var configuration = PHPickerConfiguration()
      configuration.selectionLimit = 0
      // As they are: a photo or film that is converted first takes long
      // and is no longer the original.
      configuration.preferredAssetRepresentationMode = .current
      let photos = PHPickerViewController(configuration: configuration)
      photos.delegate = self
      picker = photos
    } else {
      // Copies, so that the app can read them by a path for as long as
      // the send takes; on the device's own storage a copy costs nothing.
      // Files only (`.data`): a document that is really a folder (a
      // "package") could not be sent as one file.
      let documents = UIDocumentPickerViewController(
        forOpeningContentTypes: [.data], asCopy: true)
      documents.allowsMultipleSelection = true
      documents.delegate = self
      picker = documents
    }
    pending = result
    screen.present(picker, animated: true)
    // After `present`, which is what gives the picker its presentation
    // controller: a picker pulled down does not always tell its own
    // delegate.
    picker.presentationController?.delegate = self
  }

  /// Whether the picker that is up is the one for a folder.
  private var pickingFolder = false

  private func pickFolder(_ result: @escaping FlutterResult) {
    guard pending == nil, let screen = topScreen() else {
      result(["failed": 0])
      return
    }
    pickNumber += 1
    answering = false
    pickingFolder = true
    // The folder itself, not a copy: iOS copies no folders. It is read
    // where it lies, under the access iOS gives with it.
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
    picker.allowsMultipleSelection = false
    picker.delegate = self
    pending = result
    screen.present(picker, animated: true)
    picker.presentationController?.delegate = self
  }

  /// Copies the picked folder, with all that lies in it, to where picked
  /// files go, and answers the pick with the copy.
  private func copyFolder(_ url: URL) {
    channel.invokeMethod("preparing", arguments: nil)
    let copying = Copying()
    self.copying = copying
    DispatchQueue.global(qos: .userInitiated).async {
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      var copy: URL?
      var failed = 0
      var coordinationError: NSError?
      NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) {
        readable in
        guard let place = Phone.place(0) else {
          failed = 1
          return
        }
        let top = place.appendingPathComponent(Phone.safeName(readable.lastPathComponent),
                                               isDirectory: true)
        // Known from the start, so that a stop removes what was copied.
        guard copying.keep(top, at: 0) else {
          try? FileManager.default.removeItem(at: place)
          return
        }
        failed = Phone.copyTree(from: readable, to: top, copying)
        copy = top
      }
      if coordinationError != nil { failed = max(failed, 1) }
      DispatchQueue.main.async {
        // After a stop this answers nothing: the pick was answered then.
        guard self.copying === copying else { return }
        if failed > 0 || copy == nil {
          copying.stop()
          self.answer(["failed": max(failed, 1)])
        } else {
          self.answer(["path": copy!.path, "failed": 0])
        }
      }
    }
  }

  /// Copies the files under [from] into [to], which it makes, folder by
  /// folder; says how many could not be copied. What is hidden is left
  /// out, as no device saves it; links too. A file that iOS keeps in
  /// iCloud and not on the device (it stands there as a hidden
  /// `.name.icloud`) counts as not copied. Stops when [copying] is
  /// stopped.
  private static func copyTree(from: URL, to: URL, _ copying: Copying) -> Int {
    let files = FileManager.default
    do {
      try files.createDirectory(at: to, withIntermediateDirectories: true)
    } catch {
      return 1
    }
    let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
    guard let entries = try? files.contentsOfDirectory(
      at: from, includingPropertiesForKeys: keys, options: [])
    else { return 1 }
    var failed = 0
    for entry in entries {
      if copying.isStopped { return failed }
      let name = entry.lastPathComponent
      if name.hasPrefix(".") {
        if name.hasSuffix(".icloud") { failed += 1 }
        continue
      }
      let values = try? entry.resourceValues(forKeys: Set(keys))
      if values?.isSymbolicLink == true { continue }
      let target = to.appendingPathComponent(name)
      if values?.isDirectory == true {
        failed += copyTree(from: entry, to: target, copying)
      } else if values?.isRegularFile == true {
        do {
          try files.copyItem(at: entry, to: target)
        } catch {
          failed += 1
        }
      }
    }
    return failed
  }

  /// What a pick is answered with.
  private static func answer(_ paths: [String], failed: Int) -> [String: Any] {
    ["paths": paths, "failed": failed]
  }

  /// Answers the pick under way, once.
  private func finish(_ paths: [String], failed: Int = 0) {
    answer(Phone.answer(paths, failed: failed))
  }

  /// The same, with any answer.
  private func answer(_ answer: [String: Any]) {
    DispatchQueue.main.async {
      guard let result = self.pending else { return }
      self.pending = nil
      self.answering = false
      self.pickingFolder = false
      self.copying = nil
      result(answer)
    }
  }

  /// The user gave up waiting for the copies: the loads are stopped, what
  /// was copied so far is removed, and the pick is answered with nothing.
  private func cancelPick() {
    guard let copying = copying else { return }
    copying.stop()
    finish([])
  }

  /// The view controller on top of the app's window, to present on.
  private func topScreen() -> UIViewController? {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
    var top = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController
    while let above = top?.presentedViewController {
      top = above
    }
    return top
  }

  /// A new folder for one picked file. Each has its own, so that two files
  /// of the same name keep their names. `Caches/picked` is what the app
  /// empties when it starts.
  private static func place(_ index: Int) -> URL? {
    guard
      let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    else { return nil }
    let folder =
      caches
      .appendingPathComponent("picked", isDirectory: true)
      .appendingPathComponent("\(UInt64(Date().timeIntervalSince1970 * 1000))-\(index)", isDirectory: true)
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      return folder
    } catch {
      return nil
    }
  }

  /// A name a file can be sent under: no slash, never empty.
  private static func safeName(_ name: String) -> String {
    let cleaned = name.replacingOccurrences(of: "/", with: "_")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return cleaned.isEmpty ? "file" : cleaned
  }

  // MARK: The short while after leaving the screen

  private func hold(_ on: Bool) {
    if on {
      guard background == .invalid else { return }
      background = UIApplication.shared.beginBackgroundTask(withName: "transfer") { [weak self] in
        // iOS is about to stop the app: give the time back, as it asks.
        self?.hold(false)
      }
    } else if background != .invalid {
      UIApplication.shared.endBackgroundTask(background)
      background = .invalid
    }
  }

  // MARK: A text for another app

  private func shareText(_ text: String?) {
    guard let text = text, let screen = topScreen() else { return }
    let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
    // An iPad shows the sheet as a bubble, which has to come from
    // somewhere: the middle of the screen, with no arrow.
    if let bubble = sheet.popoverPresentationController {
      bubble.sourceView = screen.view
      bubble.sourceRect = CGRect(
        x: screen.view.bounds.midX, y: screen.view.bounds.midY, width: 0, height: 0)
      bubble.permittedArrowDirections = []
    }
    screen.present(sheet, animated: true)
  }

  // MARK: The folder

  private func openFolder(_ path: String?, _ result: @escaping FlutterResult) {
    // The Files app's own address for a folder it can show.
    guard let path = path,
      let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
      let url = URL(string: "shareddocuments://\(encoded)")
    else {
      result(nil)
      return
    }
    UIApplication.shared.open(url, options: [:]) { _ in result(nil) }
  }

  /// Opens the web page at `address` in Safari, or in the browser the
  /// person chose. Only `https` and `http` are taken. Answers whether it
  /// opened.
  private func openAddress(_ address: String?, _ result: @escaping FlutterResult) {
    guard let address = address,
      let url = URL(string: address),
      url.scheme == "https" || url.scheme == "http"
    else {
      result(false)
      return
    }
    UIApplication.shared.open(url, options: [:]) { opened in result(opened) }
  }
}

/// Photos on their way out of the library: what was copied so far, and
/// whether the user gave up. Used from several threads at once.
final class Copying {
  private let lock = NSLock()
  private var stopped = false
  private var loads: [Progress] = []
  private var copies: [Int: URL] = [:]

  /// Remembers a load, to stop it with the others; one that begins after
  /// the stop is stopped at once.
  func add(_ load: Progress) {
    lock.lock()
    let late = stopped
    if !late { loads.append(load) }
    lock.unlock()
    if late { load.cancel() }
  }

  /// Keeps the copy of the item picked as number [index]; `false` when
  /// the user has given up, and the copy is not wanted.
  func keep(_ copy: URL, at index: Int) -> Bool {
    lock.lock()
    defer { lock.unlock() }
    if stopped { return false }
    copies[index] = copy
    return true
  }

  /// Whether the user has given up.
  var isStopped: Bool {
    lock.lock()
    defer { lock.unlock() }
    return stopped
  }

  /// The copies, in the order their items were picked.
  var paths: [String] {
    lock.lock()
    defer { lock.unlock() }
    return copies.keys.sorted().compactMap { copies[$0]?.path }
  }

  /// Stops every load and removes what was copied.
  func stop() {
    lock.lock()
    stopped = true
    let running = loads
    let made = Array(copies.values)
    loads = []
    copies = [:]
    lock.unlock()
    running.forEach { $0.cancel() }
    made.forEach { try? FileManager.default.removeItem(at: $0.deletingLastPathComponent()) }
  }
}

extension Phone: PHPickerViewControllerDelegate {
  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    answering = true
    picker.dismiss(animated: true)
    guard !results.isEmpty else {
      finish([])
      return
    }
    channel.invokeMethod("preparing", arguments: nil)
    let copying = Copying()
    self.copying = copying
    let all = DispatchGroup()
    for (index, picked) in results.enumerated() {
      let provider = picked.itemProvider
      // A film is asked for as a film: a Live Photo is a picture and a
      // film at once, and the picture is what was picked.
      let kind =
        [UTType.image, UTType.movie].first {
          provider.hasItemConformingToTypeIdentifier($0.identifier)
        }?.identifier ?? provider.registeredTypeIdentifiers.first
      guard let kind = kind else { continue }
      all.enter()
      let load = provider.loadFileRepresentation(forTypeIdentifier: kind) { url, _ in
        defer { all.leave() }
        // The file is gone when this returns: it is copied here and now.
        // Without one (the photo is only in iCloud and there is no
        // internet, or the device is full) the item counts as failed.
        guard let url = url, let folder = Phone.place(index) else { return }
        let ending = url.pathExtension
        var name = provider.suggestedName ?? url.deletingPathExtension().lastPathComponent
        if !ending.isEmpty { name += ".\(ending)" }
        let copy = folder.appendingPathComponent(Phone.safeName(name))
        do {
          try FileManager.default.copyItem(at: url, to: copy)
        } catch {
          try? FileManager.default.removeItem(at: folder)
          return
        }
        if !copying.keep(copy, at: index) {
          try? FileManager.default.removeItem(at: folder)
        }
      }
      copying.add(load)
    }
    all.notify(queue: .main) {
      // After a stop this answers nothing: the pick was answered then.
      guard self.copying === copying else { return }
      let paths = copying.paths
      self.finish(paths, failed: results.count - paths.count)
    }
  }
}

extension Phone: UIDocumentPickerDelegate {
  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    answering = true
    if pickingFolder {
      guard let folder = urls.first else {
        finish([])
        return
      }
      copyFolder(folder)
      return
    }
    var paths: [String] = []
    for (index, url) in urls.enumerated() {
      // iOS put a copy into its inbox, where nothing clears it away: it is
      // moved to where the app does.
      guard let folder = Phone.place(index) else {
        paths.append(url.path)
        continue
      }
      let moved = folder.appendingPathComponent(Phone.safeName(url.lastPathComponent))
      do {
        try FileManager.default.moveItem(at: url, to: moved)
        paths.append(moved.path)
      } catch {
        paths.append(url.path)
      }
    }
    finish(paths)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finish([])
  }
}

extension Phone: UIAdaptivePresentationControllerDelegate {
  /// The picker was pulled down. Its own delegate may still say what was
  /// picked: it gets a moment, and only then does this count as nothing.
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    let number = pickNumber
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
      // Only for the pick whose picker it was: another may have begun.
      if self.pickNumber == number && !self.answering { self.finish([]) }
    }
  }
}
