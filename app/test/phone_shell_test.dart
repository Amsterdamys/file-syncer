import 'package:screensync/src/in_app.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/popups.dart';

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart' show ShownText, TextAction;

import 'package:screensync/src/design.dart';
import 'package:screensync/src/phone_shell.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/shell.dart';

const three = Incoming(
  from: 'Mac',
  count: 3,
  bytes: 4200000,
  folder: kPhoneFolder,
);
const one = Incoming(
  from: 'Mac',
  count: 1,
  bytes: 100000,
  folder: kPhoneFolder,
);

void main() {
  group('pickedPath', () {
    test('a document on the phone\'s own storage', () {
      expect(
        pickedPath(
          authority: 'com.android.externalstorage.documents',
          docId: 'primary:Download/My file.pdf',
        ),
        '/storage/emulated/0/Download/My file.pdf',
      );
    });

    test('a document on a memory card', () {
      expect(
        pickedPath(
          authority: 'com.android.externalstorage.documents',
          docId: '1A2B-3C4D:DCIM/a.jpg',
        ),
        '/storage/1A2B-3C4D/DCIM/a.jpg',
      );
    });

    test('a download named by its path', () {
      expect(
        pickedPath(
          authority: 'com.android.providers.downloads.documents',
          docId: 'raw:/storage/emulated/0/Download/a.zip',
        ),
        '/storage/emulated/0/Download/a.zip',
      );
    });

    test('anything else: the path the system gives, when it is one', () {
      expect(
        pickedPath(
          authority: 'com.android.providers.media.documents',
          docId: 'video:1234',
          data: '/storage/emulated/0/DCIM/Camera/v.mp4',
        ),
        '/storage/emulated/0/DCIM/Camera/v.mp4',
      );
      expect(
        pickedPath(
          authority: 'com.android.providers.downloads.documents',
          docId: 'msf:99',
          data: '/storage/emulated/0/Download/b.pdf',
        ),
        '/storage/emulated/0/Download/b.pdf',
      );
    });

    test('nothing usable → null', () {
      expect(
        pickedPath(
          authority: 'com.google.android.apps.docs.storage',
          docId: 'acc=1;doc=2',
        ),
        isNull,
      );
      expect(
        pickedPath(authority: 'x', docId: 'y', data: 'content://not/a/path'),
        isNull,
      );
      expect(
        pickedPath(
          authority: 'com.android.externalstorage.documents',
          docId: 'nocolon',
        ),
        isNull,
      );
    });

    test('a document id can\'t climb out of its storage', () {
      expect(
        pickedPath(
          authority: 'com.android.externalstorage.documents',
          docId: 'primary:../../data/secret',
        ),
        isNull,
      );
    });
  });

  group('a folder for received files', () {
    test('is shown the way the phone\'s file manager shows it', () {
      expect(
        phoneFolderShown('/storage/emulated/0/Download/File Syncer'),
        'Download/File Syncer',
      );
      expect(phoneFolderShown('/storage/emulated/0/Documents'), 'Documents');
      // Anything else is shown whole.
      expect(
        phoneFolderShown('/storage/1A2B-3C4D/Received'),
        '/storage/1A2B-3C4D/Received',
      );
      expect(phoneFolderShown('/storage/emulated/0'), '/storage/emulated/0');
    });

    test('has a name by which the system\'s chooser can open at it', () {
      expect(
        folderDocId('/storage/emulated/0/Download/File Syncer'),
        'primary:Download/File Syncer',
      );
      expect(folderDocId('/storage/emulated/0'), 'primary:');
      expect(folderDocId('/storage/1A2B-3C4D/Received'), '1A2B-3C4D:Received');
      expect(folderDocId('/storage/1A2B-3C4D'), '1A2B-3C4D:');
      expect(folderDocId('/data/user/0/somewhere'), isNull);
    });

    test('picked in the chooser has a real path, or none', () {
      const storage = 'com.android.externalstorage.documents';
      expect(
        pickedFolder(authority: storage, docId: 'primary:Documents/Received'),
        '/storage/emulated/0/Documents/Received',
      );
      expect(
        pickedFolder(authority: storage, docId: 'primary:'),
        '/storage/emulated/0',
      );
      expect(
        pickedFolder(authority: storage, docId: '1A2B-3C4D:Received'),
        '/storage/1A2B-3C4D/Received',
      );
      // Older phones offer "Downloads" through a provider of its own.
      expect(
        pickedFolder(
          authority: 'com.android.providers.downloads.documents',
          docId: 'downloads',
        ),
        '/storage/emulated/0/Download',
      );
      expect(pickedFolder(authority: storage, docId: 'primary:../x'), isNull);
      // A folder in a cloud has no path on the phone.
      expect(
        pickedFolder(
          authority: 'com.google.android.apps.docs.storage',
          docId: 'acc=1;doc=2',
        ),
        isNull,
      );
    });
  });

  group('PhoneShell', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late Directory tmp;
    late List<MethodCall> calls;
    late List<Map<String, Object?>> picked;
    late GlobalKey<NavigatorState> navigator;
    late PhoneShell shell;
    late bool onScreen;
    late bool noticesAllowed;
    late int asked;

    /// Whether the phone lets a file be saved into a folder, and which
    /// folders it was tried with.
    late bool savable;
    late List<String> probed;

    /// What the phone's own part was told, without the gallery's share.
    List<MethodCall> told() => [
      for (final call in calls)
        if (call.method != 'scanFiles') call,
    ];

    /// The user taps a button of the question's notification.
    Future<void> tapNotice(bool save) => messenger.handlePlatformMessage(
      phoneChannel.name,
      phoneChannel.codec.encodeMethodCall(MethodCall('answer', save)),
      (_) {},
    );

    /// What the user did with a text, once they did it. A test that waited
    /// for an answer that never comes would hang instead of failing.
    List<TextAction> answers(Future<List<TextAction>> shown) {
      final got = <TextAction>[];
      unawaited(shown.then(got.addAll));
      return got;
    }

    /// The user taps Copy in the notification of a text.
    Future<void> tapCopy() => messenger.handlePlatformMessage(
      phoneChannel.name,
      phoneChannel.codec.encodeMethodCall(const MethodCall('copyTapped')),
      (_) {},
    );

    setUp(() {
      onScreen = true;
      noticesAllowed = true;
      asked = 0;
      tmp = Directory.systemTemp.createTempSync('phone_shell_test');
      calls = [];
      picked = [];
      probed = [];
      navigator = GlobalKey<NavigatorState>();
      savable = true;
      shell = PhoneShell(
        navigator,
        onScreen: () => onScreen,
        allowNotices: () async {
          asked++;
          return noticesAllowed;
        },
        savable: (folder) {
          probed.add(folder);
          return savable;
        },
      );
      messenger.setMockMethodCallHandler(phoneChannel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'deviceName':
            return 'Xiaomi 11T Pro';
          case 'pickFiles':
          case 'pickMedia':
            return picked;
          case 'copyToCache':
            final args = call.arguments as Map;
            final copy = File('${tmp.path}/cache/${args['name']}')
              ..createSync(recursive: true)
              ..writeAsStringSync('copied');
            return copy.path;
        }
        return null;
      });
    });
    tearDown(() {
      messenger.setMockMethodCallHandler(phoneChannel, null);
      tmp.deleteSync(recursive: true);
    });

    Future<void> pump(WidgetTester tester) => tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        navigatorKey: navigator,
        home: const Scaffold(body: Text('home')),
      ),
    );

    test('a file of the history is opened and shown by the phone\'s own '
        'part, which says whether it did', () async {
      expect(shell.opensFiles, isTrue);
      expect(shell.revealsFiles, isTrue);
      // Nothing answers yet: it did not open.
      expect(
        await shell.openFile('/storage/emulated/0/Download/a.pdf'),
        isFalse,
      );
      messenger.setMockMethodCallHandler(phoneChannel, (call) async {
        calls.add(call);
        return call.method == 'openFile' || call.method == 'revealFile';
      });
      calls.clear();
      expect(
        await shell.openFile('/storage/emulated/0/Download/a.pdf'),
        isTrue,
      );
      expect(
        await shell.revealFile('/storage/emulated/0/Download/a.pdf'),
        isTrue,
      );
      expect(calls.map((c) => c.method), ['openFile', 'revealFile']);
      expect(calls.first.arguments, {
        'path': '/storage/emulated/0/Download/a.pdf',
      });
      messenger.setMockMethodCallHandler(phoneChannel, (call) async {
        throw PlatformException(code: 'no');
      });
      expect(await shell.openFile('/x'), isFalse);
      expect(await shell.revealFile('/x'), isFalse);
    });

    test('a web page is opened by the phone\'s own part, in the browser '
        'the phone has, which says whether it did', () async {
      // Nothing answers yet: it did not open.
      expect(await shell.openAddress('https://example.com/a?b=1'), isFalse);
      messenger.setMockMethodCallHandler(phoneChannel, (call) async {
        calls.add(call);
        return call.method == 'openAddress';
      });
      calls.clear();
      expect(await shell.openAddress('https://example.com/a?b=1'), isTrue);
      expect(calls.single.method, 'openAddress');
      expect(calls.single.arguments, {'address': 'https://example.com/a?b=1'});
      messenger.setMockMethodCallHandler(phoneChannel, (call) async {
        throw PlatformException(code: 'no');
      });
      expect(await shell.openAddress('https://example.com/'), isFalse);
    });

    test('the small picture of a film is made by the phone\'s own part; a '
        'phone that makes none, or does not know how, gives none', () async {
      expect(await shell.smallPicture('/x/a.mp4', 160), isNull);
      messenger.setMockMethodCallHandler(phoneChannel, (call) async {
        calls.add(call);
        return Uint8List.fromList([1, 2, 3]);
      });
      calls.clear();
      expect(await shell.smallPicture('/x/a.mp4', 160), [1, 2, 3]);
      expect(calls.single.method, 'smallPicture');
      expect(calls.single.arguments, {'path': '/x/a.mp4', 'side': 160});
      messenger.setMockMethodCallHandler(phoneChannel, (call) async {
        throw PlatformException(code: 'no');
      });
      expect(await shell.smallPicture('/x/a.mp4', 160), isNull);
      messenger.setMockMethodCallHandler(phoneChannel, null);
      expect(await shell.smallPicture('/x/a.mp4', 160), isNull);
    });

    test('files that arrive still open no file manager on the phone', () async {
      calls.clear();
      await shell.showInFinder('/storage/emulated/0/Download', ['a.pdf']);
      expect(calls, isEmpty);
    });

    test('deviceName asks the phone', () async {
      expect(await shell.deviceName(), 'Xiaomi 11T Pro');
    });

    test('a document readable by its path is sent from there', () async {
      final real = File('${tmp.path}/Download/a.pdf')
        ..createSync(recursive: true)
        ..writeAsStringSync('pdf');
      picked = [
        {
          'uri': 'content://x/1',
          'authority': 'com.android.providers.media.documents',
          'docId': 'document:1',
          'data': real.path,
          'name': 'a.pdf',
        },
      ];
      final files = await shell.chooseFiles(en);
      expect(files.single.file.path, real.path);
      expect(files.single.temporary, isFalse);
      expect(calls.map((c) => c.method), ['pickFiles']);
    });

    test('an Android phone has a card for a folder and one for photos and '
        'videos', () {
      expect(shell.sendsFolders, isTrue);
      expect(shell.sendsMedia, isTrue);
    });

    test('an Android phone lists no recent files: it would need access to '
        'all files, which the app does not ask for', () async {
      expect(shell.listsRecent, isFalse);
      calls.clear();
      expect((await shell.recentFiles('/in')).files, isEmpty);
      expect(calls, isEmpty);
    });

    test('photos and videos come from the phone\'s photo picker, and are '
        'sent as picked files are: from their path, or as a copy', () async {
      final real = File('${tmp.path}/DCIM/a.jpg')
        ..createSync(recursive: true)
        ..writeAsStringSync('jpg');
      picked = [
        {
          'uri': 'content://media/picker/0/1',
          'authority': 'media',
          'docId': '',
          'data': real.path,
          'name': 'a.jpg',
        },
        {
          'uri': 'content://media/picker/0/2',
          'authority': 'media',
          'docId': '',
          'data': null,
          'name': 'film.mp4',
        },
      ];
      final files = await shell.chooseMediaToSend(en);
      expect(calls.first.method, 'pickMedia');
      expect(calls.where((c) => c.method == 'pickFiles'), isEmpty);
      expect(files, hasLength(2));
      expect(files[0].file.path, real.path);
      expect(files[0].temporary, isFalse);
      expect(files[1].file.path, endsWith('film.mp4'));
      expect(files[1].temporary, isTrue);
    });

    test('a copy has the day the phone said of what was picked, and none '
        'when the phone said none; a file sent from its own path is asked '
        'itself', () async {
      final real = File('${tmp.path}/DCIM/a.jpg')
        ..createSync(recursive: true)
        ..writeAsStringSync('jpg');
      final taken = DateTime(2026, 12, 9, 14, 30);
      picked = [
        {
          'uri': 'content://media/picker/0/1',
          'authority': 'media',
          'docId': '',
          'data': real.path,
          'name': 'a.jpg',
          'modified': taken.millisecondsSinceEpoch,
        },
        {
          'uri': 'content://media/picker/0/2',
          'authority': 'media',
          'docId': '',
          'data': null,
          'name': 'film.mp4',
          'modified': taken.millisecondsSinceEpoch,
        },
        {
          'uri': 'content://cloud/3',
          'authority': 'cloud',
          'docId': '',
          'data': null,
          'name': 'notes.pdf',
        },
        {
          'uri': 'content://cloud/4',
          'authority': 'cloud',
          'docId': '',
          'data': null,
          'name': 'zero.pdf',
          'modified': 0,
        },
      ];
      final files = await shell.chooseMediaToSend(en);
      expect(files, hasLength(4));
      expect(files[0].temporary, isFalse);
      expect(files[0].modified, isNull);
      expect(files[1].temporary, isTrue);
      expect(files[1].modified, taken);
      expect(files[2].temporary, isTrue);
      expect(files[2].modified, isNull);
      expect(files[3].modified, isNull);
    });

    test('a photo picker that fails or is left gives nothing', () async {
      picked = [];
      expect(await shell.chooseMediaToSend(en), isEmpty);
      messenger.setMockMethodCallHandler(phoneChannel, (call) async {
        throw PlatformException(code: 'pick');
      });
      expect(await shell.chooseMediaToSend(en), isEmpty);
    });

    test('a document that can\'t be read by path is copied and marked '
        'temporary', () async {
      picked = [
        {
          'uri': 'content://drive/doc/7',
          'authority': 'com.google.android.apps.docs.storage',
          'docId': 'acc=1;doc=7',
          'data': null,
          'name': 'Report.docx',
        },
        {
          'uri': 'content://media/9',
          'authority': 'com.android.providers.media.documents',
          'docId': 'image:9',
          'data': '${tmp.path}/gone/missing.jpg',
          'name': 'missing.jpg',
        },
      ];
      final files = await shell.chooseFiles(en);
      expect(files, hasLength(2));
      expect(files.every((f) => f.temporary), isTrue);
      expect(files[0].file.path, endsWith('/Report.docx'));
      expect(files[0].file.readAsStringSync(), 'copied');
      final copies = calls.where((c) => c.method == 'copyToCache').toList();
      expect(copies.map((c) => (c.arguments as Map)['uri']), [
        'content://drive/doc/7',
        'content://media/9',
      ]);
    });

    group('canReceiveInto', () {
      late Directory tmp;
      setUp(() => tmp = Directory.systemTemp.createTempSync('receive-into'));
      tearDown(() => tmp.deleteSync(recursive: true));

      test('a folder that takes a file → yes, and nothing is left in it', () {
        expect(canReceiveInto(tmp.path), isTrue);
        expect(tmp.listSync(), isEmpty);
      });

      test('a folder that is not there yet is made, as the first file '
          'that arrives would make it', () {
        final folder = Directory('${tmp.path}/Download/File Syncer');
        expect(canReceiveInto(folder.path), isTrue);
        expect(folder.existsSync(), isTrue);
        expect(folder.listSync(), isEmpty);
      });

      test('a folder that cannot be made → no', () {
        File('${tmp.path}/in-the-way').writeAsStringSync('x');
        expect(canReceiveInto('${tmp.path}/in-the-way/sub'), isFalse);
      });
    });

    group('chooseFolder', () {
      Object? answer;
      setUp(() {
        answer = null;
        messenger.setMockMethodCallHandler(phoneChannel, (call) async {
          calls.add(call);
          return call.method == 'pickFolder' ? answer : null;
        });
      });

      test('opens the system\'s chooser at the folder in force and returns '
          'the picked folder\'s path', () async {
        answer = {
          'authority': 'com.android.externalstorage.documents',
          'docId': 'primary:Documents/Received',
        };
        expect(
          await shell.chooseFolder(kPhoneFolder, en),
          '/storage/emulated/0/Documents/Received',
        );
        expect(calls.single.method, 'pickFolder');
        // Files are saved there by the folder's path: the phone need not
        // keep any leave to read it.
        expect(calls.single.arguments, {
          'docId': 'primary:Download/File Syncer',
          'read': false,
        });
        // Whether files can be saved there was tried.
        expect(probed, ['/storage/emulated/0/Documents/Received']);
      });

      testWidgets('a folder the phone lets the app save nothing into → '
          'nothing, and a sheet says where it can save', (tester) async {
        await pump(tester);
        savable = false;
        answer = {
          'authority': 'com.android.externalstorage.documents',
          'docId': 'primary:Pictures/Received',
        };
        final chosen = shell.chooseFolder(kPhoneFolder, en);
        await tester.pumpAndSettle();
        expect(find.text(en.folderUnusableTitle), findsOneWidget);
        expect(find.text(en.folderNotSavableText), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        expect(await chosen, isNull);
        expect(probed, ['/storage/emulated/0/Pictures/Received']);
      });

      test('a chooser the phone does not have → nothing', () async {
        messenger.setMockMethodCallHandler(phoneChannel, (call) async {
          throw PlatformException(code: 'no');
        });
        expect(await shell.chooseFolder(kPhoneFolder, en), isNull);
        messenger.setMockMethodCallHandler(phoneChannel, null);
        expect(await shell.chooseFolder(kPhoneFolder, en), isNull);
      });

      test('a chooser left without a choice → nothing', () async {
        expect(await shell.chooseFolder(kPhoneFolder, en), isNull);
      });

      testWidgets('a folder without a path on the phone → nothing, and a '
          'sheet says why', (tester) async {
        await pump(tester);
        answer = {
          'authority': 'com.google.android.apps.docs.storage',
          'docId': 'acc=1;doc=2',
        };
        final chosen = shell.chooseFolder(kPhoneFolder, en);
        await tester.pumpAndSettle();
        expect(find.text(en.folderUnusableTitle), findsOneWidget);
        expect(find.text(en.folderNotSavableText), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        expect(await chosen, isNull);
        expect(find.text(en.folderUnusableTitle), findsNothing);
        expect(find.text('home'), findsOneWidget);
        // It has no path: nothing was tried.
        expect(probed, isEmpty);
      });
    });

    testWidgets('the question says where the files would go', (tester) async {
      await pump(tester);
      shell.ask(
        const Incoming(
          from: 'Mac',
          count: 3,
          bytes: 4200000,
          folder: '/storage/emulated/0/Documents/Received',
        ),
        en,
      );
      await tester.pumpAndSettle();
      expect(find.text('Save to Documents/Received'), findsOneWidget);
      expect(find.textContaining('Download/File Syncer'), findsNothing);
    });

    test('a cancelled picker → no files', () async {
      picked = [];
      expect(await shell.chooseFiles(en), isEmpty);
    });

    test('a document that can\'t be copied either is left out', () async {
      messenger.setMockMethodCallHandler(phoneChannel, (call) async {
        if (call.method == 'pickFiles') {
          return [
            {
              'uri': 'content://x/1',
              'authority': 'x',
              'docId': 'y',
              'name': 'a',
            },
          ];
        }
        throw PlatformException(code: 'copy', message: 'no access');
      });
      expect(await shell.chooseFiles(en), isEmpty);
    });

    testWidgets('ask shows the question with Decline and Save; Save → true', (
      tester,
    ) async {
      await pump(tester);
      final answer = shell.ask(three, en);
      await tester.pumpAndSettle();
      expect(find.text('Save incoming files?'), findsOneWidget);
      expect(find.text('Mac'), findsOneWidget);
      expect(find.text('3 files'), findsOneWidget);
      expect(find.text('4.2 MB'), findsOneWidget);
      expect(find.text('Save to Download/File Syncer'), findsOneWidget);
      expect(find.text('Decline'), findsOneWidget);
      // A page of its own, with its buttons at the foot.
      expect(find.byType(OfferPage), findsOneWidget);
      await tester.pump(kPopupSettle);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);
      expect(find.text('Decline'), findsNothing);
    });

    testWidgets('the question and the text box use the language given', (
      tester,
    ) async {
      await pump(tester);
      final answer = shell.ask(one, ru);
      await tester.pumpAndSettle();
      expect(find.text('Отклонить'), findsOneWidget);
      await tester.pump(kPopupSettle);
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);

      final clicked = shell.shownText(from: 'Mac', text: 'zdravo', s: sr);
      await tester.pumpAndSettle();
      expect(find.text('Primljen tekst'), findsOneWidget);
      expect(find.text('Šalje'), findsOneWidget);
      expect(find.text('Mac'), findsOneWidget);
      expect(find.text('Sačuvaj kao fajl'), findsOneWidget);
      await tester.tap(find.text('Kopiraj'));
      await tester.pumpAndSettle();
      expect(find.text('Kopirano'), findsOneWidget);
      await tester.tap(find.text('Zatvori'));
      await tester.pumpAndSettle();
      expect(await clicked, [TextAction.copy, TextAction.close]);
    });

    testWidgets('Decline → false', (tester) async {
      await pump(tester);
      final answer = shell.ask(one, en);
      await tester.pumpAndSettle();
      await tester.pump(kPopupSettle);
      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      expect(await answer, isFalse);
    });

    testWidgets('closeAsk closes the question → false; and does nothing '
        'when none is open', (tester) async {
      await pump(tester);
      await shell.closeAsk();
      final answer = shell.ask(one, en);
      await tester.pumpAndSettle();
      await shell.closeAsk();
      await tester.pumpAndSettle();
      expect(await answer, isFalse);
      expect(find.text('Decline'), findsNothing);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('the question can\'t be dismissed by a tap outside or a '
        'pull; Back declines', (tester) async {
      await pump(tester);
      var answered = false;
      final answer = shell.ask(one, en)..then((_) => answered = true);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Decline'), findsOneWidget);
      // Nor by pulling it down.
      await tester.drag(
        find.text('Save incoming files?'),
        const Offset(0, 500),
      );
      await tester.pumpAndSettle();
      expect(find.text('Decline'), findsOneWidget);
      expect(answered, isFalse);
      await tester.pump(kPopupSettle);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(answered, isTrue);
      expect(await answer, isFalse);
      expect(find.text('Decline'), findsNothing);
    });

    testWidgets('showText shows the text with its sender; each button '
        'answers', (tester) async {
      await pump(tester);
      for (final (label, action) in [
        ('Copy', TextAction.copy),
        ('Save as file', TextAction.save),
        ('Close', TextAction.close),
      ]) {
        final clicked = shell.shownText(
          from: 'Mac',
          text: 'Buy milk\nand eggs',
          s: en,
        );
        await tester.pumpAndSettle();
        expect(find.text('Received text'), findsOneWidget);
        expect(find.text('Mac'), findsOneWidget);
        expect(find.text('Buy milk\nand eggs'), findsOneWidget);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        // Copy and Save as file leave the page open.
        if (action != TextAction.close) {
          expect(find.text('Received text'), findsOneWidget);
          await tester.tap(find.text('Close'));
          await tester.pumpAndSettle();
        }
        expect(await clicked, [
          if (action != TextAction.close) action,
          TextAction.close,
        ]);
        expect(find.text('Received text'), findsNothing);
      }
    });

    testWidgets('a very long text still fits the screen', (tester) async {
      await pump(tester);
      shell.shownText(
        from: 'Mac',
        text: '${'line\n' * 2000}https://example.com/${'a' * 300}',
        s: ru,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // The page scrolls as a whole: the buttons can be scrolled to.
      await tester.ensureVisible(find.text('Закрыть'));
      await tester.pumpAndSettle();
      expect(find.text('Закрыть').hitTestable(), findsOneWidget);
      expect(find.text('Копировать').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Закрыть'));
      await tester.pumpAndSettle();
    });

    for (final lang in Lang.values) {
      testWidgets('a 30-letter name on a narrow phone, in "${lang.code}": the '
          'question and the text fit, upright and sideways', (tester) async {
        final s = stringsOf(lang);
        addTearDown(tester.view.reset);
        tester.view.devicePixelRatio = 1;
        for (final size in const [Size(320, 640), Size(760, 360)]) {
          tester.view.physicalSize = size;
          await pump(tester);
          shell.ask(
            Incoming(
              from: 'W' * 30,
              count: 112,
              bytes: 987654321,
              folder: '/storage/emulated/0/Documents/${'Long folder ' * 6}',
            ),
            s,
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$size, question');
          await shell.closeAsk();
          await tester.pumpAndSettle();
          shell.shownText(from: 'W' * 30, text: 'x', s: s);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$size, text');
          await tester.ensureVisible(find.text(s.close));
          await tester.tap(find.text(s.close));
          await tester.pumpAndSettle();
        }
      });
    }

    testWidgets('a question that comes while another sheet is open shows on '
        'top of it; its answer comes once and the other sheet stays', (
      tester,
    ) async {
      await pump(tester);
      showPanel<void>(
        navigator.currentContext!,
        builder: (_) => const Panel(
          title: 'Device name',
          cancelLabel: 'Cancel',
          child: Text('the other sheet'),
        ),
      );
      await tester.pumpAndSettle();
      var answers = 0;
      final answer = shell.ask(one, en);
      answer.then((_) => answers++);
      await tester.pumpAndSettle();
      expect(find.text('Save incoming files?').hitTestable(), findsOneWidget);
      await tester.pump(kPopupSettle);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);
      expect(answers, 1);
      expect(find.text('Save incoming files?'), findsNothing);
      expect(find.text('the other sheet').hitTestable(), findsOneWidget);
    });

    testWidgets('a question withdrawn while a received text lies over it '
        'goes, and the text stays to be dealt with', (tester) async {
      await pump(tester);
      final answer = shell.ask(one, en);
      await tester.pumpAndSettle();
      final clicked = shell.shownText(from: 'Mac', text: 'hello', s: en);
      await tester.pumpAndSettle();
      await shell.closeAsk();
      await tester.pumpAndSettle();
      expect(await answer, isFalse);
      expect(find.text('Save incoming files?'), findsNothing);
      expect(find.text('hello'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(await clicked, [TextAction.close]);
      expect(find.text('home'), findsOneWidget);
    });

    test('copyText hands the text to the phone\'s own part, which can copy '
        'while the app has no screen', () async {
      await shell.copyText('Buy milk');
      expect(told().single.method, 'copy');
      expect(told().single.arguments, {'text': 'Buy milk'});
    });

    test('a phone that could not copy says so: the text must not be taken '
        'for copied', () async {
      messenger.setMockMethodCallHandler(phoneChannel, (call) async {
        throw PlatformException(code: 'copy', message: 'too big');
      });
      await expectLater(
        shell.copyText('Buy milk'),
        throwsA(isA<PlatformException>()),
      );
    });

    group('what a notification shows of a text', () {
      test('a short text whole, without the space around it', () {
        expect(noticeText('  Buy milk\n'), 'Buy milk');
      });

      test('a text of several lines keeps its lines', () {
        expect(noticeText('one\ntwo'), 'one\ntwo');
      });

      test('a long text its beginning, with a sign that there is more', () {
        final long = 'a' * 1000;
        final shown = noticeText(long);
        expect(shown, '${'a' * kNoticeTextLength}…');
      });

      test('a text of exactly the length is not marked as cut', () {
        final exact = 'b' * kNoticeTextLength;
        expect(noticeText(exact), exact);
      });

      test('a sign made of several parts is never cut in two', () {
        // A family of four is one sign of seven parts.
        const family = '👨‍👩‍👧‍👦';
        final shown = noticeText(family * (kNoticeTextLength + 5));
        expect(shown, '${family * kNoticeTextLength}…');
      });

      test('a text of nothing but space shows nothing', () {
        expect(noticeText(' \n\t '), '');
      });
    });

    test('what arrived is handed to the phone\'s gallery and file '
        'apps', () async {
      expect(
        await shell.notify(
          title: '2 files received from Mac',
          body: 'in File Syncer',
          folder: '/storage/emulated/0/Download/File Syncer',
          names: ['a.jpg', 'b c.pdf'],
        ),
        isTrue,
      );
      expect(calls.single.method, 'scanFiles');
      expect(calls.single.arguments, {
        'paths': [
          '/storage/emulated/0/Download/File Syncer/a.jpg',
          '/storage/emulated/0/Download/File Syncer/b c.pdf',
        ],
      });
    });

    test('…and a phone that can\'t do that still counts it as told', () async {
      messenger.setMockMethodCallHandler(phoneChannel, (call) async {
        throw PlatformException(code: 'scan');
      });
      expect(
        await shell.notify(title: 't', body: 'b', folder: '/f', names: ['a']),
        isTrue,
      );
    });

    test('what a phone has no use for: nothing to show in Finder', () async {
      await shell.showInFinder('/f', ['a']);
      expect(calls, isEmpty);
    });

    group('in the background', () {
      test('setBackground hands the phone the switch and the words of its '
          'permanent notification', () async {
        await shell.setBackground(true, ru);
        expect(calls.single.method, 'background');
        expect(calls.single.arguments, {
          'on': true,
          'text': ru.listeningText,
          'listening': ru.channelListening,
          'events': ru.channelEvents,
        });
        await shell.setBackground(false, en);
        expect((calls.last.arguments as Map)['on'], isFalse);
      });

      test('a phone that can\'t do it doesn\'t stop the app', () async {
        messenger.setMockMethodCallHandler(phoneChannel, (call) async {
          throw PlatformException(code: 'service');
        });
        await shell.setBackground(true, en);
      });

      test('files shared by link keep it running, with words of their own '
          'in the permanent notification', () async {
        await shell.keepSharing(true, ru);
        expect(calls.single.method, 'sharing');
        expect(calls.single.arguments, {'on': true, 'text': ru.linkNotice});
        await shell.keepSharing(false, en);
        expect((calls.last.arguments as Map)['on'], isFalse);
      });

      test('a text goes to the phone\'s own share sheet', () async {
        expect(shell.sharesText, isTrue);
        await shell.shareText('http://192.168.1.20:8766/#key');
        expect(calls.single.method, 'shareText');
        expect(calls.single.arguments, {
          'text': 'http://192.168.1.20:8766/#key',
        });
        messenger.setMockMethodCallHandler(phoneChannel, (call) async {
          throw PlatformException(code: 'no');
        });
        await shell.shareText('x');
      });

      test('notifications are asked about only when it receives in the '
          'background', () async {
        expect(await shell.allowNotifications(), isTrue);
        expect(asked, 0);
        await shell.setBackground(true, en);
        noticesAllowed = false;
        expect(await shell.allowNotifications(), isFalse);
        expect(asked, 1);
        await shell.setBackground(false, en);
        expect(await shell.allowNotifications(), isTrue);
        expect(asked, 1);
      });

      test('once notifications are allowed the permanent one is put up '
          'again: the first try came before the user said yes', () async {
        await shell.setBackground(true, sr);
        calls.clear();
        expect(await shell.allowNotifications(), isTrue);
        expect(calls.single.method, 'background');
        expect((calls.single.arguments as Map)['text'], sr.listeningText);

        calls.clear();
        noticesAllowed = false;
        await shell.allowNotifications();
        expect(calls, isEmpty);
      });

      testWidgets('a question that comes while the app is on screen needs '
          'no notification', (tester) async {
        await pump(tester);
        final answer = shell.ask(one, en);
        await tester.pumpAndSettle();
        expect(told(), isEmpty);
        await tester.pump(kPopupSettle);
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(await answer, isTrue);
      });

      testWidgets('one that comes while it isn\'t is also a notification '
          'with the two buttons; Save there answers it and the '
          'notification goes', (tester) async {
        await pump(tester);
        onScreen = false;
        final answer = shell.ask(one, sr);
        await tester.pumpAndSettle();
        expect(told().single.method, 'notice');
        expect(told().single.arguments, {
          'id': 'ask',
          'title': 'Mac želi da pošalje 1 fajl (0,1 MB)',
          'text': '',
          'save': sr.save,
          'decline': sr.decline,
        });
        await tapNotice(true);
        await tester.pumpAndSettle();
        expect(await answer, isTrue);
        expect(find.text(sr.decline), findsNothing);
        expect(told().last.method, 'cancelNotice');
        expect(told().last.arguments, {'id': 'ask'});
      });

      testWidgets('what Android says about an update it was handed '
          'reaches whoever listens: the user said no there, or it could '
          'not be installed', (tester) async {
        await pump(tester);
        Future<void> ended(Object? aborted) => messenger.handlePlatformMessage(
          phoneChannel.name,
          phoneChannel.codec.encodeMethodCall(
            MethodCall('updateEnded', aborted),
          ),
          (_) {},
        );
        // Nobody listens: nothing happens.
        await ended(true);
        final heard = <bool>[];
        shell.onUpdateEnded = ({required aborted}) => heard.add(aborted);
        await ended(true);
        await ended(false);
        await ended(null);
        expect(heard, [true, false, false]);
      });

      testWidgets('Decline there → false', (tester) async {
        await pump(tester);
        onScreen = false;
        final answer = shell.ask(one, en);
        await tester.pumpAndSettle();
        await tapNotice(false);
        await tester.pumpAndSettle();
        expect(await answer, isFalse);
      });

      testWidgets('a question that is withdrawn takes its notification '
          'with it', (tester) async {
        await pump(tester);
        onScreen = false;
        final answer = shell.ask(one, en);
        await tester.pumpAndSettle();
        await shell.closeAsk();
        await tester.pumpAndSettle();
        expect(await answer, isFalse);
        expect(told().last.method, 'cancelNotice');
      });

      testWidgets('a tap on a notification with no question open does '
          'nothing', (tester) async {
        await pump(tester);
        await tapNotice(true);
        await tester.pumpAndSettle();
        expect(told(), isEmpty);
      });

      testWidgets('a text that comes while the app isn\'t on screen is '
          'announced with its beginning and a Copy button, and with what a '
          'locked screen says in place of the words; the notification goes '
          'when the text was dealt with', (tester) async {
        await pump(tester);
        onScreen = false;
        final clicked = shell.shownText(
          from: 'Mac',
          text: 'https://example.com/a/link',
          s: sr,
        );
        await tester.pumpAndSettle();
        expect(told().single.method, 'notice');
        expect(told().single.arguments, {
          'id': 'text',
          'title': 'Tekst od Mac',
          'text': 'https://example.com/a/link',
          'copy': sr.copy,
          'hidden': sr.tapToOpen,
        });
        await tester.tap(find.text(sr.close));
        await tester.pumpAndSettle();
        expect(await clicked, [TextAction.close]);
        expect(told().last.arguments, {'id': 'text'});
      });

      testWidgets('a long text is announced by its beginning; the box in '
          'the app has all of it', (tester) async {
        await pump(tester);
        onScreen = false;
        final long = 'word ' * 400;
        final clicked = shell.shownText(from: 'Mac', text: long, s: en);
        await tester.pumpAndSettle();
        final shown = (told().single.arguments as Map)['text'] as String;
        expect(shown, noticeText(long));
        expect(shown.length, lessThan(long.length));
        await tester.ensureVisible(find.text('Close'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        await clicked;
      });

      testWidgets('Copy in the notification answers the text with Copy and '
          'closes its box, without the app being opened; the notification '
          'goes', (tester) async {
        await pump(tester);
        onScreen = false;
        final clicked = answers(
          shell.shownText(from: 'Mac', text: 'Buy milk', s: en),
        );
        await tester.pumpAndSettle();
        expect(find.text('Buy milk'), findsOneWidget);
        await tapCopy();
        await tester.pumpAndSettle();
        expect(clicked, [TextAction.copy, TextAction.close]);
        expect(find.text('Buy milk'), findsNothing);
        expect(told().last.method, 'cancelNotice');
        expect(told().last.arguments, {'id': 'text'});
      });

      testWidgets('Copy there with a question lying over the text answers '
          'the text and leaves the question', (tester) async {
        await pump(tester);
        onScreen = false;
        final clicked = answers(
          shell.shownText(from: 'Mac', text: 'Buy milk', s: en),
        );
        await tester.pumpAndSettle();
        final answer = shell.ask(one, en);
        await tester.pumpAndSettle();
        await tapCopy();
        await tester.pumpAndSettle();
        expect(clicked, [TextAction.copy, TextAction.close]);
        expect(find.text(en.decline), findsOneWidget);
        await shell.closeAsk();
        await tester.pumpAndSettle();
        expect(await answer, isFalse);
      });

      testWidgets('a tap on Copy with no text open does nothing', (
        tester,
      ) async {
        await pump(tester);
        await tapCopy();
        await tester.pumpAndSettle();
        expect(told(), isEmpty);
      });

      testWidgets('a late tap on Copy, after the text was closed in the '
          'app, does nothing; the next text is answered by its own tap', (
        tester,
      ) async {
        await pump(tester);
        onScreen = false;
        final first = answers(shell.shownText(from: 'Mac', text: 'one', s: en));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        expect(first, [TextAction.close]);
        await tapCopy();
        await tester.pumpAndSettle();
        expect(first, [TextAction.close]);
        expect(tester.takeException(), isNull);
        final second = answers(
          shell.shownText(from: 'Mac', text: 'two', s: en),
        );
        await tester.pumpAndSettle();
        await tapCopy();
        await tester.pumpAndSettle();
        expect(second, [TextAction.copy, TextAction.close]);
        expect(find.text('two'), findsNothing);
      });

      testWidgets('a newer text is announced at once, in the older one\'s '
          'place; its Copy copies the newer one, and then the older one is '
          'announced again: it still waits', (tester) async {
        await pump(tester);
        onScreen = false;
        String words() => (told().last.arguments as Map)['text'] as String;
        final first = answers(shell.shownText(from: 'Mac', text: 'one', s: en));
        await tester.pumpAndSettle();
        final second = answers(
          shell.shownText(from: 'Mac', text: 'two', s: en),
        );
        await tester.pumpAndSettle();
        expect([for (final call in told()) call.method], ['notice', 'notice']);
        expect(words(), 'two');
        await tapCopy();
        await tester.pumpAndSettle();
        expect(second, [TextAction.copy, TextAction.close]);
        expect(first, isEmpty);
        expect(told().last.method, 'notice');
        expect(words(), 'one');
        await tapCopy();
        await tester.pumpAndSettle();
        expect(first, [TextAction.copy, TextAction.close]);
        expect(told().last.method, 'cancelNotice');
      });

      testWidgets('an older text that goes leaves the notification of the '
          'newer one', (tester) async {
        await pump(tester);
        onScreen = false;
        final gone = Completer<void>();
        final first = shell.shownText(
          from: 'Mac',
          text: 'one',
          s: en,
          gone: gone.future,
        );
        await tester.pumpAndSettle();
        unawaited(shell.shownText(from: 'Mac', text: 'two', s: en));
        await tester.pumpAndSettle();
        gone.complete();
        await tester.pumpAndSettle();
        await first;
        expect([for (final call in told()) call.method], ['notice', 'notice']);
      });

      testWidgets('a newer text that comes while the app is on screen takes '
          'the older one\'s notification away: its Copy would copy the '
          'newer one', (tester) async {
        await pump(tester);
        onScreen = false;
        unawaited(shell.shownText(from: 'Mac', text: 'one', s: en));
        await tester.pumpAndSettle();
        onScreen = true;
        unawaited(shell.shownText(from: 'Mac', text: 'two', s: en));
        await tester.pumpAndSettle();
        expect(told().last.method, 'cancelNotice');
        expect(told().last.arguments, {'id': 'text'});
      });

      testWidgets('a text that comes while it is on screen: no '
          'notification', (tester) async {
        await pump(tester);
        final clicked = shell.shownText(from: 'Mac', text: 't', s: en);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        await clicked;
        expect(told(), isEmpty);
      });

      test('files that arrive while the app isn\'t on screen are '
          'announced', () async {
        onScreen = false;
        await shell.notify(
          title: '2 files received from Mac',
          body: 'in File Syncer',
          folder: '/f',
          names: ['a.jpg', 'b.pdf'],
        );
        expect(told().single.method, 'notice');
        expect(told().single.arguments, {
          'id': 'received',
          'title': '2 files received from Mac',
          'text': 'in File Syncer',
        });
      });

      test('…and not while it is: the status line says it', () async {
        await shell.notify(title: 't', body: 'b', folder: '/f', names: ['a']);
        expect(told(), isEmpty);
      });
    });
  });

  group('what another app shared with the phone', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late Directory tmp;
    late List<MethodCall> calls;
    late GlobalKey<NavigatorState> navigator;
    late PhoneShell shell;
    late List<bool> busy;

    /// What the phone holds for the app to take; taken once.
    Map<String, Object?>? waiting;

    /// The uris whose copy fails, and the one whose copy waits.
    late Set<String> unreadable;
    String? slow;
    late Completer<void> slowDone;

    List<String> methods() => [for (final call in calls) call.method];

    Map<String, Object?> item(
      String name, {
      String? data,
      int? modified,
      String authority = 'com.example.gallery',
    }) => {
      'uri': 'content://$authority/$name',
      'authority': authority,
      'docId': '',
      'data': data,
      'name': name,
      'modified': modified,
    };

    /// A file in the phone's storage, as the test has it.
    String stored(String name) =>
        (File('${tmp.path}/storage/$name')
              ..createSync(recursive: true)
              ..writeAsStringSync('stored'))
            .path;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('phone_shared_test');
      calls = [];
      busy = [];
      waiting = null;
      unreadable = {};
      slow = null;
      slowDone = Completer<void>();
      navigator = GlobalKey<NavigatorState>();
      shell = PhoneShell(
        navigator,
        onScreen: () => true,
        busy: busy.add,
        storage: '${tmp.path}/storage/',
      );
      var copies = 0;
      messenger.setMockMethodCallHandler(phoneChannel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'takeShare':
            final taken = waiting;
            waiting = null;
            return taken;
          case 'copyToCache':
            final args = call.arguments as Map;
            final uri = args['uri'] as String;
            if (uri == slow) await slowDone.future;
            if (unreadable.contains(uri)) {
              throw PlatformException(code: 'copy', message: 'no access');
            }
            final copy = File('${tmp.path}/cache/${++copies}/${args['name']}')
              ..createSync(recursive: true)
              ..writeAsStringSync('copied');
            return copy.path;
        }
        return null;
      });
    });
    tearDown(() {
      messenger.setMockMethodCallHandler(phoneChannel, null);
      tmp.deleteSync(recursive: true);
    });

    Future<void> pump(WidgetTester tester) => tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        navigatorKey: navigator,
        home: const Scaffold(body: Text('home')),
      ),
    );

    test('nothing was shared: nothing', () async {
      expect(await shell.takeShared(en), isNull);
      expect(methods(), ['takeShare']);
    });

    test('a phone that does not answer: nothing', () async {
      messenger.setMockMethodCallHandler(phoneChannel, (call) async {
        throw PlatformException(code: 'no');
      });
      expect(await shell.takeShared(en), isNull);
      messenger.setMockMethodCallHandler(phoneChannel, null);
      expect(await shell.takeShared(en), isNull);
    });

    test(
      'the phone says that something was shared: the app hears it',
      () async {
        var heard = 0;
        shell.onShared = () => heard++;
        await messenger.handlePlatformMessage(
          phoneChannel.name,
          phoneChannel.codec.encodeMethodCall(const MethodCall('shared')),
          (_) {},
        );
        expect(heard, 1);
      },
    );

    test('a file that lies in the phone\'s storage and can be read is sent '
        'from where it is; what was shared is taken once', () async {
      final path = stored('DCIM/a.jpg');
      waiting = {
        'items': [item('a.jpg', data: path)],
      };
      final shared = (await shell.takeShared(en))!;
      expect(shared.text, isNull);
      expect(shared.files.single.file.path, path);
      expect(shared.files.single.temporary, isFalse);
      expect(methods(), ['takeShare']);
      expect(await shell.takeShared(en), isNull);
    });

    test('a file with no path, with a path that cannot be read, or with '
        'one outside the phone\'s storage is copied, under its name, with '
        'the day of what it was copied from', () async {
      final outside = File('${tmp.path}/private/settings.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('secret');
      final taken = DateTime(2026, 12, 1, 8).millisecondsSinceEpoch;
      waiting = {
        'items': [
          item('doc.pdf', modified: taken),
          item('gone.jpg', data: '${tmp.path}/storage/gone.jpg'),
          item('settings.json', data: outside.path),
          item('up.json', data: '${tmp.path}/storage/../private/settings.json'),
        ],
      };
      final files = (await shell.takeShared(en))!.files;
      expect(files, hasLength(4));
      expect(files.every((file) => file.temporary), isTrue);
      expect(
        files.every((file) => file.file.readAsStringSync() == 'copied'),
        isTrue,
      );
      expect(files[0].file.path, endsWith('/doc.pdf'));
      expect(files[0].modified, DateTime(2026, 12, 1, 8));
      expect(files[1].modified, isNull);
      final copies = calls.where((c) => c.method == 'copyToCache').toList();
      expect(
        (copies.first.arguments as Map)['uri'],
        'content://com.example.gallery/doc.pdf',
      );
      expect((copies.first.arguments as Map)['name'], 'doc.pdf');
    });

    testWidgets('what cannot be read is left out and said, with how many; '
        'the rest goes on', (tester) async {
      await pump(tester);
      unreadable = {'content://com.example.gallery/b.jpg'};
      waiting = {
        'items': [item('a.jpg'), item('b.jpg'), item('c.jpg')],
        'unreadable': 1,
      };
      Shared? shared;
      var done = false;
      unawaited(
        shell.takeShared(en).then((taken) {
          shared = taken;
          done = true;
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text("Couldn't read 2 files"), findsOneWidget);
      expect(find.text(en.sharedNotReadText), findsOneWidget);
      expect(done, isFalse);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(done, isTrue);
      expect(
        [for (final file in shared!.files) file.file.path.split('/').last],
        ['a.jpg', 'c.jpg'],
      );
    });

    testWidgets('with nothing readable it says so and gives nothing', (
      tester,
    ) async {
      await pump(tester);
      unreadable = {'content://com.example.gallery/a.jpg'};
      waiting = {
        'items': [item('a.jpg')],
        'text': 'a caption',
      };
      Shared? shared = const Shared.text('not yet');
      unawaited(shell.takeShared(en).then((taken) => shared = taken));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't read 1 file"), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(shared, isNull);
    });

    test('a text alone is a text; beside files it is dropped; an empty '
        'one is nothing', () async {
      waiting = {'items': <Object?>[], 'text': 'https://example.com/a'};
      final text = (await shell.takeShared(en))!;
      expect(text.text, 'https://example.com/a');
      expect(text.files, isEmpty);

      waiting = {
        'items': [item('a.jpg')],
        'text': 'a caption',
      };
      final files = (await shell.takeShared(en))!;
      expect(files.text, isNull);
      expect(files.files, hasLength(1));

      waiting = {'items': <Object?>[], 'text': '  \n'};
      expect(await shell.takeShared(en), isNull);
    });

    testWidgets('a copy that takes long has the page Preparing files, which '
        'goes when the copies are there; the phone stays awake for '
        'it', (tester) async {
      await pump(tester);
      // Made here, so that it is heard while the test's clock stands.
      slowDone = Completer<void>();
      slow = 'content://com.example.gallery/film.mp4';
      waiting = {
        'items': [item('film.mp4')],
      };
      final taking = shell.takeShared(en);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Preparing files'), findsNothing);
      await tester.pump(kPreparingAfter);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Preparing files'), findsOneWidget);
      expect(find.text('Getting your selection ready…'), findsOneWidget);
      expect(busy, [true]);
      slowDone.complete();
      await tester.pumpAndSettle();
      expect(find.text('Preparing files'), findsNothing);
      expect(find.text('home'), findsOneWidget);
      expect((await taking)!.files.single.temporary, isTrue);
      expect(busy, [true, false]);
    });

    testWidgets('copies that are made at once show no page', (tester) async {
      await pump(tester);
      waiting = {
        'items': [item('a.jpg'), item('b.jpg')],
      };
      final taking = shell.takeShared(en);
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(find.text('Preparing files'), findsNothing);
      expect((await taking)!.files, hasLength(2));
      expect(busy, isEmpty);
    });

    testWidgets('Cancel on that page gives the share up: the phone is told '
        'to stop, the copies already made are deleted, nothing is handed '
        'over and nothing is said', (tester) async {
      await pump(tester);
      // Made here, so that it is heard while the test's clock stands.
      slowDone = Completer<void>();
      slow = 'content://com.example.gallery/film.mp4';
      unreadable = {slow!};
      waiting = {
        'items': [item('a.jpg'), item('film.mp4'), item('c.jpg')],
      };
      final taking = shell.takeShared(en);
      await tester.pump(kPreparingAfter);
      await tester.pump(const Duration(milliseconds: 400));
      final first = File('${tmp.path}/cache/1/a.jpg');
      expect(first.existsSync(), isTrue);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      expect(methods(), contains('cancelCopy'));
      // The phone ends the copy it was making.
      slowDone.complete();
      await tester.pumpAndSettle();
      expect(await taking, isNull);
      expect(first.existsSync(), isFalse);
      expect(find.text('Preparing files'), findsNothing);
      expect(find.textContaining("Couldn't read"), findsNothing);
      // The third was never copied.
      expect(calls.where((c) => c.method == 'copyToCache'), hasLength(2));
    });

    test('a second share waits until the first is taken', () async {
      slow = 'content://com.example.gallery/a.jpg';
      waiting = {
        'items': [item('a.jpg')],
      };
      final first = shell.takeShared(en);
      await pumpEventQueue();
      final second = shell.takeShared(en);
      await pumpEventQueue();
      expect(methods().where((m) => m == 'takeShare'), hasLength(1));
      waiting = {'items': <Object?>[], 'text': 'later'};
      slowDone.complete();
      expect((await first)!.files, hasLength(1));
      expect((await second)!.text, 'later');
    });
  });
}
