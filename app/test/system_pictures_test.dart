import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity_store.dart';
import 'package:screensync/src/activity_parts.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/system_pictures.dart';
import 'package:screensync/src/tide_page.dart';

/// A red picture, four by four.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAQAAAAEAQMAAACTPww9AAAAIGNIUk0AAHomAACAhAAA+g'
  'AAAIDoAAB1MAAA6mAAADqYAAAXcJy6UTwAAAADUExURf8AABniCTcAAAAHdElNRQfqDBMR'
  'AjD1XBxdAAAAJXRFWHRkYXRlOmNyZWF0ZQAyMDI2LTEyLTE5VDE3OjAyOjQ4KzAwOjAwZk'
  '+z1gAAACV0RVh0ZGF0ZTptb2RpZnkAMjAyNi0xMi0xOVQxNzowMjo0OCswMDowMBcSC2oA'
  'AAAodEVYdGRhdGU6dGltZXN0YW1wADIwMjYtMTItMTlUMTc6MDI6NDgrMDA6MDBAByq1AA'
  'AAC0lEQVQI12NggAAAAAgAAS8g3TEAAAAASUVORK5CYII=',
);

/// The pictures that the system makes of files: a film's, a document's.
void main() {
  group('how they are asked for', () {
    test('three at a time, and then the one asked for last: it is what is on '
        'the screen now', () async {
      final asked = <String>[];
      final made = <String, Completer<Uint8List?>>{};
      final pictures = SystemPictures((path, side) {
        asked.add('$path $side');
        return (made[path] = Completer()).future;
      });
      final got = {
        for (final path in ['a', 'b', 'c', 'd', 'e', 'f'])
          path: pictures.make(path, 100),
      };
      await pumpEventQueue();
      expect(asked, ['a 100', 'b 100', 'c 100']);
      made['b']!.complete(_png);
      expect(await got['b'], _png);
      await pumpEventQueue();
      expect(asked.skip(3), ['f 100']);
      made['a']!.complete(_png);
      made['c']!.complete(_png);
      await pumpEventQueue();
      expect(asked.skip(4), ['e 100', 'd 100']);
      for (final path in ['d', 'e', 'f']) {
        made[path]!.complete(_png);
      }
      await Future.wait(got.values);
    });

    test('a file the system makes none of is not asked for again', () async {
      var asked = 0;
      final pictures = SystemPictures((path, side) async {
        asked++;
        return path == 'none' ? null : throw StateError('broken');
      });
      expect(await pictures.make('none', 100), isNull);
      expect(await pictures.make('none', 300), isNull);
      expect(asked, 1);
      // One that goes wrong is none either, and holds up nothing.
      for (var i = 0; i < 5; i++) {
        expect(await pictures.make('broken $i', 100), isNull);
      }
      expect(asked, 6);
    });
  });

  group('where a file is listed', () {
    late List<(String, int)> asked;

    // What one test read is not there for the next.
    setUp(() {
      imageCache
        ..clear()
        ..clearLiveImages();
    });

    Future<void> pump(
      WidgetTester tester,
      Widget child, {
      bool system = true,
      Uint8List? made,
      bool Function(String path)? only,
    }) async {
      asked = [];
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final page = Center(child: child);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light),
          home: Scaffold(
            body: !system
                ? page
                : SystemPicturesScope(
                    pictures: SystemPictures((path, side) async {
                      asked.add((path, side));
                      return made;
                    }, only: only),
                    child: page,
                  ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
    }

    /// The picture that is drawn, if one is.
    Finder drawn() =>
        find.byWidgetPredicate((w) => w is RawImage && w.image != null);
    Finder play() => find.byWidgetPredicate(
      (w) => w is SymbolIcon && w.symbol == Symbol.play,
    );

    testWidgets('a film shows one of its own pictures, with the sign that '
        'it plays', (tester) async {
      await pump(
        tester,
        const FileThumb('VID_1.mp4', source: '/s/VID_1.mp4'),
        made: _png,
      );
      expect(asked.single.$1, '/s/VID_1.mp4');
      // Enough for a film that lies on its side to fill the place.
      expect(asked.single.$2, inInclusiveRange(150, 200));
      expect(drawn(), findsOneWidget);
      expect(play(), findsOneWidget);
      expect(tester.getSize(find.byType(FileThumb)), const Size(44, 40));
    });

    testWidgets('a document keeps the sign of its kind in a list: there its '
        'first page would be a white spot', (tester) async {
      await pump(
        tester,
        const FileThumb('Report.pdf', source: '/s/Report.pdf'),
        made: _png,
      );
      expect(asked, isEmpty);
      expect(drawn(), findsNothing);
    });

    testWidgets('in a square it shows its first page, without the sign that '
        'a film has', (tester) async {
      await pump(
        tester,
        SizedBox(
          width: 160,
          child: FileSquare(
            place: 0,
            name: 'Report.pdf',
            detail: '2.0 MB',
            source: '/s/Report.pdf',
            side: 160,
            checked: false,
            onCheck: (_) {},
            checkLabel: 'Include Report.pdf',
            onView: () {},
            viewLabel: 'Show Report.pdf',
          ),
        ),
        made: _png,
      );
      expect(asked.single.$1, '/s/Report.pdf');
      expect(tester.getSize(drawn()), const Size(160, 160));
      expect(play(), findsNothing);
    });

    testWidgets('where the system makes none the drawn sign stays', (
      tester,
    ) async {
      await pump(tester, const FileThumb('VID_1.mp4', source: '/s/VID_1.mp4'));
      expect(asked, hasLength(1));
      expect(drawn(), findsNothing);
      expect(find.byKey(const ValueKey('thumb-video')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a file that cannot be read here, and an app without the '
        'system\'s pictures, have the sign', (tester) async {
      await pump(tester, const FileThumb('VID_1.mp4'), made: _png);
      expect(asked, isEmpty);
      expect(find.byKey(const ValueKey('thumb-video')), findsOneWidget);
      await pump(
        tester,
        const FileThumb('VID_1.mp4', source: '/s/VID_1.mp4'),
        system: false,
        made: _png,
      );
      expect(find.byKey(const ValueKey('thumb-video')), findsOneWidget);
    });

    testWidgets('a photo is read by the app itself', (tester) async {
      await pump(
        tester,
        const FileThumb('IMG_1.jpg', source: '/s/IMG_1.jpg'),
        made: _png,
      );
      expect(asked, isEmpty);
      expect(find.byKey(const ValueKey('thumb-own')), findsOneWidget);
    });

    testWidgets('a photo the app cannot read itself (a document of a '
        'phone) is the system\'s to show', (tester) async {
      await pump(
        tester,
        const FileThumb('IMG_1.jpg', source: '/content/7/IMG_1.jpg'),
        made: _png,
        only: (path) => path.startsWith('/content/'),
      );
      expect(asked.single.$1, '/content/7/IMG_1.jpg');
      expect(drawn(), findsOneWidget);
      // No film: nothing says that it plays.
      expect(play(), findsNothing);
    });

    testWidgets('a square shows it as large as it is', (tester) async {
      await pump(
        tester,
        SizedBox(
          width: 160,
          child: FileSquare(
            place: 0,
            name: 'VID_1.mp4',
            detail: '48.0 MB',
            source: '/s/VID_1.mp4',
            side: 160,
            checked: false,
            onCheck: (_) {},
            checkLabel: 'Include VID_1.mp4',
            onView: () {},
            viewLabel: 'Show VID_1.mp4',
          ),
        ),
        made: _png,
      );
      expect(asked.single.$2, inInclusiveRange(500, 600));
      expect(drawn(), findsOneWidget);
      expect(tester.getSize(drawn()), const Size(160, 160));
      expect(play(), findsOneWidget);
    });

    testWidgets('so does Activity, where pictures are on', (tester) async {
      const film = ActivityFile(
        op: 1,
        item: 'i1',
        place: 0,
        name: 'VID_1.mp4',
        bytes: 48000000,
        localPath: '/s/VID_1.mp4',
        category: FileCategory.media,
      );
      await pump(
        tester,
        const ActivityThumb(file: film, picture: true),
        made: _png,
      );
      expect(asked.single.$1, '/s/VID_1.mp4');
      expect(drawn(), findsOneWidget);
      await pump(
        tester,
        const ActivityThumb(file: film, picture: false),
        made: _png,
      );
      expect(asked, isEmpty);
      expect(find.byKey(const ValueKey('activity-sign')), findsOneWidget);
    });
  });
}
