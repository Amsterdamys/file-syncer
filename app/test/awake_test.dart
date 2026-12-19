import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/awake.dart';

void main() {
  group('keeping the computer awake', () {
    late int held;
    late int released;
    late List<String> logged;

    /// A hold that starts at once.
    Future<void Function()> hold() async {
      held++;
      return () => released++;
    }

    setUp(() {
      held = 0;
      released = 0;
      logged = [];
    });

    test('from the start of a send to its end', () async {
      final awake = Awake(hold);
      awake.sending(true);
      await pumpEventQueue();
      expect((held, released), (1, 0));
      awake.sending(false);
      expect((held, released), (1, 1));
    });

    test('with files going both ways it lasts until the last one is '
        'through, and is held only once', () async {
      final awake = Awake(hold);
      awake.sending(true);
      awake.receiving(true);
      await pumpEventQueue();
      awake.sending(false);
      expect((held, released), (1, 0));
      awake.receiving(false);
      expect((held, released), (1, 1));
    });

    test('while files are shared by link, with a transfer inside it', () async {
      final awake = Awake(hold);
      awake.sharing(true);
      await pumpEventQueue();
      awake.receiving(true);
      awake.receiving(false);
      expect((held, released), (1, 0));
      awake.sharing(false);
      expect((held, released), (1, 1));
    });

    test('saying the same twice changes nothing', () async {
      final awake = Awake(hold);
      awake
        ..receiving(false)
        ..receiving(true)
        ..receiving(true);
      await pumpEventQueue();
      expect((held, released), (1, 0));
      awake
        ..receiving(false)
        ..receiving(false);
      expect((held, released), (1, 1));
    });

    test('a transfer that is over before the hold has begun leaves nothing '
        'held', () async {
      final begun = Completer<void Function()>();
      final awake = Awake(() {
        held++;
        return begun.future;
      });
      awake.sending(true);
      awake.sending(false);
      begun.complete(() => released++);
      await pumpEventQueue();
      expect((held, released), (1, 1));
    });

    test('a second transfer that starts while the hold is beginning uses '
        'that one', () async {
      final begun = Completer<void Function()>();
      final awake = Awake(() {
        held++;
        return begun.future;
      });
      awake
        ..sending(true)
        ..sending(false)
        ..sending(true);
      begun.complete(() => released++);
      await pumpEventQueue();
      expect((held, released), (1, 0));
      awake.sending(false);
      expect((held, released), (1, 1));
    });

    test('a hold that cannot begin is written down and stops nothing; the '
        'next transfer tries again', () async {
      var broken = true;
      final awake = Awake(() async {
        held++;
        if (broken) throw const ProcessException('caffeinate', []);
        return () => released++;
      }, log: logged.add);
      awake.sending(true);
      await pumpEventQueue();
      awake.sending(false);
      expect(logged.single, contains('awake'));
      expect(released, 0);

      broken = false;
      awake.sending(true);
      await pumpEventQueue();
      awake.sending(false);
      expect((held, released), (2, 1));
    });
  });

  group('on a Mac', () {
    Future<List<String>> holders() async {
      final found = await Process.run('/usr/bin/pgrep', [
        '-f',
        'caffeinate -i -w $pid',
      ]);
      return '${found.stdout}'
          .trim()
          .split('\n')
          .where((l) => l.isNotEmpty)
          .toList();
    }

    test('the hold is the system\'s own tool, tied to this program so that '
        'it ends with it, and letting go ends it', () async {
      expect(await holders(), isEmpty);
      final release = await caffeinate();
      expect(await holders(), hasLength(1));
      release();
      for (var i = 0; i < 50 && (await holders()).isNotEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(await holders(), isEmpty);
    }, skip: Platform.isMacOS ? false : 'needs macOS');
  });
}
