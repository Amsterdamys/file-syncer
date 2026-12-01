import 'package:screensync/src/l10n.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/shell.dart';

const three = Incoming(
  from: 'Phone',
  count: 3,
  bytes: 4200000,
  folder: '/Users/me/Documents/Received',
);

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
    shell = ChannelShell();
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
    expect(calls.single.arguments, {
      'title': 'Save incoming files?',
      'detail': 'Phone wants to send files to this Mac.',
      'count': '3 files',
      'size': '4.2 MB',
      'save': 'Save',
      'decline': 'Decline',
    });
    answer = false;
    expect(await shell.ask(three, en), isFalse);
    answer = null;
    expect(await shell.ask(three, en), isFalse);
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

  test('chooseFiles turns paths into picked files that are not '
      'temporary', () async {
    answer = ['/Users/me/a.pdf', '/Users/me/b c.png'];
    final picked = await shell.chooseFiles(en);
    expect(calls.single.method, 'chooseFiles');
    expect(calls.single.arguments, {
      'prompt': 'Send',
      'message': 'Choose the files to send',
    });
    expect(picked.map((f) => (f.file.path, f.temporary)), [
      ('/Users/me/a.pdf', false),
      ('/Users/me/b c.png', false),
    ]);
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
      'detail': 'Phone хочет отправить файлы на этот Mac.',
      'count': '3 файла',
      'size': '4,2 МБ',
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

  test('setMenu sends the menu\'s three lines', () async {
    await shell.setMenu(ru);
    expect(calls.single.method, 'setMenu');
    expect(calls.single.arguments, {
      'open': 'Открыть File Syncer',
      'showFolder': 'Показать папку',
      'quit': 'Завершить',
    });
  });
}
