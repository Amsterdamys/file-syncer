import Cocoa
import FlutterMacOS
import UserNotifications

@main
class AppDelegate: FlutterAppDelegate, UNUserNotificationCenterDelegate {
  private var statusItem: NSStatusItem?
  private var openItem: NSMenuItem?
  private var showFolderItem: NSMenuItem?
  private var quitItem: NSMenuItem?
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
    item.button?.toolTip = "File Syncer"
    let menu = NSMenu()
    let open = menu.addItem(withTitle: "Open File Syncer", action: #selector(openFromMenu), keyEquivalent: "")
    open.target = self
    let showFolder = menu.addItem(withTitle: "Show folder", action: #selector(showFolderFromMenu), keyEquivalent: "")
    showFolder.target = self
    menu.addItem(.separator())
    let quit = menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    item.menu = menu
    statusItem = item
    openItem = open
    showFolderItem = showFolder
    quitItem = quit
  }

  /// Puts the menu bar menu, the app menu's Settings… and the rest of the
  /// Mac's own menus into the app's language. `titles` has the words of
  /// those menus, each item by the name of what it does (`hide:`), each
  /// menu as `menu:` and the English title it was made with.
  ///
  /// Left to macOS, which names them itself: the app's own menu (the
  /// app's name), what it puts into Services, Window and Help, and
  /// Enter Full Screen, which it turns into Exit Full Screen.
  func setMenu(open: String, showFolder: String, settings: String, quit: String,
               titles: [String: String]) {
    openItem?.title = open
    showFolderItem?.title = showFolder
    quitItem?.title = quit
    for item in NSApp.mainMenu?.items.compactMap(\.submenu).flatMap(\.items) ?? []
    where item.action == #selector(openSettings(_:)) {
      item.title = settings
    }
    name(NSApp.mainMenu, titles)
  }

  private func name(_ menu: NSMenu?, _ titles: [String: String]) {
    for item in menu?.items ?? [] {
      if let submenu = item.submenu {
        // The English title is kept on the item: it is what the menu is
        // known by after its title has changed.
        let made = item.representedObject as? String ?? item.title
        if item.representedObject == nil { item.representedObject = made }
        if let title = titles["menu:\(made)"] {
          item.title = title
          submenu.title = title
        }
        name(submenu, titles)
      } else if let action = item.action,
                let title = titles[NSStringFromSelector(action)] {
        item.title = title
      }
    }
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

  /// Files shared from Finder's Share menu, or dropped on the app's icon:
  /// the window opens and lists them for sending.
  override func application(_ application: NSApplication, open urls: [URL]) {
    pendingShow?.cancel()
    (mainFlutterWindow as? MainFlutterWindow)?.drops?.share(urls)
    showMainWindow()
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

  /// The app menu's Settings… (⌘,): the window, with its Settings page.
  @IBAction func openSettings(_ sender: Any?) {
    showMainWindow()
    (mainFlutterWindow as? MainFlutterWindow)?.shell?.openSettings()
  }

  /// The Help menu's own item (⌘?): the window, with the app's guide.
  @IBAction func openHelp(_ sender: Any?) {
    showMainWindow()
    (mainFlutterWindow as? MainFlutterWindow)?.shell?.openHelp()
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
