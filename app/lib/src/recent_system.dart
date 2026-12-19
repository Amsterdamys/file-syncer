/// What only the system knows about recent files: when a file came to a
/// Mac, and where a Windows PC keeps the user's folders. Both are asked by
/// Dart directly (`dart:ffi`), so there is no native part to build.
library;

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// When the file at [path] came to the folder it lies in, or `null` where
/// the system does not say. A file that is copied, moved, downloaded or
/// sent here often keeps the date it was made with; this is the other one.
///
/// Windows tells when the file was made on this computer, in [stat]
/// itself; a Mac is asked for "date added".
DateTime? cameHere(String path, FileStat stat) {
  if (stat.type == FileSystemEntityType.notFound) return null;
  if (Platform.isWindows) return stat.changed;
  if (Platform.isMacOS) return _dateAdded(path);
  return null;
}

/// `struct attrlist` of `sys/attr.h`.
final class _AttrList extends Struct {
  @Uint16()
  external int count;
  @Uint16()
  external int reserved;
  @Uint32()
  external int common;
  @Uint32()
  external int volume;
  @Uint32()
  external int directory;
  @Uint32()
  external int file;
  @Uint32()
  external int fork;
}

const _attrCount = 5; // ATTR_BIT_MAP_COUNT
const _addedTime = 0x10000000; // ATTR_CMN_ADDEDTIME
const _noFollow = 1; // FSOPT_NOFOLLOW

/// The length of the answer and a `timespec`: 4 and 16 bytes.
const _answer = 20;

final _getattrlist = DynamicLibrary.process()
    .lookupFunction<
      Int32 Function(
        Pointer<Utf8>,
        Pointer<_AttrList>,
        Pointer<Uint8>,
        Size,
        Uint32,
      ),
      int Function(Pointer<Utf8>, Pointer<_AttrList>, Pointer<Uint8>, int, int)
    >('getattrlist');

DateTime? _dateAdded(String path) => using((arena) {
  final asked = arena<_AttrList>();
  asked.ref
    ..count = _attrCount
    ..common = _addedTime;
  final answer = arena<Uint8>(_answer);
  final failed = _getattrlist(
    path.toNativeUtf8(allocator: arena),
    asked,
    answer,
    _answer,
    _noFollow,
  );
  if (failed != 0) return null;
  // Right after the length, not on a boundary of eight.
  final said = ByteData.sublistView(answer.asTypedList(_answer));
  final seconds = said.getInt64(4, Endian.host);
  // A disk that does not know (one of a camera) says nothing; and no
  // calendar has more than so many.
  if (seconds <= 0 || seconds >= 8640000000000) return null;
  return DateTime.fromMillisecondsSinceEpoch(
    seconds * 1000 + said.getInt64(12, Endian.host) ~/ 1000000,
  );
});

/// Where a Mac's user keeps files, in the order they are looked into;
/// [received] is the folder for what arrives.
List<String> macRecentFolders(String home, {required String received}) => [
  '$home/Downloads',
  '$home/Desktop',
  '$home/Documents',
  received,
  '$home/Pictures',
  '$home/Movies',
  '$home/Music',
];

/// The user's folders on a Windows PC, each with the number Windows knows
/// it by and the name it has when nobody moved it.
enum WindowsFolder {
  downloads('374DE290-123F-4565-9164-39C4925E467B', 'Downloads'),
  desktop('B4BFCC3A-DB2C-424C-B029-7FE99A87C641', 'Desktop'),
  documents('FDD39AD0-238F-46AF-ADB4-6C85480369C7', 'Documents'),
  pictures('33E28130-4E1E-4676-835A-98395C3BC3BB', 'Pictures'),
  videos('18989B1D-99B5-455B-841C-AB7C74E4DDFC', 'Videos'),
  music('4BD8D571-6D19-48D3-BE97-422220080E43', 'Music');

  const WindowsFolder(this.id, this.usual);

  final String id;
  final String usual;
}

/// Where a Windows PC's user keeps files: the folders are often moved, to
/// another disk or into OneDrive (with names in the user's language).
/// [known] asks Windows; without an answer it is the usual place in [home].
List<String> windowsRecentFolders(
  String home, {
  required String received,
  String? Function(WindowsFolder folder) known = knownWindowsFolder,
}) {
  String at(WindowsFolder folder) => known(folder) ?? '$home\\${folder.usual}';
  return [
    at(WindowsFolder.downloads),
    at(WindowsFolder.desktop),
    at(WindowsFolder.documents),
    received,
    at(WindowsFolder.pictures),
    at(WindowsFolder.videos),
    at(WindowsFolder.music),
  ];
}

/// Where Windows says [folder] is (`SHGetKnownFolderPath`); `null` when it
/// does not say, or on another system.
String? knownWindowsFolder(WindowsFolder folder) {
  if (!Platform.isWindows) return null;
  try {
    final ask = DynamicLibrary.open('shell32.dll')
        .lookupFunction<
          Int32 Function(
            Pointer<Uint8>,
            Uint32,
            IntPtr,
            Pointer<Pointer<Utf16>>,
          ),
          int Function(Pointer<Uint8>, int, int, Pointer<Pointer<Utf16>>)
        >('SHGetKnownFolderPath');
    final free = DynamicLibrary.open('ole32.dll')
        .lookupFunction<Void Function(Pointer), void Function(Pointer)>(
          'CoTaskMemFree',
        );
    return using((arena) {
      final id = arena<Uint8>(16);
      id.asTypedList(16).setAll(0, guidBytes(folder.id));
      final answer = arena<Pointer<Utf16>>();
      final result = ask(id, 0, 0, answer);
      try {
        return result == 0 ? answer.value.toDartString() : null;
      } finally {
        if (answer.value != nullptr) free(answer.value);
      }
    });
  } on ArgumentError {
    // Not to be found in this Windows.
    return null;
  }
}

/// A GUID as Windows keeps it in memory: its first three parts with the
/// last byte first, the rest as it is written.
List<int> guidBytes(String id) {
  final parts = id.split('-');
  List<int> bytes(String hex) => [
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ];
  return [
    for (final part in parts.take(3)) ...bytes(part).reversed,
    for (final part in parts.skip(3)) ...bytes(part),
  ];
}
