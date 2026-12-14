import 'dart:io';

import 'package:screensync/src/l10n.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync_protocol/protocol.dart';

const three = Incoming(
  from: 'Phone',
  count: 3,
  bytes: 4200000,
  folder: '/Users/me/Documents/Received',
);

/// Six files the sender listed, the design's three first.
const six = Incoming(
  from: 'Pixel 8',
  count: 6,
  bytes: 61700000,
  folder: '/Users/me/Documents/File Syncer',
  files: [
    OfferFile('Itinerary.pdf', 2400000),
    OfferFile('Coast.jpg', 5800000),
    OfferFile('Harbour walk.mp4', 42000000),
    OfferFile('Boarding pass.png', 1300000),
    OfferFile('Notes.txt', 200000),
    OfferFile('Route.gpx', 10000000),
  ],
);

/// The first [count] files of [six], as the sender would list them.
Incoming firstOf(int count) {
  final files = six.files.take(count).toList();
  return Incoming(
    from: six.from,
    count: count,
    bytes: files.fold(0, (sum, file) => sum + file.bytes),
    folder: six.folder,
    files: files,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('screensync/shell');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  Object? answer;
  late ChannelShell shell;

  setUp(() {
    calls = [];
    answer = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return answer;
    });
    shell = ChannelShell(home: '/Users/me');
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'chooseFolder sends the current folder and returns the choice',
    () async {
      answer = '/Users/me/Pictures';
      expect(
        await shell.chooseFolder('/Users/me/Documents', en),
        '/Users/me/Pictures',
      );
      expect(calls.single.method, 'chooseFolder');
      expect(calls.single.arguments, {
        'current': '/Users/me/Documents',
        'prompt': 'Choose',
        'message': 'Choose where received files are saved',
      });
      answer = null;
      expect(await shell.chooseFolder('/x', en), isNull);
    },
  );

  test('showInFinder sends the folder and the names', () async {
    await shell.showInFinder('/f', ['a.jpg', 'b.jpg']);
    expect(calls.single.method, 'showInFinder');
    expect(calls.single.arguments, {
      'folder': '/f',
      'names': ['a.jpg', 'b.jpg'],
    });
  });

  test('ask sends the parts of the question; returns the answer', () async {
    answer = true;
    expect(await shell.ask(three, en), isTrue);
    expect(calls.single.method, 'ask');
    // A sender that did not list its files: the panel shows no files.
    expect(calls.single.arguments, {
      'title': 'Save incoming files?',
      'meta': '3 files · 4.2 MB',
      'fromTitle': 'From',
      'from': 'Phone',
      'filesTitle': 'Files',
      'files': <Object>[],
      'more': '',
      'saveToTitle': 'Save to',
      'folder': '~/Documents/Received',
      'save': 'Save',
      'decline': 'Decline',
    });
    answer = false;
    expect(await shell.ask(three, en), isFalse);
    answer = null;
    expect(await shell.ask(three, en), isFalse);
  });

  test('the question carries the files and the folder for the panel', () async {
    answer = true;
    await shell.ask(six, en);
    final args = calls.single.arguments as Map;
    expect(args['meta'], '6 files · 61.7 MB');
    expect(args['from'], 'Pixel 8');
    expect(args['files'], [
      {'name': 'Itinerary.pdf', 'size': '2.4 MB', 'kind': 'other'},
      {'name': 'Coast.jpg', 'size': '5.8 MB', 'kind': 'image'},
      {'name': 'Harbour walk.mp4', 'size': '42.0 MB', 'kind': 'video'},
      {'name': 'Boarding pass.png', 'size': '1.3 MB', 'kind': 'image'},
    ]);
    expect(args['more'], 'and 2 more');
    expect(args['folder'], '~/Documents/File Syncer');
  });

  test('up to four files are all listed; from five on, the rest are '
      'counted', () async {
    answer = true;
    for (final (count, listed, more) in [
      (1, 1, ''),
      (4, 4, ''),
      (5, 4, 'and 1 more'),
      (6, 4, 'and 2 more'),
    ]) {
      await shell.ask(firstOf(count), en);
      final args = calls.last.arguments as Map;
      expect(args['files'], hasLength(listed), reason: '$count files');
      expect(args['more'], more, reason: '$count files');
    }
  });

  test('a long name and the words of every language reach the panel '
      'whole', () async {
    const name = 'Office desktop by the window 2';
    expect(name.length, kMaxNameLength);
    const file =
        'Scanned contract with every page of the appendix, '
        'signed by both sides.pdf';
    const long = Incoming(
      from: name,
      count: 5,
      bytes: 5000000,
      folder: '/Users/me/Documents/Received from my phone and my tablet',
      files: [
        OfferFile(file, 1000000),
        OfferFile('a.jpg', 1000000),
        OfferFile('b.mov', 1000000),
        OfferFile('c', 1000000),
        OfferFile('d.txt', 1000000),
      ],
    );
    answer = true;
    for (final (s, words) in [
      (
        en,
        {
          'title': 'Save incoming files?',
          'meta': '5 files · 5.0 MB',
          'fromTitle': 'From',
          'filesTitle': 'Files',
          'more': 'and 1 more',
          'saveToTitle': 'Save to',
          'save': 'Save',
          'decline': 'Decline',
          'size': '1.0 MB',
        },
      ),
      (
        ru,
        {
          'title': 'Сохранить файлы?',
          'meta': '5 файлов · 5,0 МБ',
          'fromTitle': 'Отправитель',
          'filesTitle': 'Файлы',
          'more': 'и ещё 1',
          'saveToTitle': 'Папка сохранения',
          'save': 'Сохранить',
          'decline': 'Отклонить',
          'size': '1,0 МБ',
        },
      ),
      (
        sr,
        {
          'title': 'Sačuvati primljene fajlove?',
          'meta': '5 fajlova · 5,0 MB',
          'fromTitle': 'Šalje',
          'filesTitle': 'Fajlovi',
          'more': 'i još 1',
          'saveToTitle': 'Sačuvaj u',
          'save': 'Sačuvaj',
          'decline': 'Odbij',
          'size': '1,0 MB',
        },
      ),
    ]) {
      await shell.ask(long, s);
      final args = calls.last.arguments as Map;
      final reason = '${s.lang}';
      for (final key in [
        'title',
        'meta',
        'fromTitle',
        'filesTitle',
        'more',
        'saveToTitle',
        'save',
        'decline',
      ]) {
        expect(args[key], words[key], reason: '$reason $key');
      }
      expect(args['from'], name, reason: reason);
      expect(
        args['folder'],
        '~/Documents/Received from my phone and my tablet',
        reason: reason,
      );
      expect(args['files'], [
        {'name': file, 'size': words['size'], 'kind': 'other'},
        {'name': 'a.jpg', 'size': words['size'], 'kind': 'image'},
        {'name': 'b.mov', 'size': words['size'], 'kind': 'video'},
        {'name': 'c', 'size': words['size'], 'kind': 'other'},
      ], reason: reason);
    }
  });

  test('a folder outside the home folder, or with no home folder known, '
      'is shown whole', () async {
    answer = true;
    await shell.ask(
      const Incoming(
        from: 'Pixel 8',
        count: 1,
        bytes: 1,
        folder: '/Volumes/Photos/Received',
      ),
      en,
    );
    expect((calls.last.arguments as Map)['folder'], '/Volumes/Photos/Received');
    // The home folder itself, and a folder whose name only begins like it.
    await shell.ask(
      const Incoming(from: 'Pixel 8', count: 1, bytes: 1, folder: '/Users/me'),
      en,
    );
    expect((calls.last.arguments as Map)['folder'], '~');
    await shell.ask(
      const Incoming(
        from: 'Pixel 8',
        count: 1,
        bytes: 1,
        folder: '/Users/meg/Documents',
      ),
      en,
    );
    expect((calls.last.arguments as Map)['folder'], '/Users/meg/Documents');
    await ChannelShell(home: '').ask(three, en);
    expect(
      (calls.last.arguments as Map)['folder'],
      '/Users/me/Documents/Received',
    );
  });

  test('without a home folder given, it is the one the system says', () async {
    final home = Platform.environment['HOME'] ?? '';
    answer = true;
    await ChannelShell().ask(
      Incoming(
        from: 'Pixel 8',
        count: 1,
        bytes: 1,
        folder: '$home/Documents/File Syncer',
      ),
      en,
    );
    expect(
      (calls.last.arguments as Map)['folder'],
      home.isEmpty ? '/Documents/File Syncer' : '~/Documents/File Syncer',
    );
  });

  test('copyText sends the text', () async {
    await shell.copyText('Buy milk\nand bread');
    expect(calls.single.method, 'copyText');
    expect(calls.single.arguments, {'text': 'Buy milk\nand bread'});
  });

  test('ask without an answer from macOS counts as Decline', () async {
    answer = null;
    expect(await shell.ask(three, en), isFalse);
  });

  test('closeAsk', () async {
    await shell.closeAsk();
    expect(calls.single.method, 'closeAsk');
  });

  test('allowNotifications returns what macOS says', () async {
    answer = true;
    expect(await shell.allowNotifications(), isTrue);
    expect(calls.single.method, 'allowNotifications');
    answer = false;
    expect(await shell.allowNotifications(), isFalse);
  });

  test('notify sends title, body, folder and names', () async {
    answer = true;
    expect(
      await shell.notify(
        title: '3 files received from Phone',
        body: 'in phone-screenshots',
        folder: '/f',
        names: ['a.jpg'],
      ),
      isTrue,
    );
    expect(calls.single.method, 'notify');
    expect(calls.single.arguments, {
      'title': '3 files received from Phone',
      'body': 'in phone-screenshots',
      'folder': '/f',
      'names': ['a.jpg'],
    });
  });

  test('the menu\'s Show folder calls onShowFolder', () async {
    var shown = 0;
    shell.onShowFolder = () => shown++;
    await messenger.handlePlatformMessage(
      'screensync/shell',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('showFolder'),
      ),
      (_) {},
    );
    expect(shown, 1);
  });

  test('openSettings from the menu reaches the handler', () async {
    var opened = 0;
    var shown = 0;
    shell.onOpenSettings = () => opened++;
    shell.onShowFolder = () => shown++;
    await messenger.handlePlatformMessage(
      'screensync/shell',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('openSettings'),
      ),
      (_) {},
    );
    expect(opened, 1);
    expect(shown, 0, reason: 'only the item that was chosen');
    // Without a handler, the menu's Settings… does nothing.
    shell.onOpenSettings = null;
    await messenger.handlePlatformMessage(
      'screensync/shell',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('openSettings'),
      ),
      (_) {},
    );
    expect(opened, 1);
  });

  test('the menu gets the Settings item\'s words', () async {
    for (final (s, words) in [
      (en, 'Settings…'),
      (ru, 'Настройки…'),
      (sr, 'Podešavanja…'),
    ]) {
      await shell.setMenu(s);
      expect(calls.last.method, 'setMenu');
      expect(
        (calls.last.arguments as Map)['settings'],
        words,
        reason: '${s.lang}',
      );
    }
  });

  test('chooseFiles turns paths into picked files that are not '
      'temporary', () async {
    answer = ['/Users/me/a.pdf', '/Users/me/b c.png'];
    final picked = await shell.chooseFiles(en);
    expect(calls.single.method, 'chooseFiles');
    expect(calls.single.arguments, {
      'prompt': 'Send',
      'message': 'Choose the files or folders to send',
    });
    expect(picked.map((f) => (f.file.path, f.temporary)), [
      ('/Users/me/a.pdf', false),
      ('/Users/me/b c.png', false),
    ]);
  });

  test('a Mac has a card for a folder and none for photos and videos', () {
    expect(shell.sendsFolders, isTrue);
    expect(shell.sendsMedia, isFalse);
  });

  test('chooseFolderToSend opens the folder chooser with the words of a '
      'send, and gives the folder\'s files with where they lie', () async {
    final tmp = Directory.systemTemp.createTempSync('fs_folder');
    addTearDown(() => tmp.deleteSync(recursive: true));
    File('${tmp.path}/Trip/a.jpg')
      ..createSync(recursive: true)
      ..writeAsStringSync('a');
    File('${tmp.path}/Trip/day 1/b.jpg')
      ..createSync(recursive: true)
      ..writeAsStringSync('b');
    answer = '${tmp.path}/Trip';
    final picked = await shell.chooseFolderToSend(en);
    expect(calls.single.method, 'chooseFolder');
    expect(calls.single.arguments, {
      'current': '',
      'prompt': 'Send',
      'message': 'Choose the folder to send',
    });
    expect(picked!.map((f) => f.folder).toSet(), {'Trip', 'Trip/day 1'});
    answer = null;
    expect(await shell.chooseFolderToSend(en), isNull);
    expect(await shell.chooseMediaToSend(en), isEmpty);
  });

  test('chooseFiles cancelled → no files', () async {
    answer = <String>[];
    expect(await shell.chooseFiles(en), isEmpty);
    answer = null;
    expect(await shell.chooseFiles(en), isEmpty);
  });

  test('showText sends the title and the text; returns what was '
      'clicked', () async {
    answer = 'copy';
    expect(
      await shell.showText(from: 'Xiaomi 11T Pro', text: 'Buy milk', s: en),
      TextAction.copy,
    );
    expect(calls.single.method, 'showText');
    expect(calls.single.arguments, {
      'title': 'Text from Xiaomi 11T Pro',
      'text': 'Buy milk',
      'copy': 'Copy',
      'save': 'Save as file',
      'close': 'Close',
    });
    answer = 'save';
    expect(await shell.showText(from: 'P', text: 't', s: en), TextAction.save);
    answer = 'close';
    expect(await shell.showText(from: 'P', text: 't', s: en), TextAction.close);
    answer = null;
    expect(await shell.showText(from: 'P', text: 't', s: en), TextAction.close);
  });

  test('the labels go to macOS in the language asked for', () async {
    answer = true;
    await shell.ask(three, ru);
    expect(calls.last.arguments, {
      'title': 'Сохранить файлы?',
      'meta': '3 файла · 4,2 МБ',
      'fromTitle': 'Отправитель',
      'from': 'Phone',
      'filesTitle': 'Файлы',
      'files': <Object>[],
      'more': '',
      'saveToTitle': 'Папка сохранения',
      'folder': '~/Documents/Received',
      'save': 'Сохранить',
      'decline': 'Отклонить',
    });
    answer = 'close';
    await shell.showText(from: 'Mac', text: 't', s: sr);
    expect(calls.last.arguments, {
      'title': 'Tekst od Mac',
      'text': 't',
      'copy': 'Kopiraj',
      'save': 'Sačuvaj kao fajl',
      'close': 'Zatvori',
    });
    answer = null;
    await shell.chooseFolder('/x', ru);
    expect((calls.last.arguments as Map)['prompt'], 'Выбрать');
  });

  test('setMenu sends the words of the menu bar\'s three lines and of the '
      'app menu\'s Settings…', () async {
    await shell.setMenu(ru);
    expect(calls.single.method, 'setMenu');
    expect(calls.single.arguments, {
      'open': 'Открыть File Syncer',
      'showFolder': 'Показать папку',
      'settings': 'Настройки…',
      'quit': 'Завершить',
    });
  });
}
