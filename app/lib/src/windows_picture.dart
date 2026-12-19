/// The small picture of a file that Windows makes, as Explorer shows it:
/// of a film one of its frames, of a document its first page where the
/// program for it says how. Asked by Dart directly (`dart:ffi`), so there
/// is no native part to build.
library;

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'recent_system.dart' show guidBytes;

/// `SIZE`, handed over by value.
final class _Size extends Struct {
  @Int32()
  external int width;
  @Int32()
  external int height;
}

/// `BITMAP` of `wingdi.h`.
final class _Bitmap extends Struct {
  @Int32()
  external int type;
  @Int32()
  external int width;
  @Int32()
  external int height;
  @Int32()
  external int widthBytes;
  @Uint16()
  external int planes;
  @Uint16()
  external int bitsPixel;
  external Pointer<Void> bits;
}

/// `IShellItemImageFactory`: its table of functions is the first thing in
/// it.
const _factory = 'BCC18B79-BA16-442F-80C4-8A59C30C463B';
const _release = 2;
const _getImage = 3;

typedef _ReleaseC = Uint32 Function(Pointer<Void>);
typedef _ReleaseD = int Function(Pointer<Void>);
typedef _GetImageC = Int32 Function(
  Pointer<Void>,
  _Size,
  Int32,
  Pointer<Pointer<Void>>,
);
typedef _GetImageD = int Function(
  Pointer<Void>,
  _Size,
  int,
  Pointer<Pointer<Void>>,
);

const _apartment = 2 | 4; // COINIT_APARTMENTTHREADED, _DISABLE_OLE1DDE
const _pictureOnly = 8; // SIIGBF_THUMBNAILONLY: never the kind's icon

/// The two headers of a picture file (`BMP`) of 32 bits a dot.
const _fileHeader = 14;
const _infoHeader = 40;

/// A picture of the file at [path], at most [side] wide and high, as the
/// bytes of a BMP file; `null` where Windows makes none, and on another
/// system. It takes as long as it takes: call it in an isolate of its own.
Uint8List? windowsPicture(String path, int side) {
  if (!Platform.isWindows || side <= 0) return null;
  try {
    final ole = DynamicLibrary.open('ole32.dll');
    final begun = ole
        .lookupFunction<
          Int32 Function(Pointer<Void>, Uint32),
          int Function(Pointer<Void>, int)
        >('CoInitializeEx')(nullptr, _apartment);
    try {
      return _picture(path, side);
    } finally {
      if (begun >= 0) {
        ole.lookupFunction<Void Function(), void Function()>(
          'CoUninitialize',
        )();
      }
    }
  } on ArgumentError {
    // Not to be found in this Windows.
    return null;
  }
}

Uint8List? _picture(String path, int side) => using((arena) {
  final itemOf = DynamicLibrary.open('shell32.dll')
      .lookupFunction<
        Int32 Function(
          Pointer<Utf16>,
          Pointer<Void>,
          Pointer<Uint8>,
          Pointer<Pointer<Void>>,
        ),
        int Function(
          Pointer<Utf16>,
          Pointer<Void>,
          Pointer<Uint8>,
          Pointer<Pointer<Void>>,
        )
      >('SHCreateItemFromParsingName');
  final id = arena<Uint8>(16);
  id.asTypedList(16).setAll(0, guidBytes(_factory));
  final item = arena<Pointer<Void>>()..value = nullptr;
  final name = path.replaceAll('/', r'\').toNativeUtf16(allocator: arena);
  if (itemOf(name, nullptr, id, item) != 0) return null;
  final table = item.value.cast<Pointer<Pointer<NativeFunction>>>().value;
  try {
    final size = arena<_Size>();
    size.ref
      ..width = side
      ..height = side;
    final bitmap = arena<Pointer<Void>>()..value = nullptr;
    final getImage = (table + _getImage).value
        .cast<NativeFunction<_GetImageC>>()
        .asFunction<_GetImageD>();
    if (getImage(item.value, size.ref, _pictureOnly, bitmap) != 0) return null;
    return _fileOf(bitmap.value, arena);
  } finally {
    (table + _release).value
        .cast<NativeFunction<_ReleaseC>>()
        .asFunction<_ReleaseD>()(item.value);
  }
});

/// [bitmap] as a picture file; it is given back to Windows.
Uint8List? _fileOf(Pointer<Void> bitmap, Arena arena) {
  final gdi = DynamicLibrary.open('gdi32.dll');
  final user = DynamicLibrary.open('user32.dll');
  final screen = user
      .lookupFunction<
        Pointer<Void> Function(Pointer<Void>),
        Pointer<Void> Function(Pointer<Void>)
      >('GetDC')(nullptr);
  try {
    final said = arena<_Bitmap>();
    final known = gdi
        .lookupFunction<
          Int32 Function(Pointer<Void>, Int32, Pointer<_Bitmap>),
          int Function(Pointer<Void>, int, Pointer<_Bitmap>)
        >('GetObjectW')(bitmap, sizeOf<_Bitmap>(), said);
    final width = said.ref.width;
    final height = said.ref.height.abs();
    if (known == 0 || width <= 0 || height <= 0) return null;
    final dots = arena<Uint8>(width * height * 4);
    final info = arena<Uint8>(_infoHeader + 16);
    info.asTypedList(_infoHeader).setAll(0, _infoOf(width, height));
    final lines = gdi
        .lookupFunction<
          Int32 Function(
            Pointer<Void>,
            Pointer<Void>,
            Uint32,
            Uint32,
            Pointer<Uint8>,
            Pointer<Uint8>,
            Uint32,
          ),
          int Function(
            Pointer<Void>,
            Pointer<Void>,
            int,
            int,
            Pointer<Uint8>,
            Pointer<Uint8>,
            int,
          )
        >('GetDIBits')(screen, bitmap, 0, height, dots, info, 0);
    if (lines != height) return null;
    return bmpOf(width, height, dots.asTypedList(width * height * 4));
  } finally {
    user.lookupFunction<
      Int32 Function(Pointer<Void>, Pointer<Void>),
      int Function(Pointer<Void>, Pointer<Void>)
    >('ReleaseDC')(nullptr, screen);
    gdi.lookupFunction<
      Int32 Function(Pointer<Void>),
      int Function(Pointer<Void>)
    >('DeleteObject')(bitmap);
  }
}

/// `BITMAPINFOHEADER`: the lowest line first, four bytes a dot.
Uint8List _infoOf(int width, int height) {
  final head = ByteData(_infoHeader)
    ..setUint32(0, _infoHeader, Endian.little)
    ..setInt32(4, width, Endian.little)
    ..setInt32(8, height, Endian.little)
    ..setUint16(12, 1, Endian.little)
    ..setUint16(14, 32, Endian.little)
    ..setUint32(20, width * height * 4, Endian.little);
  return head.buffer.asUint8List();
}

/// The bytes of a BMP file of a picture [width] by [height], whose [dots]
/// are four bytes each (blue, green, red, nothing), the lowest line first.
Uint8List bmpOf(int width, int height, Uint8List dots) {
  const start = _fileHeader + _infoHeader;
  final file = Uint8List(start + dots.length);
  ByteData.sublistView(file)
    ..setUint8(0, 0x42)
    ..setUint8(1, 0x4D)
    ..setUint32(2, file.length, Endian.little)
    ..setUint32(10, start, Endian.little);
  return file
    ..setAll(_fileHeader, _infoOf(width, height))
    ..setAll(start, dots);
}
