import 'dart:io';

/// The phone's memory of which screenshots reached the Mac: `sent.txt`, one
/// file name per line. It alone decides what gets sent.
class SentList {
  SentList._(this._file, this._names);

  final File _file;
  final Set<String> _names;

  /// Reads [file]; a missing file means nothing was sent yet.
  static Future<SentList> load(File file) async {
    final names = <String>{};
    if (await file.exists()) {
      for (final line in await file.readAsLines()) {
        if (line.isNotEmpty) names.add(line);
      }
    }
    return SentList._(file, names);
  }

  bool contains(String name) => _names.contains(name);

  int get length => _names.length;

  /// Records [name] as sent, on disk before in memory.
  Future<void> add(String name) async {
    await _file.writeAsString('$name\n', mode: FileMode.append, flush: true);
    _names.add(name);
  }
}
