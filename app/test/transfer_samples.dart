/// The samples of the design "Tide" for the pages that follow a transfer
/// (`designs/latest/prototype/queue.js`): its files, its devices and its
/// scenes, as the controllers would hand them to the page.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

/// A megabyte as the app counts it.
const int mb = 1000 * 1000;

/// The sizes of the design's pictures: a phone, and a computer's window
/// small, standard and wide.
const Size phoneSize = Size(396, 840);
const Size compactSize = Size(420, 540);
const Size standardSize = Size(810, 620);
const Size wideSize = Size(1190, 735);

const _small = [
  ('Beach.jpg', 18.0),
  ('Sunset.mov', 63.0),
  ('City.jpg', 24.0),
  ('Route.pdf', 4.0),
  ('Day two.mov', 91.0),
];
const _large = [
  ('Guide.pdf', 10.0),
  ('Coast.mov', 620.0),
  ('Beach.jpg', 18.0),
  ('Sunset.mov', 63.0),
  ('City.jpg', 24.0),
];
const _incoming = [
  ('Itinerary.pdf', 5.0),
  ('Lake.jpg', 22.0),
  ('Harbour.mov', 68.0),
  ('Coast.jpg', 15.0),
  ('Notes.pdf', 2.0),
];

/// The files of [fixture], each as far as [moved] says (in megabytes): a
/// file that is all through is done, one that is partly through is on
/// its way, the rest wait. Those of [failed] did not get through.
List<FileView> _files(
  List<(String, double)> fixture,
  List<double> moved, {
  String? folder,
  Set<int> failed = const {},
}) => [
  for (final (i, (name, size)) in fixture.indexed)
    FileView(
      index: i,
      name: name,
      folder: folder,
      bytes: (size * mb).round(),
      through: (moved[i] * mb).round(),
      stage: failed.contains(i)
          ? FileStage.failed
          : moved[i] >= size
          ? FileStage.done
          : moved[i] > 0
          ? FileStage.going
          : FileStage.waiting,
    ),
];

const none = <double>[0, 0, 0, 0, 0];
const all = <double>[18, 63, 24, 4, 91];

/// The five files of the folder "Trip", as far as [moved] says.
List<FileView> trip([List<double> moved = none, Set<int> failed = const {}]) =>
    _files(_small, moved, folder: 'Trip', failed: failed);

/// The five files with the large film among them.
List<FileView> largeFiles([List<double> moved = none]) =>
    _files(_large, moved, folder: 'Trip');

/// The five files that come in.
List<FileView> incomingFiles([
  List<double> moved = none,
  Set<int> failed = const {},
]) => _files(_incoming, moved, failed: failed);

int _bytes(List<FileView> files) => files.fold(0, (sum, f) => sum + f.bytes);
int _through(List<FileView> files) => files.fold(
  0,
  (sum, f) => sum + (f.stage == FileStage.done ? f.bytes : f.through),
);

/// A device that receives [files] right now, at 14 MB a second.
DeviceView sendingTo(
  String name,
  List<FileView> files, {
  bool measured = true,
}) => DeviceView(
  id: name,
  name: name,
  stage: DeviceStage.underWay,
  step: SendStage.sending,
  files: files,
  progress: Transfer(
    done: _through(files),
    total: _bytes(files),
    speed: measured ? 14 * mb : null,
    left: measured ? const Duration(seconds: 11) : null,
  ),
);

/// A device whose turn has not come.
DeviceView next(String name, [List<FileView>? files]) => DeviceView(
  id: name,
  name: name,
  stage: DeviceStage.waiting,
  files: files ?? trip(),
);

/// A device that is waited for: it does not answer, or it is [busy].
DeviceView awaited(
  String name, {
  bool busy = false,
  Duration left = const Duration(minutes: 7, seconds: 48),
  List<FileView>? files,
}) => DeviceView(
  id: name,
  name: name,
  stage: DeviceStage.waiting,
  away: true,
  busy: busy,
  left: left,
  files: files ?? trip(),
);

/// A device whose user is asked, or that is looked for.
DeviceView asked(String name, {SendStage step = SendStage.asking}) =>
    DeviceView(
      id: name,
      name: name,
      stage: DeviceStage.underWay,
      step: step,
      files: trip(),
    );

/// A device that has everything.
DeviceView delivered(String name, [List<FileView>? files]) => DeviceView(
  id: name,
  name: name,
  stage: DeviceStage.sent,
  files: files ?? trip(all),
  line: (s) => s.deviceSent,
);

/// A device that ended as [end] with [files] as they then stood.
DeviceView ended(
  String name,
  SendEnd end,
  List<FileView> files, {
  bool vpn = false,
  OfferKind kind = OfferKind.files,
}) {
  final sent = files.where((f) => f.stage == FileStage.done).length;
  return DeviceView(
    id: name,
    name: name,
    stage: DeviceStage.failed,
    files: files,
    line: (s) => switch (end) {
      SendEnd.notFound => s.briefNotFound,
      SendEnd.declined => s.briefDeclined,
      SendEnd.noAnswer => s.briefNoAnswer,
      SendEnd.cancelled => s.briefStopped,
      SendEnd.busy => s.briefBusy,
      _ => s.briefLost,
    },
    result: SendResult(
      end: end,
      kind: kind,
      target: name,
      total: kind == OfferKind.text ? 1 : files.length,
      sent: sent,
      failed: 0,
      vpn: vpn,
    ),
  );
}

/// What the page of a send shows of [devices].
SendView sendOf(
  List<DeviceView> devices, {
  List<FileView>? files,
  OfferKind kind = OfferKind.files,
  String? text,
  Object id = 'send-1',
  bool resending = false,
}) {
  final over = devices.every((d) => d.over);
  final under = devices.any((d) => d.stage == DeviceStage.underWay);
  return SendView(
    id: id,
    targets: [for (final d in devices) d.name],
    devices: devices,
    files: kind == OfferKind.text ? const [] : (files ?? trip()),
    phase: over
        ? SendPhase.over
        : under
        ? SendPhase.underWay
        : SendPhase.waiting,
    ok: over && devices.every((d) => d.stage == DeviceStage.sent),
    kind: kind,
    text: text,
    resending: resending,
    canResend:
        over &&
        kind == OfferKind.files &&
        devices.any((d) => d.missing.any((file) => !file.lost)),
  );
}

/// After **Resend** for the second device of [severalScene]: the first
/// has everything, the second gets its two missing files again and has
/// nothing of them yet (the design's picture "resending").
SendView resendingScene() {
  final files = [
    for (final file in trip(const [18, 0, 24, 0, 91]))
      if (file.index == 1)
        FileView(
          index: file.index,
          name: file.name,
          folder: file.folder,
          bytes: file.bytes,
          stage: FileStage.going,
        )
      else
        file,
  ];
  return sendOf([
    delivered('MacBook Pro'),
    DeviceView(
      id: 'iPad',
      name: 'iPad',
      stage: DeviceStage.underWay,
      step: SendStage.sending,
      resending: true,
      files: files,
      progress: const Transfer(
        done: 0,
        total: 67 * mb,
        speed: 14 * mb,
        left: Duration(seconds: 5),
      ),
    ),
  ], resending: true);
}

/// As [severalScene], after a try to send again found that the second
/// device's "Sunset.mov" can no longer be read.
SendView lostScene() => sendOf([
  ended('MacBook Pro', SendEnd.connectionLost, trip(const [18, 63, 24, 4, 0])),
  ended('iPad', SendEnd.connectionLost, [
    for (final file in trip(const [18, 0, 24, 0, 91]))
      if (file.index == 1)
        FileView(
          index: file.index,
          name: file.name,
          folder: file.folder,
          bytes: file.bytes,
          lost: true,
        )
      else
        file,
  ]),
]);

/// Three files on their way to the first device at once, as the design's
/// picture "parallel": 80 %, 52 % and 38 %, 28 % of all; the second
/// device is next.
SendView parallel({String first = 'MacBook Pro', String second = 'iPad'}) =>
    sendOf([
      sendingTo(first, trip(const [14.4, 32.76, 9.12, 0, 0])),
      next(second),
    ]);

/// The large film alone on its way, after the first file.
SendView largeScene() => sendOf([
  sendingTo('MacBook Pro', largeFiles(const [10, 310, 0, 0, 0])),
  next('iPad', largeFiles()),
], files: largeFiles());

/// The first device has everything; the second does not answer.
SendView waitingScene({bool busy = false}) =>
    sendOf([delivered('MacBook Pro'), awaited('Windows laptop', busy: busy)]);

/// The first device's user is asked; the second is next.
SendView approvalScene() => sendOf([asked('MacBook Pro'), next('iPad')]);

/// The first device has everything while the second receives.
SendView deliveredScene() => sendOf([
  delivered('MacBook Pro'),
  sendingTo('iPad', trip(const [14.4, 32.76, 9.12, 0, 0])),
]);

/// Both have everything.
SendView doneScene() => sendOf([delivered('MacBook Pro'), delivered('iPad')]);

/// Both miss something: one file, and two.
SendView severalScene() => sendOf([
  ended('MacBook Pro', SendEnd.connectionLost, trip(const [18, 63, 24, 4, 0])),
  ended('iPad', SendEnd.connectionLost, trip(const [18, 0, 24, 0, 91])),
]);

/// The second device did not come back in time.
SendView timeoutScene({bool vpn = false}) => sendOf([
  delivered('MacBook Pro'),
  ended('Windows laptop', SendEnd.notFound, trip(), vpn: vpn),
]);

/// Stopped before anything went.
SendView stoppedScene() => sendOf([
  ended('MacBook Pro', SendEnd.cancelled, trip()),
  ended('iPad', SendEnd.cancelled, trip()),
]);

const sampleText =
    'Let’s meet at the lake at 10. I’ve saved the route in the Trip folder.';

/// A text on its way to the first of two devices.
SendView textScene() => sendOf(
  [
    const DeviceView(
      id: 'MacBook Pro',
      name: 'MacBook Pro',
      stage: DeviceStage.underWay,
      step: SendStage.sending,
    ),
    const DeviceView(id: 'iPad', name: 'iPad', stage: DeviceStage.waiting),
  ],
  kind: OfferKind.text,
  text: sampleText,
);

/// A text that one of two devices did not get.
SendView textFailedScene() => sendOf(
  [
    const DeviceView(
      id: 'MacBook Pro',
      name: 'MacBook Pro',
      stage: DeviceStage.sent,
    ),
    ended('iPad', SendEnd.notFound, const [], kind: OfferKind.text),
  ],
  kind: OfferKind.text,
  text: sampleText,
);

/// Five files that come in from the iPad, as the design's picture
/// "receiving": one saved, three on their way, one next.
Arrival receivingScene({String from = 'iPad'}) {
  final files = incomingFiles(const [5, 16.5, 38.08, 4.8, 0]);
  return Arrival(
    id: 'arrival-1',
    from: from,
    count: files.length,
    bytes: _bytes(files),
    files: files,
  );
}

/// How far [receivingScene] is, as the receiver measured it.
const receivingProgress = Transfer(
  done: 64400000,
  total: 112 * mb,
  speed: 9 * mb,
  left: Duration(seconds: 6),
);

/// All five saved.
Arrival savedScene({String? folder}) {
  final files = incomingFiles(const [5, 22, 68, 15, 2]);
  return Arrival(
    id: 'arrival-1',
    from: 'iPad',
    count: files.length,
    bytes: _bytes(files),
    files: files,
    over: true,
    ok: true,
    saved: 5,
    folder: folder,
    canShowSaved: true,
  );
}

/// Stopped (or cut off) after the first file.
Arrival cutScene({
  bool stopped = true,
  String? request,
  String id = 'arrival-1',
}) {
  final files = incomingFiles(const [5, 0, 0, 0, 0], {2});
  return Arrival(
    id: id,
    from: 'iPad',
    fromId: 'ipad',
    request: request,
    count: files.length,
    bytes: _bytes(files),
    files: files,
    over: true,
    saved: 1,
    stopped: stopped,
    canShowSaved: true,
  );
}

/// The design's eighteen files, in megabytes.
const batchFiles = [
  ('Itinerary.pdf', 5),
  ('Lake.jpg', 22),
  ('Harbour.mov', 68),
  ('Coast.jpg', 15),
  ('Notes.pdf', 2),
  ('Marina.jpg', 8),
  ('Ferry.mov', 42),
  ('Beach.jpg', 18),
  ('Sunset.mov', 63),
  ('City.jpg', 24),
  ('Route.pdf', 4),
  ('Day two.mov', 91),
  ('Harbour map.pdf', 3),
  ('Sailing.mov', 72),
  ('Dunes.jpg', 8),
  ('Lookout.jpg', 14),
  ('Hike.mov', 54),
  ('Trail.jpg', 19),
];

/// The files of a batch of [count] (the design's eighteen, then more of
/// the same): those of [done] are there, those of [going] move, those of
/// [failed] did not get there, the rest wait.
List<FileView> batch({
  Set<int> done = const {},
  Set<int> going = const {},
  Set<int> failed = const {},
  int count = 18,
}) => [
  for (var i = 0; i < count; i++)
    FileView(
      index: i,
      name: i < 18 ? batchFiles[i].$1 : 'photo $i.jpg',
      folder: 'Trip',
      bytes: (i < 18 ? batchFiles[i].$2 : 3) * mb,
      through: done.contains(i)
          ? (i < 18 ? batchFiles[i].$2 : 3) * mb
          : going.contains(i)
          ? mb
          : 0,
      stage: failed.contains(i)
          ? FileStage.failed
          : done.contains(i)
          ? FileStage.done
          : going.contains(i)
          ? FileStage.going
          : FileStage.waiting,
    ),
];

Set<int> upTo(int end) => {for (var i = 0; i < end; i++) i};

/// Seven there, three on their way, eight to come.
List<FileView> midway({int count = 18}) =>
    batch(done: upTo(7), going: {7, 8, 9}, count: count);

/// One more of them is there, and the next has started.
List<FileView> oneMore() => batch(done: upTo(8), going: {8, 9, 10});

/// Puts home, with the host of the pages around it, on a screen of
/// [size]; a computer's window with [desktop].
Future<void> pumpHost(
  WidgetTester tester,
  FakeApp app,
  FakeSend send, {
  bool desktop = false,
  Size? size,
  bool wordFont = false,
  bool lessMotion = false,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size ?? (desktop ? standardSize : phoneSize);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final theme = appTheme(brightness, desktop: desktop);
  await tester.pumpWidget(
    Device(
      phone: !desktop,
      child: MaterialApp(
        theme: wordFont ? fit.inWordFont(theme) : theme,
        builder: (context, page) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: lessMotion),
          child: page!,
        ),
        home: PopupHost(
          app: app,
          send: send,
          home: '/Users/me',
          child: const Scaffold(body: Center(child: Text('home'))),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Lets what is on the screen come to rest, and its new buttons wake up
/// ([kPopupSettle]).
Future<void> rest(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(kPopupSettle + const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}
