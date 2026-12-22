import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync/src/content_file.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('test/documents');

  /// What the phone holds: each document's bytes, by its address or path.
  late Map<String, Uint8List> held;
  late Map<String, int> changed;
  late List<MethodCall> calls;
  late Map<int, (Uint8List, int)> readers;
  late int next;

  /// What the phone answers in place of its usual answer: by method.
  late Map<String, Object? Function(MethodCall)> instead;

  Uint8List bytesOf(int length, [int seed = 7]) => Uint8List.fromList([
    for (var i = 0; i < length; i++) (i * 31 + seed) % 251,
  ]);

  setUp(() {
    held = {};
    changed = {};
    calls = [];
    readers = {};
    next = 1;
    instead = {};
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      final other = instead[call.method];
      if (other != null) return other(call);
      final args = (call.arguments as Map).cast<String, Object?>();
      String key() => (args['uri'] ?? args['path'])! as String;
      switch (call.method) {
        case 'docStat':
          final bytes = held[key()];
          if (bytes == null) return null;
          return {'bytes': bytes.length, 'modified': changed[key()] ?? 0};
        case 'docOpen':
          final bytes = held[key()];
          if (bytes == null) throw PlatformException(code: 'gone');
          final id = next++;
          readers[id] = (bytes, args['from']! as int);
          return id;
        case 'docRead':
          final id = args['id']! as int;
          final (bytes, at) = readers[id]!;
          final most = args['most']! as int;
          final end = at + most > bytes.length ? bytes.length : at + most;
          readers[id] = (bytes, end);
          return Uint8List.sublistView(bytes, at, end);
        case 'docClose':
          readers.remove(args['id']);
          return null;
      }
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  ContentFile document(
    String uri,
    Uint8List bytes, {
    String name = 'a.jpg',
    DateTime? modified,
  }) {
    held[uri] = bytes;
    return ContentFile.document(
      channel,
      address: uri,
      path: '/documents/1/$name',
      bytes: bytes.length,
      modified: modified,
    );
  }

  List<String> methods() => [for (final call in calls) call.method];

  group('a document the user picked', () {
    test('says its size, its day and its name without asking the phone', () {
      final day = DateTime(2026, 5, 1, 12);
      final file = document('content://x/1', bytesOf(1000), modified: day);
      expect(file.path, '/documents/1/a.jpg');
      expect(file.lengthSync(), 1000);
      expect(file.lastModifiedSync(), day);
      expect(file.existsSync(), isTrue);
      final stat = file.statSync();
      expect(stat.type, FileSystemEntityType.file);
      expect(stat.size, 1000);
      expect(stat.modified, day);
      expect(file.address, 'content://x/1');
      expect(calls, isEmpty);
    });

    test('and the same when it is asked without haste', () async {
      final day = DateTime(2026, 5, 1, 12);
      final file = document('content://x/1', bytesOf(10), modified: day);
      expect(await file.length(), 10);
      expect(await file.lastModified(), day);
      expect(await file.exists(), isTrue);
      expect((await file.stat()).size, 10);
      expect(calls, isEmpty);
    });

    test('one whose day nobody knows has the day it was picked', () {
      final before = DateTime.now();
      final file = document('content://x/1', bytesOf(10));
      expect(file.lastModifiedSync().isBefore(before), isFalse);
      // The same day every time: a check that reads it twice sees no
      // change.
      expect(file.lastModifiedSync(), file.lastModifiedSync());
    });

    test('is read piece by piece, and the phone is told when it is '
        'over', () async {
      final bytes = bytesOf(kDocumentPiece * 2 + 5);
      final file = document('content://x/1', bytes);
      final pieces = await file.openRead().toList();
      expect(pieces.map((p) => p.length), [kDocumentPiece, kDocumentPiece, 5]);
      expect(pieces.expand((p) => p).toList(), bytes);
      expect(calls.first.method, 'docOpen');
      expect(calls.first.arguments, {'uri': 'content://x/1', 'from': 0});
      expect(calls.last.method, 'docClose');
      expect(readers, isEmpty);
    });

    test('an empty one is read to its end at once', () async {
      final file = document('content://x/1', Uint8List(0));
      expect(await file.openRead().toList(), isEmpty);
      expect(readers, isEmpty);
    });

    test('a part of it is read from where it begins to where it '
        'ends', () async {
      final bytes = bytesOf(kDocumentPiece + 100);
      final file = document('content://x/1', bytes);
      final part = await file.openRead(10, kDocumentPiece + 20).toList();
      expect(
        part.expand((p) => p).toList(),
        bytes.sublist(10, kDocumentPiece + 20),
      );
      expect(calls.first.arguments, {'uri': 'content://x/1', 'from': 10});
      expect(readers, isEmpty);
    });

    test('a reading that is given up is closed on the phone', () async {
      final file = document('content://x/1', bytesOf(kDocumentPiece * 3));
      await for (final _ in file.openRead()) {
        break;
      }
      // The phone hears of it a moment later.
      await pumpEventQueue();
      expect(readers, isEmpty);
      expect(methods().last, 'docClose');
    });

    test('one the phone will not open cannot be read, as a file that '
        'cannot be read', () async {
      final file = ContentFile.document(
        channel,
        address: 'content://x/none',
        path: '/documents/2/b.pdf',
        bytes: 5,
      );
      await expectLater(
        file.openRead().toList(),
        throwsA(isA<FileSystemException>()),
      );
    });

    test('one that breaks off in the middle ends as a file that cannot be '
        'read, and is closed', () async {
      final file = document('content://x/1', bytesOf(kDocumentPiece * 2));
      var reads = 0;
      instead['docRead'] = (call) {
        if (reads++ == 0) return bytesOf(kDocumentPiece);
        throw PlatformException(code: 'read');
      };
      await expectLater(
        file.openRead().toList(),
        throwsA(isA<FileSystemException>()),
      );
      expect(methods().last, 'docClose');
    });

    test('one whose phone has no such part cannot be read', () async {
      messenger.setMockMethodCallHandler(channel, null);
      final file = ContentFile.document(
        channel,
        address: 'content://x/1',
        path: '/documents/1/a.jpg',
        bytes: 5,
      );
      await expectLater(
        file.openRead().toList(),
        throwsA(isA<FileSystemException>()),
      );
    });

    test('its digest is that of its bytes', () async {
      final bytes = bytesOf(kDocumentPiece + 77);
      final file = document('content://x/1', bytes);
      final plain = File(
        '${Directory.systemTemp.createTempSync('doc').path}/plain',
      )..writeAsBytesSync(bytes);
      addTearDown(() => plain.parent.deleteSync(recursive: true));
      expect(await sha256OfFile(file), await sha256OfFile(plain));
    });

    test('opened, it is read into a buffer from the place that was '
        'set', () async {
      final bytes = bytesOf(1000);
      final file = document('content://x/1', bytes);
      final reader = await file.open();
      await reader.setPosition(100);
      final buffer = Uint8List(300);
      var read = 0;
      while (read < 250) {
        final more = await reader.readInto(buffer, read, 250);
        expect(more, greaterThan(0));
        read += more;
      }
      expect(buffer.sublist(0, 250), bytes.sublist(100, 350));
      expect(buffer.sublist(250), everyElement(0));
      expect(await reader.position(), 350);
      await reader.close();
      expect(readers, isEmpty);
      expect(calls.first.arguments, {'uri': 'content://x/1', 'from': 100});
    });

    test('opened and read to its end, it gives nothing more', () async {
      final file = document('content://x/1', bytesOf(10));
      final reader = await file.open();
      final buffer = Uint8List(64);
      expect(await reader.readInto(buffer), 10);
      expect(await reader.readInto(buffer), 0);
      await reader.close();
      expect(readers, isEmpty);
    });

    test('opened and closed without a reading, the phone hears '
        'nothing', () async {
      final file = document('content://x/1', bytesOf(10));
      file.openSync().closeSync();
      await (await file.open()).close();
      expect(calls, isEmpty);
    });

    test('deleting it deletes nothing: it is the user\'s own. The phone '
        'is told that the app is done with it, and lets go of the leave it '
        'kept for it', () async {
      final file = document('content://x/1', bytesOf(10));
      file.deleteSync();
      await pumpEventQueue();
      expect(calls.single.method, 'docLetGo');
      expect(calls.single.arguments, {'uri': 'content://x/1'});
      await file.delete();
      await pumpEventQueue();
      expect(calls.map((c) => c.method), ['docLetGo', 'docLetGo']);
      // Nothing was deleted: the fake phone still has it.
      expect(held.containsKey('content://x/1'), isTrue);
    });

    test('a phone that cannot be told is no trouble', () async {
      instead['docLetGo'] = (_) => throw PlatformException(code: 'no');
      final file = document('content://x/1', bytesOf(10));
      file.deleteSync();
      await file.delete();
      await pumpEventQueue();
    });

    test('a file of a folder is never let go of: the leave is the '
        'folder\'s', () async {
      final file = ContentFile.at(channel, '/storage/emulated/0/DCIM/a.jpg');
      file.deleteSync();
      await file.delete();
      await pumpEventQueue();
      expect(calls, isEmpty);
    });

    test('what cannot be done with a document says so', () {
      final file = document('content://x/1', bytesOf(10));
      expect(() => file.writeAsStringSync('x'), throwsUnsupportedError);
      expect(() => file.renameSync('/y'), throwsUnsupportedError);
    });
  });

  group('a file in a folder the user gave the app', () {
    const path = '/storage/emulated/0/DCIM/Camera/a.jpg';

    test('is asked about each time, as it is now', () async {
      held[path] = bytesOf(40);
      changed[path] = DateTime(2026, 5, 1).millisecondsSinceEpoch;
      final file = ContentFile.at(channel, path);
      expect(file.path, path);
      expect(file.address, isNull);
      var stat = await file.stat();
      expect(stat.type, FileSystemEntityType.file);
      expect(stat.size, 40);
      expect(stat.modified, DateTime(2026, 5, 1));
      held[path] = bytesOf(50);
      stat = await file.stat();
      expect(stat.size, 50);
      expect(await file.length(), 50);
      expect(await file.lastModified(), DateTime(2026, 5, 1));
      expect(await file.exists(), isTrue);
      expect(calls.every((c) => c.method == 'docStat'), isTrue);
      expect(calls.first.arguments, {'path': path});
    });

    test('one the phone listed with its size and day is not asked '
        'again', () async {
      final day = DateTime(2026, 5, 1, 12);
      final file = ContentFile.at(channel, path, bytes: 40, modified: day);
      expect(file.lengthSync(), 40);
      expect(file.lastModifiedSync(), day);
      expect((await file.stat()).size, 40);
      expect(file.existsSync(), isTrue);
      expect(calls, isEmpty);
      held[path] = bytesOf(40);
      expect((await file.openRead().toList()).expand((p) => p), bytesOf(40));
      expect(calls.first.arguments, {'path': path, 'from': 0});
    });

    test('one that is gone is no file', () async {
      final file = ContentFile.at(channel, path);
      expect((await file.stat()).type, FileSystemEntityType.notFound);
      expect(await file.exists(), isFalse);
      await expectLater(file.length(), throwsA(isA<FileSystemException>()));
    });

    test('one the app has no leave for cannot be looked at', () async {
      instead['docStat'] = (_) => throw PlatformException(code: 'access');
      final file = ContentFile.at(channel, path);
      await expectLater(file.stat(), throwsA(isA<FileSystemException>()));
    });

    test('is read by its path', () async {
      held[path] = bytesOf(40);
      final file = ContentFile.at(channel, path);
      expect((await file.openRead().toList()).expand((p) => p), bytesOf(40));
      expect(calls.first.arguments, {'path': path, 'from': 0});
    });

    test('its digest is worked out, and a change while it is read is '
        'noticed', () async {
      held[path] = bytesOf(40);
      changed[path] = 1000;
      final file = ContentFile.at(channel, path);
      final plain = File(
        '${Directory.systemTemp.createTempSync('doc').path}/plain',
      )..writeAsBytesSync(bytesOf(40));
      addTearDown(() => plain.parent.deleteSync(recursive: true));
      expect(await sha256OfFile(file), await sha256OfFile(plain));
      // It changes while its last piece is read.
      instead['docClose'] = (_) {
        changed[path] = 2000;
        return null;
      };
      await expectLater(sha256OfFile(file), throwsA(isA<FileChanged>()));
    });
  });
}
