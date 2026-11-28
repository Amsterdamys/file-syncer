/// What the app needs from macOS itself.
abstract class MacShell {
  /// Shows the folder chooser, starting at [current]; `null` when cancelled.
  Future<String?> chooseFolder(String current);

  /// Opens [folder] in Finder with [names] selected; with no names, just
  /// opens the folder.
  Future<void> showInFinder(String folder, List<String> names);

  /// Shows the "your phone wants to send…" pop-up. `true` is Save; `false`
  /// is Decline, or the pop-up was closed with [closeAsk].
  Future<bool> ask(int count, int bytes);

  /// Closes the pop-up, if it is open.
  Future<void> closeAsk();

  /// Asks macOS for permission to show notifications if it hasn't been
  /// decided yet; `true` when they are allowed.
  Future<bool> allowNotifications();

  /// Shows a notification whose click selects [names] of [folder] in
  /// Finder; `false` when notifications are turned off for the app.
  Future<bool> notify({
    required String title,
    required String body,
    required String folder,
    required List<String> names,
  });

  /// Called when the menu bar's "Show folder" is chosen.
  set onShowFolder(void Function()? handler);
}
