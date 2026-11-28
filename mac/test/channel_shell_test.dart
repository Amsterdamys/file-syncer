import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync_mac/src/shell.dart';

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
        await shell.chooseFolder('/Users/me/Documents'),
        '/Users/me/Pictures',
      );
      expect(calls.single.method, 'chooseFolder');
      expect(calls.single.arguments, {'current': '/Users/me/Documents'});
      answer = null;
      expect(await shell.chooseFolder('/x'), isNull);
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

  test('ask sends count, bytes and the question; returns the answer', () async {
    answer = true;
    expect(await shell.ask(3, 4200000), isTrue);
    expect(calls.single.method, 'ask');
    expect(calls.single.arguments, {
      'count': 3,
      'bytes': 4200000,
      'text': 'Your phone wants to send 3 screenshots (4.2 MB)',
    });
    answer = false;
    expect(await shell.ask(1, 400000), isFalse);
    expect(
      (calls.last.arguments as Map)['text'],
      'Your phone wants to send 1 screenshot (0.4 MB)',
    );
  });

  test('ask without an answer from macOS counts as Decline', () async {
    answer = null;
    expect(await shell.ask(1, 10), isFalse);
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
        title: '3 screenshots received',
        body: 'in phone-screenshots',
        folder: '/f',
        names: ['a.jpg'],
      ),
      isTrue,
    );
    expect(calls.single.method, 'notify');
    expect(calls.single.arguments, {
      'title': '3 screenshots received',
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
}
