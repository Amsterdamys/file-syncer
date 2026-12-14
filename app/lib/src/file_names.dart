// What is said about a file's or a folder's name, with no part of the app
// behind it, so that any screen or the shell may use it.

/// What kind of file a name says it is.
enum FileKind { image, video, other }

const _images = {
  'jpg',
  'jpeg',
  'png',
  'heic',
  'heif',
  'gif',
  'webp',
  'bmp',
  'tif',
  'tiff',
};
const _videos = {'mp4', 'mov', 'm4v', 'avi', 'mkv', 'webm', '3gp'};

/// The endings of the names of pictures and videos, in small letters and
/// without the dot: what a computer's dialog for **Media** is limited to
/// where the system knows files by their endings (Windows).
List<String> get mediaEndings => [..._images, ..._videos];

/// The kind of the file named [name], by its ending, whatever its case.
FileKind fileKind(String name) {
  final dot = name.lastIndexOf('.');
  if (dot < 0) return FileKind.other;
  final ending = name.substring(dot + 1).toLowerCase();
  if (_images.contains(ending)) return FileKind.image;
  if (_videos.contains(ending)) return FileKind.video;
  return FileKind.other;
}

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

/// A folder as the settings show it, from how it is written short
/// ([shortFolder], or a phone's own): its parts set apart, without the
/// sign of the home folder before them: "Documents / File Syncer".
String folderWords(String shown) {
  final parts = shown
      .split(RegExp(r'[/\\]'))
      .where((part) => part.isNotEmpty && part != '~')
      .toList();
  return parts.isEmpty ? shown : parts.join(' / ');
}
