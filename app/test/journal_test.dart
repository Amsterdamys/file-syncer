import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/events.dart';
import 'package:screensync/src/journal.dart';

void main() {
  late Directory dir;
  late DateTime clock;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('journal');
    clock = DateTime(2026, 12, 18, 10, 30);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Journal journal({int mostBytes = 1 << 20, int mostCopied = 200000}) =>
      Journal(
        Directory('${dir.path}/log'),
        now: () => clock,
        mostBytes: mostBytes,
        mostCopied: mostCopied,
      );

  List<String> body(LogCopy copy) =>
      copy.text.trimRight().split('\n').skip(1).toList();

  test('a line is in its day\'s file the moment it is written', () {
    final j = journal()..add(clock, 'Search started');
    expect(
      File('${dir.path}/log/2026-12-18.log').readAsStringSync(),
      '2026-12-18 10:30:00.000 Search started\n',
    );
    j.close();
  });

  test('what looks like a key or six digits is struck out, and a line '
      'stays one line', () {
    final j = journal()
      ..add(clock, 'key abcdefghijklmnopqrstuvwxyz012345 and 418 205\nmore');
    expect(body(j.read(LogPeriod.hour)), [
      '2026-12-18 10:30:00.000 key [hidden] and [hidden] more',
    ]);
    j.close();
  });

  test('the last hour, the last 24 hours and the last week each give '
      'their own lines, oldest first, over the days', () {
    final j = journal();
    final start = clock;
    j.add(start.subtract(const Duration(days: 6, hours: 1)), 'six days ago');
    j.add(start.subtract(const Duration(hours: 20)), 'yesterday');
    j.add(start.subtract(const Duration(minutes: 59)), 'just now');
    j.add(start, 'now');
    expect(j.read(LogPeriod.hour).lines, 2);
    expect(body(j.read(LogPeriod.hour)).last, endsWith(' now'));
    expect(body(j.read(LogPeriod.day)).map((l) => l.substring(24)), [
      'yesterday',
      'just now',
      'now',
    ]);
    expect(j.read(LogPeriod.week).lines, 4);
    j.close();
  });

  test('the copy starts with the head and says what it holds', () {
    final j = journal()..add(clock, 'one');
    final text = j.read(LogPeriod.hour, head: 'File Syncer 2.4.1').text;
    expect(text.split('\n').take(2), [
      'File Syncer 2.4.1',
      'Log from 2026-12-18 09:30:00.000 to 2026-12-18 10:30:00.000: 1 lines',
    ]);
    j.close();
  });

  test('with nothing written, the copy says so and does not throw', () {
    final copy = journal().read(LogPeriod.week);
    expect(copy.lines, 0);
    expect(copy.text, contains('0 lines'));
  });

  test('more than a clipboard takes: the newest lines, and how many '
      'older ones were left out', () {
    final j = journal(mostCopied: 200);
    for (var i = 0; i < 10; i++) {
      j.add(clock, 'line number $i of the log');
    }
    final copy = j.read(LogPeriod.hour);
    expect(copy.lines, lessThan(10));
    expect(copy.text, contains('the oldest ${10 - copy.lines} left out'));
    expect(body(copy).last, endsWith('line number 9 of the log'));
    j.close();
  });

  test('a day\'s file is full at its limit: one line says so, nothing '
      'more is written, and the next day writes again', () {
    final j = journal(mostBytes: 120);
    for (var i = 0; i < 10; i++) {
      j.add(clock, 'a line of some length $i');
    }
    final day = File('${dir.path}/log/2026-12-18.log').readAsLinesSync();
    expect(
      day.last,
      endsWith('The log of this day is full: the rest is left out'),
    );
    expect(day.length, lessThan(6));
    clock = clock.add(const Duration(days: 1));
    j.add(clock, 'tomorrow');
    expect(body(j.read(LogPeriod.hour)).single, endsWith('tomorrow'));
    j.close();
  });

  test('files of more than eight days ago are deleted; anything else in '
      'the folder is left alone', () {
    final log = Directory('${dir.path}/log')..createSync();
    File('${log.path}/2026-12-01.log').writeAsStringSync('old\n');
    File('${log.path}/2026-12-11.log').writeAsStringSync('kept\n');
    File('${log.path}/notes.txt').writeAsStringSync('mine\n');
    final j = journal()..add(clock, 'today');
    expect(File('${log.path}/2026-12-01.log').existsSync(), isFalse);
    expect(File('${log.path}/2026-12-11.log').existsSync(), isTrue);
    expect(File('${log.path}/notes.txt').existsSync(), isTrue);
    j.close();
  });

  test('a folder that cannot be made stops nothing', () {
    final blocked = File('${dir.path}/file')..writeAsStringSync('x');
    final j = Journal(Directory('${blocked.path}/log'), now: () => clock)
      ..add(clock, 'lost');
    expect(j.read(LogPeriod.hour).lines, 0);
  });

  group('what the event log hands over', () {
    test('every line goes to the sink as it is written', () {
      final events = EventLog(now: () => clock);
      final j = journal();
      events.sink = j.take;
      events
        ..appStarted('2.4.1', 'windows 11')
        ..searchStarted();
      expect(body(j.read(LogPeriod.hour)).map((l) => l.substring(24)), [
        'App started: version 2.4.1, windows 11',
        'Search started',
      ]);
      j.close();
    });

    test('a sink that throws stops nothing', () {
      final events = EventLog(now: () => clock)
        ..sink = (_) => throw StateError('no');
      events.searchStarted();
      expect(events.recent.single.text, 'Search started');
    });

    test('the lines that are only for the log are not in the report of '
        'Check connection', () {
      final written = <String>[];
      final events = EventLog(now: () => clock)
        ..sink = (event) => written.add(event.text);
      events
        ..searchStarted()
        ..announcing('stopping')
        ..sendTry('Mac', 'search: nothing');
      expect(events.recent.map((e) => e.text), ['Search started']);
      expect(written, [
        'Search started',
        'Announcing: stopping',
        'Send to Mac: try: search: nothing',
      ]);
    });

    test('tries of a send that go the same way are counted, not written; '
        'the count is said when one goes another way, and at the end', () {
      final written = <String>[];
      final events = EventLog(now: () => clock)
        ..sink = (event) => written.add(event.text);
      events.sendTry('Pixel 8', 'search: nothing; ended: notFound');
      expect(written, hasLength(1));
      events
        ..sendTry('Pixel 8', 'search: nothing; ended: notFound')
        ..sendTry('Pixel 8', 'search: nothing; ended: notFound');
      expect(written, hasLength(1));
      events.sendTry('Pixel 8', 'search: 192.168.1.7; ended: done');
      expect(written.skip(1), [
        'Send to Pixel 8: 2 more tries went the same way',
        'Send to Pixel 8: try: search: 192.168.1.7; ended: done',
      ]);
      events
        ..sendTry('Mac', 'a')
        ..sendTry('Mac', 'a')
        ..sendEnded('Mac', 'notFound', files: 1, bytes: 1000000);
      expect(written.sublist(4), [
        'Send to Mac: 1 more tries went the same way',
        'Send to Mac: notFound (1 files, 1.0 MB)',
      ]);
    });

    test('an error is written with where it came from, on one line', () {
      final written = <String>[];
      EventLog(now: () => clock)
        ..sink = ((event) => written.add(event.text))
        ..error('uncaught', StateError('bad'), StackTrace.fromString('a\nb'));
      expect(written.single, 'Error uncaught: Bad state: bad @ a | b');
    });

    test('the app that stood still says for how long', () {
      final written = <String>[];
      final events = EventLog(now: () => clock)
        ..sink = (event) => written.add(event.text);
      StallWatch(events).tick();
      expect(written, isEmpty);
      events.stalled(const Duration(milliseconds: 7200));
      expect(
        written.single,
        'The app stood still for 7.2 s (or the device slept)',
      );
    });
  });
}
