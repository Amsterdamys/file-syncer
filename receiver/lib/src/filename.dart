/// Returns [raw] when it can be used as a file name inside the destination
/// folder, otherwise `null`.
///
/// Rejected: empty names, names starting with a dot (hidden files, `.`, `..`,
/// Android's `.pending-…` and `.trashed-…`), and anything with a path
/// separator or NUL.
String? safeFileName(String raw) {
  if (raw.isEmpty || raw.startsWith('.')) return null;
  if (raw.contains('/') || raw.contains(r'\') || raw.contains('\u0000')) {
    return null;
  }
  return raw;
}

/// The parts of the folder an upload names ([raw]: parts joined with `/`),
/// when each can be a folder inside the destination folder; otherwise
/// `null`, and the file is then saved beside the others.
///
/// Each part must pass [safeFileName], so no part is hidden, `.` or `..`,
/// and none holds a separator of its own; at most [deepest] parts.
List<String>? safeFolderPath(String raw, {int deepest = 24}) {
  if (raw.isEmpty) return null;
  final parts = raw.split('/');
  if (parts.length > deepest) return null;
  for (final part in parts) {
    if (safeFileName(part) == null) return null;
  }
  return parts;
}

/// The names Windows keeps for its devices, whatever follows the first dot.
final RegExp _reserved = RegExp(
  r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])$',
  caseSensitive: false,
);

/// [name] as Windows can store it. A name from a Mac or a phone may hold
/// signs Windows refuses, end in a dot or a space, which Windows drops
/// without a word, or be one of the names it keeps for its devices; with
/// `:` in it, Windows would even write into a hidden part of another file.
///
/// Each of `< > : " | ? *` and every control character becomes `_`; dots
/// and spaces at the end are dropped; a reserved name gets `_` in front.
/// What [safeFileName] refuses is not this function's business.
String windowsFileName(String name) {
  var fixed = name
      .replaceAll(RegExp(r'[<>:"|?*\x00-\x1f]'), '_')
      .replaceFirst(RegExp(r'[. ]+$'), '');
  if (fixed.isEmpty) return '_';
  final dot = fixed.indexOf('.');
  final first = (dot < 0 ? fixed : fixed.substring(0, dot)).trimRight();
  if (_reserved.hasMatch(first)) fixed = '_$fixed';
  return fixed;
}
