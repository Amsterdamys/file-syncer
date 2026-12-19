import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/windows_picture.dart';

/// Only the file that is made of what Windows hands over can be tried
/// away from Windows; the asking itself is seen on a Windows PC.
void main() {
  testWidgets('what Windows hands over, dots with the lowest line first, '
      'becomes a file of a picture the app can draw', (tester) async {
    // Two wide and two high: red and green above, blue and white below.
    // Windows leaves the fourth byte of a film's dots empty.
    const red = [0, 0, 255, 0];
    const green = [0, 255, 0, 0];
    const blue = [255, 0, 0, 0];
    const white = [255, 255, 255, 0];
    final file = bmpOf(
      2,
      2,
      Uint8List.fromList([...blue, ...white, ...red, ...green]),
    );
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(file);
      final image = (await codec.getNextFrame()).image;
      expect((image.width, image.height), (2, 2));
      final dots = (await image.toByteData())!.buffer.asUint8List();
      expect(dots, [
        ...[255, 0, 0, 255], ...[0, 255, 0, 255], //
        ...[0, 0, 255, 255], ...[255, 255, 255, 255],
      ]);
    });
  });

  test('another system is not asked', () {
    if (Platform.isWindows) return;
    expect(windowsPicture('/x/a.mp4', 160), isNull);
  });
}
