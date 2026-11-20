import 'dart:io';

/// The Mac address the last successful upload went to (`last_mac.txt`),
/// tried when Bonjour finds nothing.
class LastAddress {
  LastAddress(this.file);

  final File file;

  /// The stored `http://host:port`, or `null` when missing or unusable.
  Future<Uri?> read() async {
    if (!await file.exists()) return null;
    final uri = Uri.tryParse((await file.readAsString()).trim());
    if (uri == null ||
        uri.scheme != 'http' ||
        uri.host.isEmpty ||
        !uri.hasPort) {
      return null;
    }
    return uri;
  }

  Future<void> write(Uri base) => file.writeAsString('$base\n', flush: true);
}
