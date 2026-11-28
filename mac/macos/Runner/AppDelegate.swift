import Cocoa
import FlutterMacOS
import UserNotifications

@main
class AppDelegate: FlutterAppDelegate, UNUserNotificationCenterDelegate {
  private var statusItem: NSStatusItem?
  private var pendingShow: DispatchWorkItem?
  private var noWindowUntil = Date.distantPast

  /// The app keeps receiving with its window closed.
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func applicationWillFinishLaunching(_ notification: Notification) {
    super.applicationWillFinishLaunching(notification)
    UNUserNotificationCenter.current().delegate = self

    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let image = NSImage(named: "MenuBarIcon")
    image?.isTemplate = true
    item.button?.image = image
    item.button?.toolTip = "Screenshot Sync"
    let menu = NSMenu()
    menu.addItem(withTitle: "Open Screenshot Sync", action: #selector(openFromMenu), keyEquivalent: "")
      .target = self
    menu.addItem(withTitle: "Show folder", action: #selector(showFolderFromMenu), keyEquivalent: "")
      .target = self
    menu.addItem(.separator())
    menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    item.menu = menu
    statusItem = item
  }

  /// Quitting must take the Bonjour announcement along: `dns-sd` is a child
  /// process and would otherwise keep announcing a Mac that no longer
  /// listens.
  override func applicationWillTerminate(_ notification: Notification) {
    let kill = Process()
    kill.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
    kill.arguments = ["-P", "\(ProcessInfo.processInfo.processIdentifier)", "dns-sd"]
    try? kill.run()
    kill.waitUntilExit()
  }

  /// Opening the app again (Dock, Finder, Spotlight) shows the window. A
  /// click on a notification arrives here too, and must not: it only
  /// selects files in Finder. So the window waits a moment for that click.
  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    pendingShow?.cancel()
    let show = DispatchWorkItem { [weak self] in
      guard let self = self, Date() >= self.noWindowUntil else { return }
      self.showMainWindow()
    }
    pendingShow = show
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: show)
    return false
  }

  func showMainWindow() {
    NSApp.setActivationPolicy(.regular)
    NSApp.unhide(nil)
    mainFlutterWindow?.makeKeyAndOrderFront(nil)
    mainFlutterWindow?.orderFrontRegardless()
    NSApp.activate(ignoringOtherApps: true)
  }

  @objc private func openFromMenu() {
    showMainWindow()
  }

  @objc private func showFolderFromMenu() {
    (mainFlutterWindow as? MainFlutterWindow)?.shell?.showFolderFromMenu()
  }

  // MARK: Notifications

  func userNotificationCenter(_ center: UNUserNotificationCenter,
                              willPresent notification: UNNotification,
                              withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    completionHandler([.banner, .sound])
  }

  func userNotificationCenter(_ center: UNUserNotificationCenter,
                              didReceive response: UNNotificationResponse,
                              withCompletionHandler completionHandler: @escaping () -> Void) {
    noWindowUntil = Date().addingTimeInterval(1)
    pendingShow?.cancel()
    let info = response.notification.request.content.userInfo
    if let folder = info["folder"] as? String {
      Shell.reveal(folder: folder, names: info["names"] as? [String] ?? [])
    }
    completionHandler()
  }
}
