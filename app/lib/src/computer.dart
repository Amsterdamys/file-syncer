/// What differs between the computers the app runs on: a Mac and a Windows
/// PC.
library;

/// [folder] as the window shows it. Inside the user's own folder [home] it
/// is shortened: on a Mac to `~/…`, on Windows to what follows the home
/// folder, as Explorer's own words for it go ("Downloads").
String shortFolder(String folder, String home, {required bool windows}) {
  if (!windows) {
    return folder == home || folder.startsWith('$home/')
        ? '~${folder.substring(home.length)}'
        : folder;
  }
  // Windows does not tell capitals from small letters in a path.
  final start = '$home\\'.toLowerCase();
  return folder.toLowerCase().startsWith(start)
      ? folder.substring(start.length)
      : folder;
}
