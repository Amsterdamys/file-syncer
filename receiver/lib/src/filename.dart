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
