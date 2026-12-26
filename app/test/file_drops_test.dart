import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/file_drops.dart';

void main() {
  group('files dragged onto the window', () {
    test('are taken only while drops are taken: the system is told when '
        'that changes, and only then', () {
      final told = <bool>[];
      final got = <List<String>>[];
      final drops = FileDrops(told.add)..onDropped = got.add;
      var changes = 0;
      drops.addListener(() => changes++);

      // Not taken yet: held over the window, nothing shows; let go,
      // nothing comes.
      drops.entered();
      expect(drops.over, isFalse);
      drops.dropped(['/a.pdf']);
      expect(got, isEmpty);

      drops.taking = true;
      drops.taking = true;
      expect(told, [true]);
      drops.entered();
      expect(drops.over, isTrue);
      drops.exited();
      expect(drops.over, isFalse);
      drops.entered();
      drops.dropped(['/a.pdf', '/b.pdf']);
      expect(drops.over, isFalse, reason: 'let go: nothing is held');
      expect(got, [
        ['/a.pdf', '/b.pdf'],
      ]);
      // Nothing in it: nothing to say.
      drops.dropped([]);
      expect(got.length, 1);

      // No longer taken while files are held: the hint goes.
      drops.entered();
      drops.taking = false;
      expect(told, [true, false]);
      expect(drops.over, isFalse);
      expect(changes, greaterThan(0));
    });

    test('files copied elsewhere are pasted as if they were dropped: only '
        'while drops are taken; with no file copied it is said', () async {
      var copied = ['/a.pdf', '/Folder'];
      var asked = 0;
      final got = <List<String>>[];
      var nothing = 0;
      final drops =
          FileDrops(
              (_) {},
              copied: () async {
                asked++;
                return copied;
              },
            )
            ..onDropped = got.add
            ..onNothingCopied = () => nothing++;

      await drops.paste();
      expect((asked, got.length, nothing), (0, 0, 0), reason: 'not taken');

      drops.taking = true;
      await drops.paste();
      expect(got, [
        ['/a.pdf', '/Folder'],
      ]);
      expect(nothing, 0);

      copied = [];
      await drops.paste();
      expect(got.length, 1);
      expect(nothing, 1);
    });

    test('a page that opened while the clipboard was read takes nothing: '
        'pressed twice, the files are listed once', () async {
      final first = Completer<List<String>>();
      final got = <List<String>>[];
      final drops = FileDrops((_) {}, copied: () => first.future)
        ..onDropped = got.add
        ..taking = true;
      final once = drops.paste();
      final twice = drops.paste();
      first.complete(['/a.pdf']);
      await once;
      await twice;
      expect(got.length, 1);

      final late = drops.paste();
      drops.taking = false;
      await late;
      expect(got.length, 1);
    });

    test('through the channel: what is copied is asked for, the '
        "menu's Paste comes in, and so does what another program shares, "
        'which is given once', () async {
      const channel = MethodChannel('screensync/drops');
      final messenger =
          TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
      var shared = <Object?>['/b.pdf'];
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'copied':
            return ['/a.pdf'];
          case 'takeShared':
            final now = shared;
            shared = [];
            return now;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      Future<void> system(String method) => messenger.handlePlatformMessage(
        'screensync/drops',
        const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
        (_) {},
      );

      final got = <List<String>>[];
      var told = 0;
      final drops = FileDrops.onChannel()
        ..onDropped = got.add
        ..onShared = (() => told++)
        ..taking = true;
      await system('paste');
      await pumpEventQueue();
      expect(got, [
        ['/a.pdf'],
      ]);
      await system('shared');
      expect(told, 1);
      expect(await drops.takeShared(), ['/b.pdf']);
      expect(await drops.takeShared(), isEmpty);

      messenger.setMockMethodCallHandler(channel, null);
      expect(await drops.takeShared(), isEmpty, reason: 'nobody answers');
    });

    test('a dropped folder is its files, each with where it lies; a file '
        'is itself, also one that is gone: the send says so', () {
      final tmp = Directory.systemTemp.createTempSync('drops');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final one = File('${tmp.path}/one.pdf')..writeAsStringSync('1');
      final trip = Directory('${tmp.path}/Trip')..createSync();
      File('${trip.path}/a.jpg').writeAsStringSync('a');
      File('${trip.path}/b.jpg').writeAsStringSync('b');

      final picked = pickedFromPaths([
        one.path,
        trip.path,
        '${tmp.path}/gone.txt',
      ]);
      expect(
        [for (final file in picked) file.file.path.split('/').last],
        ['one.pdf', 'a.jpg', 'b.jpg', 'gone.txt'],
      );
      expect(picked.first.folder, isNull);
      expect(picked[1].folder, 'Trip');
    });
  });

  group('the part of the window that takes drops', () {
    Future<void> pump(
      WidgetTester tester,
      FileDrops? drops, {
      bool active = true,
      void Function(List<String>)? onDropped,
    }) => tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light, desktop: true),
        home: Scaffold(
          body: DropZone(
            drops: drops,
            active: active,
            label: 'Drop the files here to send them',
            onDropped: onDropped ?? (_) {},
            child: const Center(child: Text('Home')),
          ),
        ),
      ),
    );

    testWidgets('takes drops while it is active, says what letting go '
        'does while files are held over it, and hands over what was let '
        'go', (tester) async {
      final told = <bool>[];
      final got = <List<String>>[];
      final drops = FileDrops(told.add);
      await pump(tester, drops, onDropped: got.add);
      await tester.pump();
      expect(told, [true]);
      expect(find.byKey(const ValueKey('drop-hint')), findsNothing);

      drops.entered();
      await tester.pump();
      expect(find.byKey(const ValueKey('drop-hint')), findsOneWidget);
      expect(find.text('Drop the files here to send them'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);

      drops.dropped(['/a.pdf']);
      await tester.pump();
      expect(find.byKey(const ValueKey('drop-hint')), findsNothing);
      expect(got, [
        ['/a.pdf'],
      ]);
    });

    testWidgets('takes none while it is not active, nor while a page lies '
        'over it; and again when that page is closed', (tester) async {
      final told = <bool>[];
      final got = <List<String>>[];
      final drops = FileDrops(told.add);
      await pump(tester, drops, active: false, onDropped: got.add);
      await tester.pump();
      expect(drops.taking, isFalse);
      drops.entered();
      drops.dropped(['/a.pdf']);
      await tester.pump();
      expect(got, isEmpty);
      expect(find.byKey(const ValueKey('drop-hint')), findsNothing);

      await pump(tester, drops, onDropped: got.add);
      await tester.pump();
      expect(drops.taking, isTrue);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('A page over it')),
        ),
      );
      await tester.pumpAndSettle();
      expect(drops.taking, isFalse);
      drops.dropped(['/a.pdf']);
      expect(got, isEmpty);
      navigator.pop();
      await tester.pumpAndSettle();
      expect(drops.taking, isTrue);
    });

    testWidgets('where nothing can be dropped it is its child alone; taken '
        'out of the window, it takes no more', (tester) async {
      await pump(tester, null);
      expect(find.text('Home'), findsOneWidget);
      final drops = FileDrops((_) {});
      await pump(tester, drops);
      await tester.pump();
      expect(drops.taking, isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(drops.taking, isFalse);
      expect(drops.onDropped, isNull);
    });
  });
}
