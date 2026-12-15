import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/sync_arrival.dart';
import 'package:screensync/src/sync_incoming.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'fakes.dart';
import 'store_helpers.dart';

const pixel = Peer(id: 'aaaaaaaaaaaaaa01', name: 'Pixel 8');
const rule = '00000000000000c1';

/// What a batch that auto-sync saved does on this device, once: through
/// the real receiving side, with the shell a test can look into.
void main() {
  late FakeApp app;
  late SyncIncoming incoming;
  late SyncNews news;

  void make(ArrivalWay way, {bool canOpen = false}) {
    app = FakeApp();
    news = SyncNews();
    incoming = SyncIncoming(
      store: memoryStore().sync,
      circle: () => 'tag',
      receivingFolder: () => '/in',
      canOpenFolder: canOpen,
    )..sink = ShellArrivalSink(app: app, news: news, way: way);
    // The folder was asked for and allowed.
    final book = incoming.bookFor('tag')!;
    final (record, _) = SyncRecord.asked(
      null,
      const SyncAsk(
        from: pixel,
        to: 'me',
        rule: rule,
        folder: 'Screenshots',
        scope: SyncScope.fresh,
        count: 0,
        bytes: 0,
      ),
    );
    book.save(record);
    expect(incoming.allow(pixel.id, rule), isNull);
  }

  void batch(List<String> names, {int already = 0}) {
    incoming.onEvent(
      SyncBatchFinished(
        id: 'b',
        rule: rule,
        from: pixel,
        folder: Directory('/in/Screenshots'),
        names: names,
        already: already,
      ),
    );
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('a Mac posts one notification for a batch: how many files and '
      'from whom, no name of a file; its click shows the folder', () async {
    make(ArrivalWay.system, canOpen: true);
    batch(['a.png', 'b.png', 'Trip/c.png']);
    await settle();
    final shell = app.fakeShell;
    expect(shell.notifications, hasLength(1));
    final told = shell.notifications.single;
    expect(told.title, '3 files saved');
    expect(told.body, 'From Pixel 8 · Screenshots');
    expect(told.folder, '/in/Screenshots');
    expect(told.names, isEmpty);
    expect('${told.title} ${told.body}', isNot(contains('png')));
    expect(shell.shown, isEmpty);
    // The system showed it: the app has nothing more to say.
    expect(news.latest, isNull);
  });

  test('where the system refuses notifications, the message is in the '
      'app', () async {
    make(ArrivalWay.system, canOpen: true);
    app.fakeShell.notificationsAllowed = false;
    batch(['a.png']);
    await settle();
    expect(news.latest!.count, 1);
    expect(news.latest!.from.name, 'Pixel 8');
    expect(news.latest!.folderName, 'Screenshots');
  });

  test('"Open folder" shows the folder once for a batch, with what came '
      'selected, and tells nothing else', () async {
    make(ArrivalWay.system, canOpen: true);
    incoming.changeAfterArrival(pixel.id, rule, AfterArrival.open);
    batch(['a.png', 'Trip/c.png', 'Trip/d.png']);
    await settle();
    final shell = app.fakeShell;
    expect(shell.shown, hasLength(1));
    expect(shell.shown.single.$1, '/in/Screenshots');
    expect(shell.shown.single.$2, ['a.png', 'Trip']);
    expect(shell.notifications, isEmpty);
    expect(news.latest, isNull);
  });

  test('"Show in app" (Windows, iPhone, iPad) says it in the app and '
      'posts nothing', () async {
    make(ArrivalWay.inApp);
    var told = 0;
    news.addListener(() => told++);
    batch(['a.png', 'b.png']);
    await settle();
    expect(app.fakeShell.notifications, isEmpty);
    expect(app.fakeShell.shown, isEmpty);
    expect(news.latest!.count, 2);
    expect(told, 1);
    news.dismiss();
    expect(news.latest, isNull);
  });

  test('an Android phone tells the system and the app: the notification '
      'shows only while the app is off the screen', () async {
    make(ArrivalWay.phone);
    batch(['a.png']);
    await settle();
    expect(app.fakeShell.notifications.single.title, '1 file saved');
    // The files' paths go to the phone's index, not into the words.
    expect(app.fakeShell.notifications.single.names, ['a.png']);
    expect(news.latest!.count, 1);
  });

  test('a batch that wrote nothing does nothing', () async {
    for (final way in ArrivalWay.values) {
      make(way, canOpen: true);
      batch(const [], already: 1);
      await settle();
      expect(app.fakeShell.notifications, isEmpty);
      expect(app.fakeShell.shown, isEmpty);
      expect(news.latest, isNull);
    }
  });

  test('"Save quietly" stays quiet, and the count is kept', () async {
    for (final way in ArrivalWay.values) {
      make(way, canOpen: true);
      incoming.changeAfterArrival(pixel.id, rule, AfterArrival.quiet);
      batch(['a.png', 'b.png']);
      await settle();
      expect(app.fakeShell.notifications, isEmpty);
      expect(app.fakeShell.shown, isEmpty);
      expect(news.latest, isNull);
      expect(incoming.folders.single.saved, 2);
    }
  });

  test('two batches are two actions, and the app shows the last', () async {
    make(ArrivalWay.inApp);
    batch(['a.png']);
    batch(['b.png', 'c.png']);
    await settle();
    expect(news.latest!.count, 2);
  });
}
