import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// What answers the app's own channel, for as long as the app runs.
  private var phone: Phone?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    keepSettingsOutOfBackups()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    phone = Phone(messenger: engineBridge.applicationRegistrar.messenger())
  }

  /// The folder with settings.json holds the circle's key: it must not go
  /// to iCloud or to a backup on a computer. Received files are in
  /// Documents, which stays in backups.
  private func keepSettingsOutOfBackups() {
    let fm = FileManager.default
    guard var folder = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
    else { return }
    try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? folder.setResourceValues(values)
  }
}
