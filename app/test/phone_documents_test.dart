import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/content_file.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/phone_shell.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/sync_store.dart' show SourceProblem;

/// The phone app without access to all files: what it reads by a path is
/// only what it saved itself; everything else the phone's own part reads
/// for it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory tmp;
  late List<MethodCall> calls;
  late List<Map<String, Object?>> picked;
  late Object? folder;
  late Object? listing;
  late GlobalKey<NavigatorState> navigator;
  late PhoneShell shell;

  /// What the phone answers in place of its usual answer: by method.
  late Map<String, Object? Function(MethodCall)> instead;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('phone_documents_test');
    calls = [];
    picked = [];
    folder = null;
    listing = null;
    instead = {};
    navigator = GlobalKey<NavigatorState>();
    shell = PhoneShell(navigator, onScreen: () => true);
    messenger.setMockMethodCallHandler(phoneChannel, (call) async {
      calls.add(call);
      final other = instead[call.method];
      if (other != null) return other(call);
      switch (call.method) {
        case 'pickFiles':
        case 'pickMedia':
          return picked;
        case 'pickFolder':
          return folder;
        case 'docList':
          return listing;
        case 'copyToCache':
          final args = call.arguments as Map;
          final copy = File('${tmp.path}/cache/${args['name']}')
            ..createSync(recursive: true)
            ..writeAsStringSync('copied');
          return copy.path;
        case 'takeShare':
          return {'items': picked, 'unreadable': 0, 'text': null};
      }
      return null;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(phoneChannel, null);
    tmp.deleteSync(recursive: true);
  });

  List<String> methods() => [for (final call in calls) call.method];

  Map<String, Object?> photo(
    int number, {
    String name = 'IMG_0001.jpg',
    Object? bytes = 4200000,
    int? modified,
  }) => {
    'uri': 'content://media/picker/0/media/$number',
    'authority': 'media',
    'docId': '',
    'data': null,
    'name': name,
    'modified': modified,
    'bytes': bytes,
  };

  group('a picked document the app cannot read by a path', () {
    test('is sent from its address: nothing is copied', () async {
      final day = DateTime(2026, 5, 1, 12);
      picked = [photo(7, modified: day.millisecondsSinceEpoch)];
      final files = await shell.chooseMediaToSend(en);
      expect(files, hasLength(1));
      final file = files.single.file;
      expect(file, isA<ContentFile>());
      expect((file as ContentFile).address, 'content://media/picker/0/media/7');
      expect(file.path, startsWith('$kDocumentsRoot/'));
      expect(file.path, endsWith('/IMG_0001.jpg'));
      expect(file.lengthSync(), 4200000);
      expect(file.lastModifiedSync(), day);
      // It is no copy, and nothing the app could read again later: what
      // was sent keeps no path of it.
      expect(files.single.temporary, isTrue);
      expect(files.single.modified, day);
      expect(methods(), ['pickMedia']);
    });

    test('the chooser of files gives the same', () async {
      picked = [
        {
          'uri': 'content://com.android.providers.media.documents/document/9',
          'authority': 'com.android.providers.media.documents',
          'docId': 'document:9',
          'data': null,
          'name': 'Contract.pdf',
          'modified': null,
          'bytes': 12,
        },
      ];
      final files = await shell.chooseFiles(en);
      expect(files.single.file, isA<ContentFile>());
      expect(files.single.file.path, endsWith('/Contract.pdf'));
      expect(files.single.modified, isNull);
      expect(methods(), ['pickFiles']);
    });

    test('two documents of one name are two files', () async {
      picked = [photo(1), photo(2)];
      final files = await shell.chooseMediaToSend(en);
      expect(files, hasLength(2));
      expect(files[0].file.path, isNot(files[1].file.path));
      expect(files.map((f) => f.file.path.split('/').last).toSet(), {
        'IMG_0001.jpg',
      });
    });

    test('a name cannot lead out of its place', () async {
      picked = [photo(1, name: r'a/..\b.jpg'), photo(2, name: ' ')];
      final files = await shell.chooseMediaToSend(en);
      expect(files[0].file.path.split('/').last, 'a_.._b.jpg');
      expect(files[0].file.path.split('/'), hasLength(4));
      expect(files[1].file.path.split('/').last, 'file');
    });

    test('an empty one is no reason for a copy', () async {
      picked = [photo(1, bytes: 0)];
      final files = await shell.chooseMediaToSend(en);
      expect(files.single.file, isA<ContentFile>());
      expect(files.single.file.lengthSync(), 0);
    });

    test('one whose size nobody knows is copied first, as before', () async {
      picked = [photo(1, bytes: null), photo(2, bytes: -1)];
      final files = await shell.chooseMediaToSend(en);
      expect(files, hasLength(2));
      expect(files.every((f) => f.file is! ContentFile), isTrue);
      expect(files.every((f) => f.temporary), isTrue);
      expect(methods().where((m) => m == 'copyToCache'), hasLength(2));
    });

    test('one the app saved itself is sent from where it lies', () async {
      final own = File('${tmp.path}/Download/File Syncer/a.pdf')
        ..createSync(recursive: true)
        ..writeAsStringSync('pdf');
      picked = [
        {
          'uri': 'content://x/1',
          'authority': 'com.android.providers.media.documents',
          'docId': 'document:5',
          'data': own.path,
          'name': 'a.pdf',
          'bytes': 3,
        },
      ];
      final files = await shell.chooseFiles(en);
      expect(files.single.file, isNot(isA<ContentFile>()));
      expect(files.single.file.path, own.path);
      expect(files.single.temporary, isFalse);
    });

    test('what another app shared is copied all the same: its leave ends '
        'with that app\'s', () async {
      picked = [photo(1)];
      final shared = await shell.takeShared(en);
      expect(shared!.files.single.file, isNot(isA<ContentFile>()));
      expect(shared.files.single.temporary, isTrue);
      expect(methods(), contains('copyToCache'));
    });

    test('its small picture and its viewer are asked for by its address; '
        'only the phone can make its picture', () async {
      picked = [photo(7)];
      final path = (await shell.chooseMediaToSend(en)).single.file.path;
      expect(shell.pictureByPhone(path), isTrue);
      expect(
        shell.pictureByPhone('/storage/emulated/0/Download/a.jpg'),
        isFalse,
      );
      calls.clear();
      instead['smallPicture'] = (_) => Uint8List.fromList([1, 2, 3]);
      instead['openFile'] = (_) => true;
      expect(await shell.smallPicture(path, 160), [1, 2, 3]);
      expect(await shell.openFile(path), isTrue);
      expect(calls[0].arguments, {
        'uri': 'content://media/picker/0/media/7',
        'side': 160,
      });
      expect(calls[1].arguments, {'uri': 'content://media/picker/0/media/7'});
      // A phone that refuses has neither.
      instead['smallPicture'] = (_) => throw PlatformException(code: 'no');
      instead['openFile'] = (_) => throw PlatformException(code: 'no');
      expect(await shell.smallPicture(path, 160), isNull);
      expect(await shell.openFile(path), isFalse);
    });
  });

  group('a folder that is picked to be sent', () {
    const trip = {
      'authority': 'com.android.externalstorage.documents',
      'docId': 'primary:DCIM/Trip',
    };
    const root = '/storage/emulated/0/DCIM/Trip';

    test('is listed by the phone, each file with its folder, in the order '
        'they lie; nothing hidden', () async {
      folder = trip;
      listing = {
        'names': [
          'b.jpg',
          'day 1/z.jpg',
          'a.jpg',
          'day 1/inside/c.mp4',
          '.hidden/x.jpg',
          'day 1/.secret',
        ],
        'bytes': [20, 30, 10, 40, 1, 1],
        'modified': [2000, 3000, 1000, 4000, 1, 1],
        'complete': true,
      };
      final files = await shell.chooseFolderToSend(en);
      expect(files!.map((f) => (f.file.path, f.folder)), [
        ('$root/a.jpg', 'Trip'),
        ('$root/b.jpg', 'Trip'),
        ('$root/day 1/inside/c.mp4', 'Trip/day 1/inside'),
        ('$root/day 1/z.jpg', 'Trip/day 1'),
      ]);
      expect(files.every((f) => f.file is ContentFile), isTrue);
      expect(files.map((f) => f.file.lengthSync()), [10, 20, 40, 30]);
      expect(
        files.first.file.lastModifiedSync(),
        DateTime.fromMillisecondsSinceEpoch(1000),
      );
      expect((files.first.file as ContentFile).address, isNull);
      expect(files.every((f) => f.temporary), isTrue);
      // The day the phone listed is the day the review shows and sorts by.
      expect(files.map((f) => f.modified), [
        for (final at in [1000, 2000, 4000, 3000])
          DateTime.fromMillisecondsSinceEpoch(at),
      ]);
      expect(methods(), ['pickFolder', 'docList']);
      expect(calls.last.arguments, {'path': root});
      expect(shell.pictureByPhone('$root/a.jpg'), isTrue);
    });

    test('is still a folder the app can come back to: auto-sync is '
        'offered for it', () async {
      folder = trip;
      listing = {
        'names': ['a.jpg', 'day 1/z.jpg'],
        'bytes': [10, 30],
        'modified': [1000, 3000],
        'complete': true,
      };
      final files = await shell.chooseFolderToSend(en);
      expect(wholeFolderOf(files!), root);
    });

    test('a file whose day the phone does not know has none', () async {
      folder = trip;
      listing = {
        'names': ['a.jpg'],
        'bytes': [10],
        'modified': [0],
        'complete': true,
      };
      final files = await shell.chooseFolderToSend(en);
      expect(files!.single.modified, isNull);
    });

    test('with nothing in it gives no files; left without a choice, '
        'nothing', () async {
      folder = trip;
      listing = {
        'names': <String>[],
        'bytes': <int>[],
        'modified': <int>[],
        'complete': true,
      };
      expect(await shell.chooseFolderToSend(en), isEmpty);
      folder = null;
      expect(await shell.chooseFolderToSend(en), isNull);
    });

    test('that the phone does not list gives no files', () async {
      folder = trip;
      listing = {'problem': 'noAccess'};
      expect(await shell.chooseFolderToSend(en), isEmpty);
      instead['docList'] = (_) => throw PlatformException(code: 'no');
      expect(await shell.chooseFolderToSend(en), isEmpty);
    });

    test('in a cloud has no path: no files, and the phone is not asked to '
        'list it', () async {
      folder = {
        'authority': 'com.google.android.apps.docs.storage',
        'docId': 'acc=1;doc=2',
      };
      expect(await shell.chooseFolderToSend(en), isEmpty);
      expect(methods(), ['pickFolder']);
    });
  });

  group('a file that is there and that the app cannot open by its path '
      '(another app made it: a photo in a folder auto-sync copies from)', () {
    test('is the phone\'s to make a picture of, a photo too', () async {
      final shut = File('${tmp.path}/IMG_0007.jpg')..writeAsBytesSync([1, 2]);
      await Process.run('chmod', ['000', shut.path]);
      addTearDown(() => Process.run('chmod', ['644', shut.path]));
      expect(shell.pictureByPhone(shut.path), isTrue);
    });

    test('one the app can open it reads itself, and of one that is gone '
        'the phone is not asked', () {
      final own = File('${tmp.path}/own.jpg')..writeAsBytesSync([1, 2]);
      expect(shell.pictureByPhone(own.path), isFalse);
      expect(shell.pictureByPhone('${tmp.path}/gone.jpg'), isFalse);
    });

    test('is looked at once: a list asks about each of its rows whenever '
        'it is drawn', () async {
      final shut = File('${tmp.path}/IMG_0008.jpg')..writeAsBytesSync([1, 2]);
      await Process.run('chmod', ['000', shut.path]);
      expect(shell.pictureByPhone(shut.path), isTrue);
      await Process.run('chmod', ['644', shut.path]);
      expect(shell.pictureByPhone(shut.path), isTrue);
    });
  });

  group('the folder of an auto-sync rule', () {
    const camera = '/storage/emulated/0/DCIM/Camera';

    Future<void> pump(WidgetTester tester) => tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        navigatorKey: navigator,
        home: const Scaffold(body: Text('home')),
      ),
    );

    test('is chosen in the system\'s chooser, and the phone keeps the leave '
        'for it', () async {
      folder = {
        'authority': 'com.android.externalstorage.documents',
        'docId': 'primary:DCIM/Camera',
      };
      expect(await shell.chooseFolderToSync(en), camera);
      expect(calls.single.method, 'pickFolder');
      expect(calls.single.arguments, {'docId': null, 'keep': true});
    });

    testWidgets('one without a path is not taken, and a sheet says so', (
      tester,
    ) async {
      await pump(tester);
      folder = {
        'authority': 'com.google.android.apps.docs.storage',
        'docId': 'acc=1;doc=2',
      };
      final chosen = shell.chooseFolderToSync(en);
      await tester.pumpAndSettle();
      expect(find.text(en.folderUnusableText), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(await chosen, isNull);
    });

    test('is looked into by the phone: names, sizes and days, without what '
        'auto-sync leaves out', () async {
      listing = {
        'names': [
          'a.jpg',
          'sub/b.mp4',
          'c.jpg.screensync.part',
          'sub/.trashed-1.jpg',
          'Thumbs.db',
          'saved/d.jpg',
          '~\$draft.docx',
        ],
        'bytes': [10, 20, 30, 40, 50, 60, 70],
        'modified': [1000, 2000, 3000, 4000, 5000, 6000, 7000],
        'complete': true,
      };
      final scan = await shell.scanFolder(
        '$camera/',
        skip: {'$camera/saved/d.jpg'},
      );
      expect(scan.ok, isTrue);
      expect(scan.files.keys, ['a.jpg', 'sub/b.mp4']);
      expect(scan.files['sub/b.mp4']!.bytes, 20);
      expect(scan.files['sub/b.mp4']!.modified, 2000);
      expect(calls.single.method, 'docList');
    });

    test('a folder inside that could not be looked into leaves the look '
        'incomplete', () async {
      listing = {
        'names': ['a.jpg'],
        'bytes': [10],
        'modified': [1000],
        'complete': false,
      };
      final scan = await shell.scanFolder(camera);
      expect(scan.complete, isFalse);
      expect(scan.ok, isFalse);
      expect(scan.files, hasLength(1));
    });

    test('without the user\'s leave nothing is known of it; one that is '
        'gone is gone', () async {
      listing = {'problem': 'noAccess'};
      expect((await shell.scanFolder(camera)).problem, SourceProblem.noAccess);
      listing = {'problem': 'gone'};
      expect((await shell.scanFolder(camera)).problem, SourceProblem.gone);
      // A phone that does not answer says nothing of what is there.
      listing = null;
      expect((await shell.scanFolder(camera)).problem, SourceProblem.noAccess);
      instead['docList'] = (_) => throw PlatformException(code: 'no');
      final scan = await shell.scanFolder(camera);
      expect(scan.problem, SourceProblem.noAccess);
      expect(scan.files, isEmpty);
    });

    test('a file deeper than auto-sync goes is left out', () async {
      final deep = [for (var i = 0; i < 26; i++) 'd$i'].join('/');
      listing = {
        'names': ['$deep/a.jpg', 'top.jpg'],
        'bytes': [1, 2],
        'modified': [1, 2],
        'complete': true,
      };
      expect((await shell.scanFolder(camera)).files.keys, ['top.jpg']);
    });

    test('its files are read by the phone, asked about each time', () async {
      final file = shell.sourceFile('$camera/a.jpg');
      expect(file, isA<ContentFile>());
      expect(file.path, '$camera/a.jpg');
      instead['docStat'] = (_) => {'bytes': 5, 'modified': 1000};
      expect(await file.length(), 5);
      instead['docStat'] = (_) => {'bytes': 6, 'modified': 1000};
      expect(await file.length(), 6);
    });

    test('the phone is told which folders the rules copy from, and which '
        'they copied from before', () async {
      await shell.keepFolders([camera], gone: ['/storage/emulated/0/Old']);
      expect(calls.single.method, 'docFolders');
      expect(calls.single.arguments, {
        'kept': [camera],
        'gone': ['/storage/emulated/0/Old'],
      });
    });
  });

  group('the folders auto-sync copies from are followed', () {
    late ChangeNotifier changes;
    late List<String>? sources;

    /// What the phone was told, each time: "kept … gone …".
    late List<String> told;
    late void Function() stop;

    setUp(() {
      changes = ChangeNotifier();
      sources = null;
      told = [];
    });
    tearDown(() {
      stop();
      changes.dispose();
    });

    void follow() => stop = followSyncFolders(
      changes: changes,
      sources: () => sources,
      tell: (kept, gone) =>
          told.add('kept ${kept.join(',')} gone ${gone.join(',')}'),
    );

    test('while nobody knows them nothing is told: the phone would let go '
        'of the leave for every folder', () {
      follow();
      changes.notifyListeners();
      expect(told, isEmpty);
    });

    test('once they are known the phone hears them, and again only when '
        'they are others', () {
      follow();
      sources = ['/a'];
      changes.notifyListeners();
      expect(told, ['kept /a gone ']);
      changes.notifyListeners();
      expect(told, hasLength(1));
      sources = ['/a', '/b'];
      changes.notifyListeners();
      expect(told.last, 'kept /a,/b gone ');
    });

    test('they are told at once when they are known from the start', () {
      sources = ['/a'];
      follow();
      expect(told, ['kept /a gone ']);
    });

    test('a folder is gone only when it was one of them before', () {
      sources = ['/a', '/b'];
      follow();
      sources = ['/b'];
      changes.notifyListeners();
      expect(told.last, 'kept /b gone /a');
      sources = [];
      changes.notifyListeners();
      expect(told.last, 'kept  gone /b');
    });

    test('with no rules from the start there is nothing to tell', () {
      sources = [];
      follow();
      changes.notifyListeners();
      expect(told, isEmpty);
    });

    test('a database that cannot be asked for a while costs no folder its '
        'leave', () {
      sources = ['/a'];
      follow();
      sources = null;
      changes.notifyListeners();
      expect(told, hasLength(1));
      sources = ['/a'];
      changes.notifyListeners();
      expect(told, hasLength(1));
      sources = [];
      changes.notifyListeners();
      expect(told.last, 'kept  gone /a');
    });

    test('once stopped nothing more is told', () {
      follow();
      stop();
      sources = ['/a'];
      changes.notifyListeners();
      expect(told, isEmpty);
    });
  });

  group('which Android this is', () {
    test('is asked once', () async {
      instead['sdk'] = (_) => 29;
      expect(await shell.sdk(), 29);
      expect(await shell.sdk(), 29);
      expect(methods(), ['sdk']);
    });

    test('a phone that does not say is taken for a new one', () async {
      instead['sdk'] = (_) => throw PlatformException(code: 'no');
      expect(await shell.sdk(), greaterThanOrEqualTo(30));
    });
  });

  group('whether files can be saved into a folder', () {
    test('is tried with a half file, which is taken away again', () {
      expect(canSaveInto(tmp.path), isTrue);
      expect(tmp.listSync(), isEmpty);
    });

    test('a folder that is not there takes nothing, and is not made', () {
      expect(canSaveInto('${tmp.path}/none'), isFalse);
      expect(Directory('${tmp.path}/none').existsSync(), isFalse);
    });
  });
}
