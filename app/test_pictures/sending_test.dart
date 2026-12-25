/// The pictures of "Sending": the page that follows a send, in every
/// state it has, on the phone and in the Mac's window.
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync_protocol/protocol.dart';

import '../test/fakes.dart';
import '../test/review_samples.dart' show tripFiles;
import '../test/transfer_samples.dart' show sampleText;
import 'stage.dart';

const int _mb = 1000 * 1000;

const _iPad = 'iPad';
const _laptop = 'Windows laptop';

/// Where the pictures of the sample photos and films lie while the
/// scenes are painted: a sent file shows itself small, as in the app.
late Directory _album;

/// The pictures of the films, which the system makes in the app: by the
/// film's path.
final _films = <String, Uint8List>{};

String _source(String name) => '${_album.path}/$name';

/// A small landscape for the file called [name], the same each time.
Future<Uint8List> _landscape(String name) async {
  const looks = <String, List<int>>{
    // Sky above, sky below, sun, far hills, near hills, water or ground.
    'Beach': [
      0xFF6EC3F4,
      0xFFD9F1FF,
      0xFFFFE27A,
      0xFF4FB3C9,
      0xFF2E93B5,
      0xFFF1D9A2,
    ],
    'Lake': [
      0xFF7FA8E8,
      0xFFE3EEFF,
      0xFFFFF3C4,
      0xFF5E7FA6,
      0xFF2F5D50,
      0xFF3F7FC4,
    ],
    'Sunset': [
      0xFF5B2A86,
      0xFFFF9A5A,
      0xFFFFD36B,
      0xFF7A2E6E,
      0xFF40204F,
      0xFFB5476B,
    ],
    'Coast': [
      0xFF4A9BD9,
      0xFFCDE9F7,
      0xFFFFFFFF,
      0xFF7C8F6A,
      0xFF566B4B,
      0xFF1F6FA8,
    ],
    'Trail': [
      0xFFA6D3F2,
      0xFFEAF6E4,
      0xFFFFF0B3,
      0xFF6DA06A,
      0xFF3D7045,
      0xFFC9B38A,
    ],
    'Town': [
      0xFFF5B98A,
      0xFFFFE9CF,
      0xFFFFF6DD,
      0xFFC76B4A,
      0xFF9A4B38,
      0xFFE3D2B8,
    ],
  };
  final base = name.split('.').first;
  final seed = base.codeUnits.fold(
    7,
    (sum, unit) => (sum * 31 + unit) & 0xFFFF,
  );
  final look = looks[base] ?? looks.values.elementAt(seed % looks.length);
  // A file without a look of its own has another's, turned a little.
  Color tone(int at) {
    final color = Color(look[at]);
    if (looks.containsKey(base)) return color;
    final hsl = HSLColor.fromColor(color);
    return hsl.withHue((hsl.hue + 20 + seed % 60) % 360).toColor();
  }

  const size = Size(480, 360);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final all = Offset.zero & size;
  canvas.drawRect(
    all,
    Paint()
      ..shader = ui.Gradient.linear(all.topCenter, all.bottomCenter, [
        tone(0),
        tone(1),
      ]),
  );
  canvas.drawCircle(
    Offset(size.width * (0.25 + seed % 50 / 100), size.height * 0.36),
    40,
    Paint()..color = tone(2),
  );
  Path hills(double top, double swing, double shift) {
    final path = Path()..moveTo(0, size.height);
    path.lineTo(0, top + swing * shift);
    path.cubicTo(
      size.width * 0.25,
      top - swing,
      size.width * 0.45,
      top + swing,
      size.width * 0.65,
      top,
    );
    path.cubicTo(
      size.width * 0.8,
      top - swing * 0.8,
      size.width * 0.9,
      top + swing * 0.2,
      size.width,
      top - swing * shift,
    );
    return path
      ..lineTo(size.width, size.height)
      ..close();
  }

  canvas.drawPath(hills(200, 46, 0.6), Paint()..color = tone(3));
  canvas.drawPath(hills(250, 30, -0.7), Paint()..color = tone(4));
  canvas.drawRect(
    Rect.fromLTRB(0, 286, size.width, size.height),
    Paint()..color = tone(5),
  );
  final image = await recorder.endRecording().toImage(
    size.width.round(),
    size.height.round(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

/// Makes the picture of every sample file that has one: a photo as a
/// file where the app reads it, a film's as the system would hand it
/// over.
Future<void> _makeAlbum() async {
  _album = Directory.systemTemp.createTempSync('file-syncer-pictures');
  final names = {
    for (final (name, _) in _five) name,
    for (final (name, _) in _eighteen) name,
    for (final file in tripFiles) file.name,
    for (final (name, _) in _incoming) name,
  };
  for (final name in names) {
    if (name.endsWith('.jpg')) {
      File(_source(name)).writeAsBytesSync(await _landscape(name));
    } else if (name.endsWith('.mov')) {
      _films[_source(name)] = await _landscape(name);
    }
  }
}

/// The five files of the folder "Trip", in megabytes: 200 MB.
const _five = [
  ('Beach.jpg', 18.0),
  ('Sunset.mov', 63.0),
  ('Lake.jpg', 24.0),
  ('Route.pdf', 4.0),
  ('Coast.mov', 91.0),
];

/// Five files that come in.
const _incoming = [
  ('Guide.pdf', 5.0),
  ('Lake.jpg', 22.0),
  ('Sunset.mov', 68.0),
  ('Trail.jpg', 15.0),
  ('Town.jpg', 2.0),
];

/// Eighteen files of the folder "Trip".
const _eighteen = [
  ('Itinerary.pdf', 5.0),
  ('Lake.jpg', 22.0),
  ('Harbour.mov', 68.0),
  ('Coast.jpg', 15.0),
  ('Notes.pdf', 2.0),
  ('Marina.jpg', 8.0),
  ('Ferry.mov', 42.0),
  ('Beach.jpg', 18.0),
  ('Sunset.mov', 63.0),
  ('City.jpg', 24.0),
  ('Route.pdf', 4.0),
  ('Day two.mov', 91.0),
  ('Harbour map.pdf', 3.0),
  ('Sailing.mov', 72.0),
  ('Dunes.jpg', 8.0),
  ('Lookout.jpg', 14.0),
  ('Hike.mov', 54.0),
  ('Trail.jpg', 19.0),
];

const _none = <double>[0, 0, 0, 0, 0];
const _all = <double>[18, 63, 24, 4, 91];

/// Three files on their way at once: 80 %, 52 % and 38 %, 28 % of all.
const _three = <double>[14.4, 32.76, 9.12, 0, 0];

/// The files of [fixture], each as far as [moved] says (in megabytes): a
/// file that is all through is there, one that is partly through is on
/// its way, the rest wait. Those of [failed] did not get there; those
/// of [lost] can no longer be read on this device. [here] says whether
/// they are this device's own, with a picture of themselves.
List<FileView> _files(
  List<(String, double)> fixture,
  List<double> moved, {
  String? folder = 'Trip',
  Set<int> failed = const {},
  Set<int> lost = const {},
  bool here = true,
}) => [
  for (final (i, (name, size)) in fixture.indexed)
    FileView(
      index: i,
      name: name,
      folder: folder,
      bytes: (size * _mb).round(),
      through: (moved[i] * _mb).round(),
      lost: lost.contains(i),
      source: here && !lost.contains(i) ? _source(name) : null,
      stage: failed.contains(i)
          ? FileStage.failed
          : moved[i] >= size
          ? FileStage.done
          : moved[i] > 0
          ? FileStage.going
          : FileStage.waiting,
    ),
];

/// The five files of "Trip", as far as [moved] says.
List<FileView> _trip([
  List<double> moved = _none,
  Set<int> failed = const {},
  Set<int> lost = const {},
]) => _files(_five, moved, failed: failed, lost: lost);

/// The five with the film as a large one, which goes alone.
List<FileView> _large(List<double> moved) => _files(const [
  ('Route.pdf', 4.0),
  ('Coast.mov', 620.0),
  ('Beach.jpg', 18.0),
  ('Sunset.mov', 63.0),
  ('Lake.jpg', 24.0),
], moved);

/// The eighteen: the first [done] are there, those of [going] are as
/// far as it says (a part of each), the rest wait.
List<FileView> _many({int done = 0, Map<int, double> going = const {}}) =>
    _files(_eighteen, [
      for (final (i, (_, size)) in _eighteen.indexed)
        i < done ? size : size * (going[i] ?? 0),
    ]);

/// The eight files of "Trip" that were checked for duplicates, as they
/// stand for one device.
List<FileView> _eight({
  Set<int> skipped = const {},
  Set<int> copies = const {},
  Set<int> done = const {},
  Set<int> going = const {},
  Set<int> failed = const {},
  Map<int, String> savedAs = const {},
}) => [
  for (final (i, file) in tripFiles.indexed)
    FileView(
      name: file.name,
      bytes: file.bytes,
      folder: file.folder,
      index: i,
      copy: copies.contains(i),
      savedAs: savedAs[i],
      source: _source(file.name),
      through: going.contains(i) ? file.bytes ~/ 2 : 0,
      stage: skipped.contains(i)
          ? FileStage.skipped
          : done.contains(i)
          ? FileStage.done
          : going.contains(i)
          ? FileStage.going
          : failed.contains(i)
          ? FileStage.failed
          : FileStage.waiting,
    ),
];

const _has = {0, 1, 2, 3, 4};
const _fresh = {5, 6, 7};
const _every = {0, 1, 2, 3, 4, 5, 6, 7};

int _bytes(Iterable<FileView> files) =>
    files.fold(0, (sum, file) => sum + file.bytes);

/// A device that receives [files] right now, at 14 MB a second. With
/// [only], the places of the files that travel in this try.
DeviceView _going(
  String name,
  List<FileView> files, {
  bool measured = true,
  bool resending = false,
  Set<int>? only,
}) {
  final travel = [
    for (final file in files)
      if (file.stage != FileStage.skipped &&
          (only == null || only.contains(file.index)))
        file,
  ];
  return DeviceView(
    id: name,
    name: name,
    stage: DeviceStage.underWay,
    step: SendStage.sending,
    resending: resending,
    files: files,
    progress: Transfer(
      done: travel.fold(
        0,
        (sum, f) => sum + (f.stage == FileStage.done ? f.bytes : f.through),
      ),
      total: _bytes(travel),
      speed: measured ? 14 * _mb : null,
      left: measured ? const Duration(seconds: 11) : null,
    ),
  );
}

/// A device whose turn has not come.
DeviceView _next(String name, [List<FileView>? files]) => DeviceView(
  id: name,
  name: name,
  stage: DeviceStage.waiting,
  files: files ?? _trip(),
);

/// A device that is waited for: it does not answer, or it is [busy].
DeviceView _away(String name, {bool busy = false, List<FileView>? files}) =>
    DeviceView(
      id: name,
      name: name,
      stage: DeviceStage.waiting,
      away: true,
      busy: busy,
      left: const Duration(minutes: 7, seconds: 48),
      files: files ?? _trip(),
    );

/// A device that is looked for, whose user is asked, or that is asked
/// what it has ([checking]).
DeviceView _at(
  String name,
  SendStage step, {
  bool checking = false,
  List<FileView>? files,
}) => DeviceView(
  id: name,
  name: name,
  stage: DeviceStage.underWay,
  step: step,
  checking: checking,
  files: files ?? _trip(),
);

/// A device that has everything; with [nothing], it had it before.
DeviceView _got(String name, [List<FileView>? files, bool nothing = false]) =>
    DeviceView(
      id: name,
      name: name,
      stage: DeviceStage.sent,
      files: files ?? _trip(_all),
      line: (s) => s.deviceSent,
      nothingToSend: nothing,
    );

/// A device that ended as [end] with [files] as they then stood.
DeviceView _ended(
  String name,
  SendEnd end,
  List<FileView> files, {
  bool vpn = false,
  bool outdated = false,
  OfferKind kind = OfferKind.files,
}) {
  final text = kind == OfferKind.text;
  final sent = files.where((f) => f.stage == FileStage.done).length;
  final skipped = files.where((f) => f.stage == FileStage.skipped).length;
  return DeviceView(
    id: name,
    name: name,
    stage: DeviceStage.failed,
    outdated: outdated,
    files: files,
    line: (s) => switch (end) {
      SendEnd.notFound => s.briefNotFound,
      SendEnd.declined => s.briefDeclined,
      SendEnd.noAnswer => s.briefNoAnswer,
      SendEnd.cantSave => s.briefCantSave,
      SendEnd.busy => s.briefBusy,
      SendEnd.connectionLost => text ? s.briefNotSent : s.briefLost,
      SendEnd.cancelled || SendEnd.keyChanged => s.briefStopped,
      SendEnd.outdated => s.outdatedHint,
      SendEnd.stale => s.briefStale,
      SendEnd.cancelledThere => text ? s.briefNotSent : s.briefStoppedThere,
      SendEnd.done => s.briefNotSent,
    },
    result: SendResult(
      end: end,
      kind: kind,
      target: name,
      total: text ? 1 : files.length,
      sent: sent,
      failed: files.where((f) => f.stage == FileStage.failed).length,
      skipped: skipped,
      vpn: vpn,
    ),
  );
}

/// What the page of a send shows of [devices]: their files are those of
/// the first, unless [files] says so.
SendView _send(
  List<DeviceView> devices, {
  List<FileView>? files,
  OfferKind kind = OfferKind.files,
  String? text,
  bool resending = false,
}) {
  final over = devices.every((d) => d.over);
  final under = devices.any((d) => d.stage == DeviceStage.underWay);
  return SendView(
    id: 'send-1',
    targets: [for (final d in devices) d.name],
    devices: devices,
    files: kind == OfferKind.text ? const [] : (files ?? devices.first.files),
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

/// A text to [devices].
SendView _text(List<DeviceView> devices) =>
    _send(devices, kind: OfferKind.text, text: sampleText);

/// A device of a text: no files.
DeviceView _textTo(String name, DeviceStage stage, {SendStage? step}) =>
    DeviceView(id: name, name: name, stage: stage, step: step);

/// Five files that come in from [from]: one saved, three on their way,
/// one next.
Arrival _arrival(String from) {
  final moved = <double>[5, 16.5, 38.08, 4.8, 0];
  final files = [
    for (final file in _files(_incoming, moved, folder: null, here: false))
      // What is saved is here, and shows itself.
      if (file.stage == FileStage.done)
        FileView(
          index: file.index,
          name: file.name,
          bytes: file.bytes,
          through: file.through,
          stage: file.stage,
          source: _source(file.name),
        )
      else
        file,
  ];
  return Arrival(
    id: 'arrival-1',
    from: from,
    count: files.length,
    bytes: _bytes(files),
    files: files,
  );
}

/// How far [_arrival] is, as the receiver measured it.
const _arriving = Transfer(
  done: 64380000,
  total: 112 * _mb,
  speed: 9 * _mb,
  left: Duration(seconds: 6),
);

/// What a scene does on the page once its send is shown.
typedef Steps = Future<void> Function(
  WidgetTester tester,
  Stage stage,
  FakeSend send,
);

/// Lets the files' own small pictures come: each is read from its file
/// and then made smaller, on a real clock both times, with a frame after
/// each. The first of a run takes longest.
Future<void> _develop(WidgetTester tester) async {
  // Until its picture is there, a file has the drawn one in its place.
  bool blank() {
    final own = find.byKey(const ValueKey('thumb-own'));
    final there = find.descendant(of: own, matching: find.byType(RawImage));
    return tester.widgetList(own).length >
        tester
            .widgetList<RawImage>(there)
            .where((picture) => picture.image != null)
            .length;
  }

  for (var i = 0; i < 4 || (blank() && i < 50); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _tap(WidgetTester tester, Stage stage, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await stage.settle(tester);
}

void main() {
  setUpAll(() async {
    await loadPaintFonts();
    await _makeAlbum();
  });
  tearDownAll(() => _album.deleteSync(recursive: true));

  for (final mac in [false, true]) {
    // The device that is sent to first: the phone sends to the Mac, the
    // Mac to the phone.
    final first = mac ? 'Pixel 8' : 'MacBook Pro';

    /// Paints `<name>`: the page of [view], after [steps]; with
    /// [arriving] also what comes in from the iPad.
    void paint(
      String name,
      SendView Function() view, {
      Steps? steps,
      bool dark = false,
      String? language,
      Size size = Stage.usual,
      bool arriving = false,
      List<(String, Steps)> then = const [],
    }) => scene('${mac ? 'Mac' : 'phone'}: $name', (tester) async {
      final app = FakeApp();
      app.current = look(
        app.current.copyWith(
          name: mac ? 'MacBook Pro' : 'Pixel 8',
          folder: mac
              ? '/Users/me/Documents/File Syncer'
              : 'Download/File Syncer',
          deviceType: mac ? DeviceType.pc : DeviceType.phone,
        ),
        dark: dark,
        language: language ?? 'en',
      );
      app.fakeShell
        ..sendsMedia = !mac
        ..listsRecent = mac
        ..pictures.addAll(_films);
      final send = FakeSend(app);
      addTearDown(send.dispose);
      final stage = mac ? Stage.mac(size: size) : Stage.phone();
      await stage.open(
        tester,
        app: app,
        home: PopupHost(
          app: app,
          send: send,
          home: '/Users/me',
          child: const Scaffold(),
        ),
      );
      send.show(view());
      await stage.settle(tester);
      if (arriving) {
        app.arriving = _arriving;
        app.show(_arrival(_iPad));
        await stage.settle(tester);
      }
      await steps?.call(tester, stage, send);
      await _develop(tester);
      await stage.shot(tester, name);
      // More pictures of the same page, each after its own steps.
      for (final (more, further) in then) {
        await further(tester, stage, send);
        await _develop(tester);
        await stage.shot(tester, more);
      }
    });

    SendView two() => _send([_going(first, _trip(_three)), _next(_iPad)]);
    SendView three() =>
        _send([_got(first), _going(_iPad, _trip(_three)), _next(_laptop)]);
    SendView text() => _text([
      _textTo(first, DeviceStage.underWay, step: SendStage.sending),
      _textTo(_iPad, DeviceStage.waiting),
    ]);
    SendView done() => _send([_got(first), _got(_iPad)]);
    SendView checked() => _send([
      _got(first, _eight(skipped: _has, done: _fresh)),
      _got(
        _iPad,
        _eight(
          copies: {1, 6},
          done: _every,
          savedAs: {
            1: 'Trip/Day 2/Sunset (2).mov',
            6: 'Trip/Day 3/Town (2).jpg',
          },
        ),
      ),
    ]);
    SendView mixed() => _send([
      _ended(first, SendEnd.connectionLost, _trip(const [18, 63, 24, 4, 0])),
      _ended(_iPad, SendEnd.connectionLost, _trip(const [18, 0, 24, 0, 91])),
    ]);
    // As [mixed], after the iPad's "Sunset.mov" was moved away.
    SendView lost() => _send([
      _ended(first, SendEnd.connectionLost, _trip(const [18, 63, 24, 4, 0])),
      _ended(
        _iPad,
        SendEnd.connectionLost,
        _trip(const [18, 0, 24, 0, 91], const {}, const {1}),
      ),
    ]);

    // While files go out.
    paint('sending', two);
    paint('sending-dark', two, dark: true);
    paint('sending-russian', two, language: 'ru');
    paint('sending-serbian', two, language: 'sr');
    if (mac) {
      paint('sending-compact', two, size: Stage.compact);
      paint('sending-wide', two, size: Stage.wide);
    }
    paint(
      'sending-one',
      () => _send([
        _going(first, _trip(const [18, 31.5, 0, 0, 0])),
      ]),
    );
    paint('sending-three', three);
    paint(
      'sending-other-device',
      three,
      steps: (tester, stage, _) => _tap(tester, stage, 'tile-$first'),
    );
    paint(
      'sending-many-devices',
      () => _send([
        _going(first, _trip(_three)),
        for (final name in [_iPad, _laptop, 'Studio', 'Tablet', 'Desk'])
          _next(name),
      ]),
    );
    paint(
      'sending-many-files',
      () => _send([
        _going(first, _many(done: 7, going: {7: 0.8, 8: 0.52, 9: 0.38})),
        _next(_iPad, _many()),
      ]),
      then: [
        (
          'sending-many-files-sent',
          (tester, stage, _) => _tap(tester, stage, 'queue-jump-done'),
        ),
      ],
    );
    paint(
      'sending-large',
      () => _send([
        _going(first, _large(const [4, 310, 0, 0, 0])),
        _next(_iPad, _large(_none)),
      ]),
    );
    paint(
      'sending-checked',
      () => _send([
        _going(first, _eight(skipped: _has, done: {5}, going: {6})),
        _next(_iPad, _eight(copies: {1, 6})),
      ]),
      then: [
        (
          'sending-checked-copies',
          (tester, stage, _) => _tap(tester, stage, 'tile-$_iPad'),
        ),
      ],
    );
    paint(
      'sending-started',
      () => _send([
        _going(first, _trip(const [0.9, 0, 0, 0, 0]), measured: false),
        _next(_iPad),
      ]),
    );
    paint(
      'sending-file-failed',
      () => _send([
        _going(first, _trip(const [18, 31.5, 0, 0, 0], const {2})),
        _next(_iPad),
      ]),
    );
    paint(
      'sending-looking',
      () => _send([_at(first, SendStage.looking), _next(_iPad)]),
    );
    paint(
      'sending-checking',
      () => _send([
        _got(first, _eight(skipped: _has, done: _fresh)),
        _at(_iPad, SendStage.looking, checking: true, files: _eight()),
      ]),
    );
    paint('sending-text', text);

    // A device that is waited for.
    paint(
      'waiting-approval',
      () => _send([_at(first, SendStage.asking), _next(_iPad)]),
    );
    paint('waiting-device', () => _send([_got(first), _away(_laptop)]));
    paint(
      'waiting-busy',
      () => _send([_got(first), _away(_laptop, busy: true)]),
    );
    paint('waiting-turn', () => _send([_next(first), _next(_iPad)]));
    paint(
      'waiting-device-text',
      () => _text([
        const DeviceView(
          id: _iPad,
          name: _iPad,
          stage: DeviceStage.waiting,
          away: true,
          left: Duration(minutes: 9, seconds: 5),
        ),
      ]),
    );

    // Stop sending.
    paint(
      'stop-question',
      two,
      steps: (tester, stage, _) => _tap(tester, stage, 'send-stop'),
    );
    paint(
      'stop-question-text',
      text,
      steps: (tester, stage, _) => _tap(tester, stage, 'send-stop'),
    );

    // How it went.
    paint('completed', done);
    paint('completed-dark', done, dark: true);
    paint('completed-one', () => _send([_got(first)]));
    paint(
      'completed-text',
      () => _text([
        _textTo(first, DeviceStage.sent),
        _textTo(_iPad, DeviceStage.sent),
      ]),
    );
    paint(
      'completed-checked',
      checked,
      steps: (tester, stage, _) => _tap(tester, stage, 'tile-$first'),
    );
    paint('completed-copies', checked);
    paint(
      'completed-already-there',
      () => _send([
        _got(first, _eight(skipped: _has, done: _fresh)),
        _got(_iPad, _eight(skipped: _every), true),
      ]),
    );
    paint('mixed-result', mixed);
    paint('mixed-result-dark', mixed, dark: true);
    if (mac) {
      paint('mixed-result-compact', mixed, size: Stage.compact);
      paint('mixed-result-wide', mixed, size: Stage.wide);
    }
    paint(
      'mixed-result-checked',
      () => _send([
        _ended(
          first,
          SendEnd.done,
          _eight(skipped: _has, done: {5, 6}, failed: {7}),
        ),
      ]),
    );
    paint(
      'sending-connection-lost',
      () => _send([
        _ended(first, SendEnd.connectionLost, _trip(const [18, 63, 0, 0, 0])),
      ]),
    );
    paint(
      'not-found',
      () => _send([_got(first), _ended(_laptop, SendEnd.notFound, _trip())]),
    );
    paint(
      'not-found-vpn',
      () => _send([
        _got(first),
        _ended(_laptop, SendEnd.notFound, _trip(), vpn: true),
      ]),
    );
    paint(
      'timed-out-busy',
      () => _send([_got(first), _ended(_laptop, SendEnd.busy, _trip())]),
    );
    paint(
      'sending-declined',
      () => _send([_ended(first, SendEnd.declined, _trip())]),
    );
    paint(
      'sending-no-answer',
      () => _send([_ended(first, SendEnd.noAnswer, _trip())]),
    );
    paint(
      'sending-cant-save',
      () => _send([
        _ended(first, SendEnd.cantSave, _trip(const [18, 63, 0, 0, 0])),
      ]),
    );
    paint(
      'sending-stopped',
      () => _send([
        _ended(first, SendEnd.cancelled, _trip(const [18, 63, 0, 0, 0])),
        _ended(_iPad, SendEnd.cancelled, _trip()),
      ]),
    );
    paint(
      'sending-stopped-there',
      () => _send([
        _ended(first, SendEnd.cancelledThere, _trip(const [18, 0, 0, 0, 0])),
      ]),
    );
    paint(
      'sending-outdated',
      () => _send([
        _got(first),
        _ended('Tablet', SendEnd.outdated, _trip(), outdated: true),
      ]),
    );
    paint(
      'sending-stale',
      () => _send([_ended(first, SendEnd.stale, _eight(skipped: _has))]),
    );
    paint(
      'sending-text-not-sent',
      () => _text([
        _textTo(first, DeviceStage.sent),
        _ended(_iPad, SendEnd.notFound, const [], kind: OfferKind.text),
      ]),
    );

    // Sending again.
    paint(
      'resend-question',
      mixed,
      steps: (tester, stage, _) => _tap(tester, stage, 'send-resend-all'),
    );
    paint(
      'resend-one-question',
      mixed,
      steps: (tester, stage, _) => _tap(tester, stage, 'file-action-4'),
    );
    paint(
      'mixed-result-lost',
      lost,
      steps: (tester, stage, _) => _tap(tester, stage, 'tile-$_iPad'),
      then: [
        (
          'resend-question-lost',
          (tester, stage, _) => _tap(tester, stage, 'send-resend-all'),
        ),
      ],
    );
    paint(
      'resend-question-nothing',
      lost,
      steps: (tester, stage, send) async {
        // Since the page was drawn the other files went too.
        send.plan = ResendPlan(
          lost: [
            for (final file in _trip())
              if (const {1, 3, 4}.contains(file.index)) file,
          ],
        );
        await _tap(tester, stage, 'send-resend-all');
      },
    );
    paint(
      'resending',
      () => _send([
        _got(first),
        _going(
          _iPad,
          _trip(const [18, 21, 24, 0, 91]),
          resending: true,
          only: {1, 3},
        ),
      ], resending: true),
    );

    // Sending and receiving at once.
    paint(
      'transfers',
      two,
      arriving: true,
      then: [
        if (!mac)
          (
            'transfers-sending',
            (tester, stage, _) => _tap(tester, stage, 'tab-out'),
          ),
      ],
    );
    if (mac) {
      paint(
        'transfers-compact',
        two,
        arriving: true,
        size: Stage.compact,
        then: [
          (
            'transfers-compact-sending',
            (tester, stage, _) => _tap(tester, stage, 'tab-out'),
          ),
        ],
      );
      paint('transfers-wide', two, arriving: true, size: Stage.wide);
    }
  }
}
