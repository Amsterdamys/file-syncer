import 'package:screensync/src/l10n.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/phone_shell.dart';
import 'package:screensync/src/shell.dart';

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

  group('PhoneShell', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late Directory tmp;
    late List<MethodCall> calls;
    late List<Map<String, Object?>> picked;
    late GlobalKey<NavigatorState> navigator;
    late PhoneShell shell;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('phone_shell_test');
      calls = [];
      picked = [];
      navigator = GlobalKey<NavigatorState>();
      shell = PhoneShell(navigator);
      messenger.setMockMethodCallHandler(phoneChannel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'deviceName':
            return 'Xiaomi 11T Pro';
          case 'pickFiles':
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
        navigatorKey: navigator,
        home: const Scaffold(body: Text('home')),
      ),
    );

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
      final answer = shell.ask('Mac wants to send 3 files (4.2 MB)', en);
      await tester.pumpAndSettle();
      expect(find.text('Mac wants to send 3 files (4.2 MB)'), findsOneWidget);
      expect(find.text('Decline'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);
      expect(find.text('Decline'), findsNothing);
    });

    testWidgets('the question and the text box use the language given', (
      tester,
    ) async {
      await pump(tester);
      final answer = shell.ask('Mac хочет отправить 1 файл (0,1 МБ)', ru);
      await tester.pumpAndSettle();
      expect(find.text('Отклонить'), findsOneWidget);
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);

      final clicked = shell.showText(from: 'Mac', text: 'zdravo', s: sr);
      await tester.pumpAndSettle();
      expect(find.text('Tekst od Mac'), findsOneWidget);
      expect(find.text('Sačuvaj kao fajl'), findsOneWidget);
      expect(find.text('Zatvori'), findsOneWidget);
      await tester.tap(find.text('Kopiraj'));
      await tester.pumpAndSettle();
      expect(await clicked, TextAction.copy);
    });

    testWidgets('Decline → false', (tester) async {
      await pump(tester);
      final answer = shell.ask('Mac wants to send 1 file (0.1 MB)', en);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      expect(await answer, isFalse);
    });

    testWidgets('closeAsk closes the question → false; and does nothing '
        'when none is open', (tester) async {
      await pump(tester);
      await shell.closeAsk();
      final answer = shell.ask('Mac wants to send 1 file (0.1 MB)', en);
      await tester.pumpAndSettle();
      await shell.closeAsk();
      await tester.pumpAndSettle();
      expect(await answer, isFalse);
      expect(find.text('Decline'), findsNothing);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('the question can\'t be dismissed by tapping outside', (
      tester,
    ) async {
      await pump(tester);
      shell.ask('Mac wants to send 1 file (0.1 MB)', en);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Decline'), findsOneWidget);
      await shell.closeAsk();
      await tester.pumpAndSettle();
    });

    testWidgets('showText shows the text with its sender; each button '
        'answers', (tester) async {
      await pump(tester);
      for (final (label, action) in [
        ('Copy', TextAction.copy),
        ('Save as file', TextAction.save),
        ('Close', TextAction.close),
      ]) {
        final clicked = shell.showText(
          from: 'Mac',
          text: 'Buy milk\nand eggs',
          s: en,
        );
        await tester.pumpAndSettle();
        expect(find.text('Text from Mac'), findsOneWidget);
        expect(find.text('Buy milk\nand eggs'), findsOneWidget);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(await clicked, action);
        expect(find.text('Text from Mac'), findsNothing);
      }
    });

    testWidgets('a very long text still fits the screen', (tester) async {
      await pump(tester);
      shell.showText(from: 'Mac', text: 'line\n' * 2000, s: en);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Copy'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    });

    test('copyText puts the text on the clipboard', () async {
      final copied = <String>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await shell.copyText('Buy milk');
      expect(copied, ['Buy milk']);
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

    test('what a phone has no use for: no folder chooser, nothing to '
        'allow', () async {
      expect(await shell.chooseFolder('/x', en), isNull);
      expect(await shell.allowNotifications(), isTrue);
      await shell.showInFinder('/f', ['a']);
      expect(calls, isEmpty);
    });
  });
}
