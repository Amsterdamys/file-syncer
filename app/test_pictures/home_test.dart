/// Paints Home and what is reached from it without sending anything: the
/// devices with their ticks in every state, the panels of what runs, what
/// another app shared, the order of the devices, Send text, a text that
/// arrived, and on the Mac Recent files, a file in full size and files
/// dragged onto the window. For the Android phone and for the Mac.
///
/// `stage.dart` says how a scene is made.
library;

// The film of a file in full size is played by a stand-in, as in the
// app's own tests; this folder is not `test/`, so the analyzer asks.
// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/home_screen.dart';
import 'package:screensync/src/in_app.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/link_share.dart';
import 'package:screensync/src/recent_files.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/sync_arrival.dart';
import 'package:screensync/src/sync_parts.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/view_page.dart';
import 'package:screensync/src/window.dart';
import 'package:screensync_protocol/protocol.dart';

import '../test/fakes.dart';
import '../test/link_fakes.dart';
import '../test/sync_fakes.dart';
import '../test/tls_helpers.dart';
import 'stage.dart';

/// The moment of every picture: the clock of the phone's status bar.
final _now = DateTime(2026, 12, 24, 9, 41);

const _mb = 1000000;

/// The made-up folder "Trip".
const _trip = [
  FileView(name: 'Coast.mov', bytes: 612 * _mb, folder: 'Trip'),
  FileView(name: 'Sunset.mov', bytes: 498 * _mb, folder: 'Trip', index: 1),
  FileView(name: 'Beach.jpg', bytes: 4200000, folder: 'Trip', index: 2),
  FileView(name: 'Lake.jpg', bytes: 3800000, folder: 'Trip', index: 3),
  FileView(name: 'Route.pdf', bytes: 1100000, folder: 'Trip', index: 4),
  FileView(name: 'Trail.jpg', bytes: 5000000, folder: 'Trip', index: 5),
  FileView(name: 'Town.jpg', bytes: 4600000, folder: 'Trip', index: 6),
  FileView(name: 'Guide.pdf', bytes: 2300000, folder: 'Trip', index: 7),
];
final int _tripBytes = _trip.fold(0, (all, file) => all + file.bytes);

/// A [FakeApp] whose files come from [sender]: a phone does not receive
/// from itself.
class _App extends FakeApp {
  _App(this.sender);

  final String sender;

  @override
  Arrival? get incoming => receivingLine == null
      ? null
      : Arrival(from: sender, count: 8, bytes: _tripBytes, files: const []);
}

/// What a scene works with.
class _Scene {
  _Scene(this.app, this.send, this.stage, this.navigator);

  final _App app;
  final FakeSend send;
  final Stage stage;
  final GlobalKey<NavigatorState> navigator;

  /// What shows a received text, as the phone's and the Mac's shell do.
  late final texts = InApp(navigator);

  Strings get s => app.strings;
}

DeviceChoice _device(
  String id,
  String name,
  DeviceType type, {
  bool ticked = false,
  Duration? away,
  bool outdated = false,
}) => DeviceChoice(
  SavedDevice(id: id, name: name),
  found: away == null,
  chosen: ticked,
  lastSeen: away == null ? null : _now.subtract(away),
  type: type,
  outdated: outdated,
);

/// The user's other devices: the phone is "Pixel 8", the Mac "MacBook
/// Pro". The ticked ones stand first, as Home has them when it opens.
List<DeviceChoice> _usual(bool phone, {bool ticked = true}) => [
  phone
      ? _device('mac', 'MacBook Pro', DeviceType.pc, ticked: ticked)
      : _device('px', 'Pixel 8', DeviceType.phone, ticked: ticked),
  _device('ipad', 'iPad', DeviceType.tablet, ticked: ticked),
  _device(
    'win',
    'Windows laptop',
    DeviceType.pc,
    away: const Duration(hours: 3),
  ),
];

/// Six of them, for the pictures of their order.
List<DeviceChoice> _six(bool phone) => [
  ..._usual(phone).take(2),
  _device('studio', 'Studio', DeviceType.pc),
  _device('tablet', 'Tablet', DeviceType.tablet),
  _device('desk', 'Desk', DeviceType.pc),
  _usual(phone).last,
];

/// Thirteen: the ticked first, then who is there, then who is away.
List<DeviceChoice> _thirteen(bool phone) => [
  ..._usual(phone).take(2),
  _device('studio', 'Studio', DeviceType.pc, ticked: true),
  _device('tablet', 'Tablet', DeviceType.tablet),
  _device('desk', 'Desk', DeviceType.pc),
  _device('d6', 'Studio iPad', DeviceType.tablet),
  _device('d7', 'Desk laptop', DeviceType.pc),
  _device('d8', 'Studio laptop', DeviceType.pc),
  _device('d9', 'Desk tablet', DeviceType.tablet),
  _device(
    'd10',
    'Studio tablet',
    DeviceType.tablet,
    away: const Duration(minutes: 12),
  ),
  _usual(phone).last,
  _device(
    'd12',
    'Desk iPad',
    DeviceType.tablet,
    away: const Duration(hours: 26),
  ),
  _device(
    'd13',
    'Windows tablet',
    DeviceType.tablet,
    away: const Duration(days: 12),
  ),
];

/// Opens Home: the phone's screen, or the Mac's window of [size]. [set]
/// tells the fakes what to say before the first frame.
Future<_Scene> _open(
  WidgetTester tester, {
  required bool phone,
  Size size = Stage.usual,
  List<DeviceChoice>? devices,
  bool dark = false,
  String? language,
  FutureOr<void> Function(_App app, FakeSend send)? set,
}) async {
  final rows = devices ?? _usual(phone);
  final app = _App(phone ? 'MacBook Pro' : 'Pixel 8')
    ..current = look(
      Settings(
        id: phone ? 'p1' : 'mac1',
        name: phone ? 'Pixel 8' : 'MacBook Pro',
        folder: phone
            ? '/storage/emulated/0/Download/File Syncer'
            : '/Users/me/Documents/File Syncer',
        targets: [
          for (final row in rows)
            if (row.chosen) row.device,
        ],
        key: testKey.encode(),
      ),
      dark: dark,
      language: language ?? 'en',
    );
  // An Android phone has Media and lists no recent files; a Mac lists
  // them, takes what is dragged onto its window, and has no Media.
  app.fakeShell
    ..sendsMedia = phone
    ..listsRecent = !phone;
  if (!phone) app.fakeShell.drops = FileDrops((_) {});
  // Both share by link.
  final links = app.links = LinkShare(
    app: app,
    page: () async => (page: '', policy: ''),
    open: FakeDoors().open,
    addresses: () async => const [],
    now: () => _now,
    lookEvery: const Duration(days: 1),
  );
  final send = FakeSend(app, connection: quietTools(), now: () => _now)
    ..rows = rows
    ..found = [
      for (final row in rows)
        if (row.found)
          FoundDevice(
            peer: Peer(id: row.device.id, name: row.device.name),
            address: Uri.parse('https://192.168.1.23:8765'),
            outdated: row.outdated,
            type: row.type,
          ),
    ];
  addTearDown(() {
    send.dispose();
    links.dispose();
    app.dispose();
  });
  await set?.call(app, send);
  final stage = phone ? Stage.phone() : Stage.mac(size: size);
  final navigator = GlobalKey<NavigatorState>();
  final joiner = FakeJoiner(app);
  await stage.open(
    tester,
    app: app,
    navigatorKey: navigator,
    // Auto-sync is there, with no folder yet, as on a device that was
    // just set up: Home has its line under the devices.
    home: AutoSyncScope(
      manager: FakeManager(),
      incoming: incomingOf(app, canOpen: !phone),
      news: SyncNews(),
      home: phone ? '/storage/emulated/0' : '/Users/me',
      child: phone
          ? HomeScreen(
              app: app,
              send: send,
              joiner: joiner,
              hasAccess: () async => true,
              askAccess: () async {},
            )
          : DesktopWindow(
              app: app,
              send: send,
              joiner: joiner,
              home: '/Users/me',
            ),
    ),
  );
  return _Scene(app, send, stage, navigator);
}

/// A send in front of its devices.
SendView _going(List<DeviceView> rows, {OfferKind kind = OfferKind.files}) =>
    SendView(
      targets: [for (final row in rows) row.name],
      files: kind == OfferKind.text ? const [] : _trip,
      phase: SendPhase.underWay,
      devices: rows,
      kind: kind,
      id: 'one',
    );

const _far = Transfer(
  done: 475 * _mb,
  total: 1131 * _mb,
  speed: 31 * _mb,
  left: Duration(seconds: 21),
);

/// A send runs: to the first ticked device, the second is next.
void _sending(_App app, FakeSend send, {SendStage step = SendStage.sending}) {
  final names = [for (final device in send.targets) device.name];
  send
    ..busySending = true
    ..activeView = _going([
      DeviceView(
        name: names.first,
        stage: DeviceStage.underWay,
        step: step,
        progress: step == SendStage.sending ? _far : null,
      ),
      for (final name in names.skip(1))
        DeviceView(name: name, stage: DeviceStage.waiting),
    ]);
}

/// Files come in.
void _receiving(_App app, FakeSend send) {
  app
    ..receivingLine = 'Receiving'
    ..arriving = const Transfer(
      done: 310 * _mb,
      total: 1131 * _mb,
      speed: 28 * _mb,
      left: Duration(seconds: 29),
    );
}

Arrival _arrived(String from, {required bool ok}) => Arrival(
  from: from,
  count: 8,
  bytes: _tripBytes,
  over: true,
  ok: ok,
  saved: ok ? 8 : 5,
  ended: _now,
  files: _trip,
);

const _text =
    'The ferry leaves at 14:20 from pier 3.\n'
    'The tickets are in the folder Trip.';
const _newerText = 'Table booked for 19:30 at the harbour. Bring the camera.';

Finder _key(String name) => find.byKey(ValueKey(name));

/// A photo is read from its file in real time, not in the test's: waits
/// until those on the screen are drawn.
Future<void> _photos(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The sample pictures: made here, never anybody's photos.
late _Samples _samples;

class _Samples {
  _Samples(this.dir);

  final Directory dir;

  /// The pictures the "system" makes of films and documents, by path.
  final pictures = <String, Uint8List>{};

  /// The files of Recent files, the newest first.
  late final List<RecentFile> recent;

  String at(String folder, String name) => '${dir.path}/$folder/$name';

  static Future<Uint8List> _png(
    int width,
    int height,
    void Function(Canvas canvas, Size size) draw,
  ) async {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder), Size(width.toDouble(), height.toDouble()));
    final image = await recorder.endRecording().toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  }

  /// A coloured view: a sky, a sun, and hills or water before it.
  static void Function(Canvas, Size) _view({
    required List<Color> sky,
    required Color sun,
    required Offset sunAt,
    required List<(Color, double, double)> hills,
    Color? water,
  }) => (canvas, size) {
    final whole = Offset.zero & size;
    canvas.drawRect(
      whole,
      Paint()
        ..shader = ui.Gradient.linear(whole.topCenter, whole.bottomCenter, sky),
    );
    canvas.drawCircle(
      Offset(sunAt.dx * size.width, sunAt.dy * size.height),
      size.height * 0.09,
      Paint()..color = sun,
    );
    for (final (color, top, sway) in hills) {
      final y = top * size.height;
      final path = Path()
        ..moveTo(0, y)
        ..quadraticBezierTo(
          size.width * 0.25,
          y - sway * size.height,
          size.width * 0.5,
          y,
        )
        ..quadraticBezierTo(
          size.width * 0.75,
          y + sway * size.height,
          size.width,
          y - sway * size.height * 0.5,
        )
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }
    if (water != null) {
      final from = size.height * 0.78;
      canvas.drawRect(
        Rect.fromLTRB(0, from, size.width, size.height),
        Paint()..color = water,
      );
      final light = Paint()
        ..color = const Color(0x55FFFFFF)
        ..strokeWidth = size.height * 0.006;
      for (var i = 0; i < 5; i++) {
        final y = from + size.height * (0.035 + i * 0.04);
        final x = size.width * (0.12 + (i * 37 % 50) / 100);
        canvas.drawLine(Offset(x, y), Offset(x + size.width * 0.22, y), light);
      }
    }
  };

  /// The first page of a document: a heading, lines, and a small map.
  static void _page(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final ink = Paint()..color = const Color(0xFF2B2440);
    final grey = Paint()..color = const Color(0xFFC9C6D6);
    final left = size.width * 0.1;
    final wide = size.width * 0.8;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left, size.height * 0.07, wide * 0.5, size.height * 0.03),
        const Radius.circular(6),
      ),
      ink,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left, size.height * 0.14, wide, size.height * 0.27),
        const Radius.circular(14),
      ),
      Paint()..color = const Color(0xFFDDEBE0),
    );
    final way = Path()
      ..moveTo(left + wide * 0.08, size.height * 0.36)
      ..cubicTo(
        left + wide * 0.3,
        size.height * 0.17,
        left + wide * 0.55,
        size.height * 0.42,
        left + wide * 0.92,
        size.height * 0.2,
      );
    canvas.drawPath(
      way,
      Paint()
        ..color = const Color(0xFF6B4FD8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.008,
    );
    for (var i = 0; i < 16; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            left,
            size.height * (0.46 + i * 0.03),
            wide * (i % 4 == 3 ? 0.55 : 1),
            size.height * 0.011,
          ),
          const Radius.circular(4),
        ),
        grey,
      );
    }
  }

  static const _blue = [Color(0xFF7CC4F2), Color(0xFFDFF3FB)];
  static const _evening = [Color(0xFF3A2A6B), Color(0xFFF6A25E)];
  static const _morning = [Color(0xFFF7C9A8), Color(0xFFFDF0DC)];

  static Future<_Samples> make() async {
    final samples = _Samples(Directory.systemTemp.createTempSync('paint_home'));
    final views = {
      'Beach.jpg': _view(
        sky: _blue,
        sun: const Color(0xFFFFE08A),
        sunAt: const Offset(0.78, 0.2),
        hills: const [(Color(0xFFEFD9A7), 0.7, 0.04)],
        water: const Color(0xFF2E9CC9),
      ),
      'Lake.jpg': _view(
        sky: _morning,
        sun: const Color(0xFFFFF4D6),
        sunAt: const Offset(0.3, 0.26),
        hills: const [
          (Color(0xFF8FA3C9), 0.5, 0.16),
          (Color(0xFF4E6A8F), 0.62, -0.08),
        ],
        water: const Color(0xFF3C6E96),
      ),
      'Trail.jpg': _view(
        sky: _blue,
        sun: const Color(0xFFFFFFFF),
        sunAt: const Offset(0.2, 0.18),
        hills: const [
          (Color(0xFF9CC48A), 0.5, 0.12),
          (Color(0xFF5E9B5A), 0.66, -0.07),
          (Color(0xFF2F6B3C), 0.82, 0.05),
        ],
      ),
      'Town.jpg': _view(
        sky: _morning,
        sun: const Color(0xFFFFD27A),
        sunAt: const Offset(0.7, 0.3),
        hills: const [
          (Color(0xFFD98C6A), 0.56, 0.03),
          (Color(0xFFB5593F), 0.72, -0.03),
          (Color(0xFF6E3B34), 0.88, 0.02),
        ],
      ),
      'Coast.mov': _view(
        sky: _blue,
        sun: const Color(0xFFFFF1B8),
        sunAt: const Offset(0.5, 0.22),
        hills: const [
          (Color(0xFF6F8F7B), 0.52, 0.14),
          (Color(0xFF3F6B5C), 0.68, -0.05),
        ],
        water: const Color(0xFF1F7FA8),
      ),
      'Sunset.mov': _view(
        sky: _evening,
        sun: const Color(0xFFFFD9A0),
        sunAt: const Offset(0.5, 0.56),
        hills: const [(Color(0xFF2A1F45), 0.74, 0.06)],
        water: const Color(0xFF503A78),
      ),
    };
    for (final MapEntry(key: name, value: draw) in views.entries) {
      final film = name.endsWith('.mov');
      final png = await _png(film ? 1920 : 1600, film ? 1080 : 1200, draw);
      final path = samples.at('Trip', name);
      File(path).createSync(recursive: true);
      if (film) {
        // A film's picture is the system's to make.
        samples.pictures[path] = png;
        continue;
      }
      // A real JPEG, made by the Mac's own tool; where that is missing,
      // the picture as it was painted (it is read by what it holds, not
      // by its name).
      final raw = File('$path.png')..writeAsBytesSync(png);
      final made = Process.runSync('/usr/bin/sips', [
        '-s',
        'format',
        'jpeg',
        '-s',
        'formatOptions',
        '82',
        raw.path,
        '--out',
        path,
      ]);
      if (made.exitCode != 0 || File(path).lengthSync() == 0) {
        File(path).writeAsBytesSync(png);
      }
      raw.deleteSync();
    }
    final route = samples.at('File Syncer', 'Route.pdf');
    samples.pictures[route] = await _png(1240, 1754, _page);

    // The page of Recent files names the days by the real clock: the
    // files are of today, of yesterday and of four days ago.
    final today = DateTime.now();
    DateTime at(int daysAgo, int hour, int minute) =>
        DateTime(today.year, today.month, today.day - daysAgo, hour, minute);
    samples.recent = [
      RecentFile(
        path: samples.at('Trip', 'Beach.jpg'),
        bytes: 4200000,
        at: at(0, 9, 12),
      ),
      RecentFile(
        path: samples.at('Trip', 'Lake.jpg'),
        bytes: 3800000,
        at: at(0, 9, 10),
      ),
      RecentFile(
        path: samples.at('Trip', 'Coast.mov'),
        bytes: 612 * _mb,
        at: at(0, 8, 47),
      ),
      RecentFile(path: route, bytes: 1100000, at: at(1, 18, 30)),
      RecentFile(
        path: samples.at('Trip', 'Sunset.mov'),
        bytes: 498 * _mb,
        at: at(1, 17, 5),
      ),
      RecentFile(
        path: samples.at('Trip', 'Trail.jpg'),
        bytes: 5000000,
        at: at(1, 11, 42),
      ),
      RecentFile(
        path: samples.at('Trip', 'Town.jpg'),
        bytes: 4600000,
        at: at(4, 16, 20),
      ),
      RecentFile(
        path: samples.at('Documents', 'Guide.pdf'),
        bytes: 2300000,
        at: at(4, 10, 3),
      ),
    ];
    return samples;
  }

  /// Files of the sizes of [names], for what another app shares.
  List<PickedFile> shared(Map<String, int> names) => [
    for (final MapEntry(key: name, value: bytes) in names.entries)
      PickedFile(_sized(at('Shared', name), bytes)),
  ];

  static File _sized(String path, int bytes) {
    final file = File(path)..createSync(recursive: true);
    final raf = file.openSync(mode: FileMode.write);
    raf.truncateSync(bytes);
    raf.closeSync();
    return file;
  }
}

/// A film that shows one picture and plays nothing.
class _Still extends FakePlayer {
  _Still(this.picture);

  final Uint8List picture;

  @override
  Duration get length => const Duration(seconds: 42);

  @override
  Widget view() => AspectRatio(
    aspectRatio: 16 / 9,
    child: Image.memory(picture, fit: BoxFit.cover, gaplessPlayback: true),
  );
}

void main() {
  setUpAll(() async {
    await loadPaintFonts();
    _samples = await _Samples.make();
  });
  tearDownAll(() => _samples.dir.deleteSync(recursive: true));

  /// The same scene on the phone and on the Mac. [paint] takes the
  /// pictures; [macName] where the Mac's picture has another name.
  void both(
    String what,
    Future<void> Function(WidgetTester tester, bool phone) paint,
  ) {
    for (final phone in [true, false]) {
      scene('$what, ${phone ? 'phone' : 'Mac'}', (t) => paint(t, phone));
    }
  }

  /// Home in one state, as it opens.
  void home(
    String name, {
    String? macName,
    List<DeviceChoice> Function(bool phone)? devices,
    FutureOr<void> Function(_App app, FakeSend send)? set,
    bool dark = false,
    String? language,
    bool onPhone = true,
    bool onMac = true,
  }) {
    for (final phone in [if (onPhone) true, if (onMac) false]) {
      scene('$name, ${phone ? 'phone' : 'Mac'}', (tester) async {
        final at = await _open(
          tester,
          phone: phone,
          devices: devices?.call(phone),
          dark: dark,
          language: language,
          set: set,
        );
        await at.stage.shot(tester, phone ? name : (macName ?? name));
      });
    }
  }

  // ------------------------------------------------------------- Home

  home('home');
  home('home-dark', dark: true);
  home(
    'home-honor',
    onMac: false,
    set: (app, send) {
      app.stopsApps = true;
    },
  );
  home('home-russian', language: 'ru');
  home('home-serbian', language: 'sr');
  home('home-empty', devices: (phone) => _usual(phone, ticked: false));
  home(
    'home-empty-dark',
    devices: (phone) => _usual(phone, ticked: false),
    dark: true,
  );
  home('home-none', devices: (phone) => []);
  home('home-none-dark', devices: (phone) => [], dark: true);
  home('home-one', devices: (phone) => [_usual(phone).first]);

  // Every device ticked, the one that is away too.
  home(
    'home-all-selected',
    devices: (phone) => [
      ..._usual(phone).take(2),
      _device(
        'win',
        'Windows laptop',
        DeviceType.pc,
        ticked: true,
        away: const Duration(hours: 3),
      ),
    ],
  );
  // Two devices of one name: the end of each one's id tells them apart.
  home(
    'home-same-name',
    devices: (phone) => [
      _usual(phone).first,
      _device('4c1d09e2a7b35f60', 'iPad', DeviceType.tablet, ticked: true),
      _device('9a03be517c2d48f1', 'iPad', DeviceType.tablet),
      _usual(phone).last,
    ],
  );

  both('thirteen devices', (tester, phone) async {
    for (final dark in [false, true]) {
      final at = await _open(
        tester,
        phone: phone,
        devices: _thirteen(phone),
        dark: dark,
      );
      await at.stage.shot(tester, 'home-many${dark ? '-dark' : ''}');
      if (dark) continue;
      // The label under the devices goes on to the next rows.
      await tester.tap(_key('range'));
      await at.stage.settle(tester);
      await at.stage.shot(tester, 'home-many-next');
    }
  });

  // A name that is one long code, as Windows gives one: two to a row.
  home(
    'home-long-name',
    onMac: false,
    devices: (phone) => [
      ..._usual(phone).take(2),
      _device('pc', 'DESKTOP-4F2K9QZ', DeviceType.pc),
      _device('tablet', 'Tablet', DeviceType.tablet),
      _usual(phone).last,
    ],
  );

  // A device that still has version 1 of the app.
  home(
    'home-outdated',
    devices: (phone) => [
      ..._usual(phone).take(2),
      _device('studio', 'Studio', DeviceType.unknown, outdated: true),
      _usual(phone).last,
    ],
  );

  home('no-results', devices: (_) => const []);
  home(
    'searching',
    devices: (_) => const [],
    set: (app, send) => send.busySearching = true,
  );

  both('Search again pressed', (tester, phone) async {
    final at = await _open(
      tester,
      phone: phone,
      set: (app, send) => send.searchHold = Completer<void>(),
    );
    await tester.tap(_key('search-again'));
    await tester.pump(const Duration(milliseconds: 400));
    await at.stage.shot(tester, 'searching-again', settled: false);
    at.send.searchHold!.complete();
    await at.stage.settle(tester);
  });

  scene('a pull down searches again, phone', (tester) async {
    final at = await _open(
      tester,
      phone: true,
      set: (app, send) => send.searchHold = Completer<void>(),
    );
    // On the free room between the devices and the cards.
    final finger = await tester.startGesture(const Offset(200, 480));
    for (var i = 0; i < 8; i++) {
      await finger.moveBy(const Offset(0, 22));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await at.stage.shot(tester, 'home-pull', settled: false);
    await finger.up();
    await tester.pump(const Duration(milliseconds: 500));
    await at.stage.shot(tester, 'home-pull-searching', settled: false);
    at.send.searchHold!.complete();
    await at.stage.settle(tester);
  });

  scene('the mouse on a device that is away, Mac', (tester) async {
    final at = await _open(tester, phone: false);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(_key('win')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 300));
    await at.stage.shot(tester, 'home-last-seen', settled: false);
  });

  home(
    'recipient-missing',
    devices: (phone) => [
      _usual(phone).first,
      _device(
        'win',
        'Windows laptop',
        DeviceType.pc,
        ticked: true,
        away: const Duration(hours: 3),
      ),
      _device('ipad', 'iPad', DeviceType.tablet),
    ],
  );

  // ------------------------------------------------------- the panels

  home('home-active', set: _sending);
  home(
    'home-approval',
    set: (app, send) => _sending(app, send, step: SendStage.asking),
  );
  home(
    'home-sending-text',
    set: (app, send) {
      send
        ..busySending = true
        ..activeView = _going([
          DeviceView(
            name: send.targets.first.name,
            stage: DeviceStage.underWay,
            step: SendStage.sending,
          ),
        ], kind: OfferKind.text);
    },
  );
  home('home-receiving', set: _receiving);
  for (final dark in [false, true]) {
    home(
      'home-both${dark ? '-dark' : ''}',
      dark: dark,
      set: (app, send) {
        _sending(app, send);
        _receiving(app, send);
      },
    );
  }
  home(
    'hidden-wait',
    macName: 'home-waiting',
    devices: (phone) => [
      _usual(phone).first,
      _device(
        'win',
        'Windows laptop',
        DeviceType.pc,
        ticked: true,
        away: const Duration(hours: 3),
      ),
      _device('ipad', 'iPad', DeviceType.tablet),
    ],
    set: (app, send) => send.waits = const Waiting(
      targets: ['Windows laptop'],
      count: 2,
      left: Duration(minutes: 8, seconds: 40),
    ),
  );
  home(
    'home-waiting-busy',
    set: (app, send) => send.waits = const Waiting(
      targets: ['iPad'],
      busy: ['iPad'],
      count: 1,
      left: Duration(minutes: 4, seconds: 10),
    ),
  );
  home(
    'home-all-transfers',
    set: (app, send) {
      _sending(app, send);
      _receiving(app, send);
      const waiting = Waiting(
        targets: ['Windows laptop'],
        count: 1,
        left: Duration(minutes: 8, seconds: 40),
      );
      send
        ..waits = waiting
        ..apart = waiting;
    },
  );
  home(
    'home-mixed-result',
    set: (app, send) {
      final names = [for (final device in send.targets) device.name];
      send.unsentView = SendView(
        targets: names,
        files: _trip,
        phase: SendPhase.over,
        ended: _now,
        id: 'one',
        devices: [
          DeviceView(name: names.first, stage: DeviceStage.sent),
          DeviceView(
            name: names.last,
            stage: DeviceStage.failed,
            result: SendResult(
              end: SendEnd.connectionLost,
              kind: OfferKind.files,
              target: names.last,
              total: 8,
              sent: 6,
              failed: 2,
            ),
          ),
        ],
      );
    },
  );
  home(
    'home-text-unsent',
    set: (app, send) {
      final name = send.targets.first.name;
      send
        ..unsent = _text
        ..unsentView = SendView(
          targets: [name],
          files: const [],
          phase: SendPhase.over,
          kind: OfferKind.text,
          ended: _now,
          devices: [DeviceView(name: name, stage: DeviceStage.failed)],
        );
    },
  );
  home(
    'home-received',
    set: (app, send) => app.lastEnded = _arrived(app.sender, ok: true),
  );
  home(
    'home-interrupted',
    set: (app, send) => app.lastEnded = _arrived(app.sender, ok: false),
  );
  home(
    'home-notice',
    set: (app, send) => send.noticeLine = app.strings.folderNothing,
  );
  home(
    'home-problem',
    set: (app, send) => app.problemLine = app.strings.portBusy(8765),
  );
  // A Mac says on Home what a phone says in its settings.
  home(
    'home-notifications-off',
    onPhone: false,
    set: (app, send) => app.note = app.strings.notificationsOff,
  );
  home(
    'home-not-findable',
    onPhone: false,
    set: (app, send) => app.problemLine = app.strings.computerNotFindable,
  );

  // ------------------------------------- what another app shared (phone)

  scene('shared files and a shared text held on Home, phone', (tester) async {
    for (final (name, shared) in [
      (
        'home-shared-choose',
        Shared.files(
          _samples.shared(const {
            'Beach.jpg': 4200000,
            'Lake.jpg': 3800000,
            'Route.pdf': 1100000,
          }),
        ),
      ),
      (
        'home-shared-one',
        Shared.files(_samples.shared(const {'Coast.mov': 612 * _mb})),
      ),
      ('home-shared-text', const Shared.text(_text)),
    ]) {
      final at = await _open(
        tester,
        phone: true,
        devices: _usual(true, ticked: false),
        set: (app, send) => send.share(shared),
      );
      await at.stage.shot(tester, name);
      if (name != 'home-shared-choose') continue;
      // A device is ticked: Review wakes up.
      final mac = _usual(true).first;
      at.app.current = at.app.current.copyWith(targets: [mac.device]);
      at.send.set(devices: at.send.found);
      at.send.rows = [mac, ..._usual(true, ticked: false).skip(1)];
      at.send.set();
      await at.stage.settle(tester);
      await at.stage.shot(tester, 'home-shared');
      // And while something else is being sent it waits.
      _sending(at.app, at.send);
      at.send.set();
      await at.stage.settle(tester);
      await at.stage.shot(tester, 'home-shared-busy');
    }
  });

  // ------------------------------------------ the order of the devices

  both('the order of the devices', (tester, phone) async {
    final at = await _open(tester, phone: phone, devices: _six(phone));
    await at.stage.shot(tester, 'order-hint');

    // A tile is lifted: a finger rests on it, a mouse pulls it.
    final from = tester.getCenter(_key('ipad'));
    final TestGesture pointer;
    if (phone) {
      pointer = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 700));
    } else {
      pointer = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      await pointer.moveBy(const Offset(12, 6));
      await tester.pump();
    }
    // Held over its own place: over no other tile.
    await tester.pump(const Duration(milliseconds: 300));
    await at.stage.shot(tester, 'order-lifted');

    // Over another tile: the two would exchange their places.
    await pointer.moveBy(
      tester.getCenter(_key('desk')) - tester.getCenter(_key('lifted-tile')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await at.stage.shot(tester, 'order-swap');

    await pointer.up();
    // A mouse that stays on a tile brings up the tile's tooltip.
    if (!phone) await pointer.removePointer();
    await at.stage.settle(tester);
    await at.stage.shot(tester, 'order-saved');

    await tester.tap(_key('order-undo'));
    await at.stage.settle(tester);
    await at.stage.shot(tester, 'order-undone');
  });

  both('two devices chosen by tapping', (tester, phone) async {
    final at = await _open(tester, phone: phone, devices: _six(phone));
    await tester.tap(_key('reorder-hint'));
    await at.stage.settle(tester);
    await at.stage.shot(tester, 'order-choose');
    await tester.tap(_key('studio'));
    await at.stage.settle(tester);
    await at.stage.shot(tester, 'order-choose-second');
  });

  both('an order that could not be saved', (tester, phone) async {
    final at = await _open(
      tester,
      phone: phone,
      devices: _six(phone),
      set: (app, send) => app.orderBroken = true,
    );
    await tester.tap(_key('reorder-hint'));
    await at.stage.settle(tester);
    await tester.tap(_key('studio'));
    await tester.pump();
    await tester.tap(_key('desk'));
    await at.stage.settle(tester);
    await at.stage.shot(tester, 'order-not-saved');
  });

  // ------------------------------------------------------ Send text

  both('Send text', (tester, phone) async {
    for (final dark in [false, true]) {
      final at = await _open(tester, phone: phone, dark: dark);
      await tester.tap(_key('action-text'));
      await at.stage.settle(tester);
      if (!dark) await at.stage.shot(tester, 'compose-empty');
      await tester.enterText(find.byType(TextField), _text);
      await at.stage.settle(tester);
      await at.stage.shot(tester, 'compose${dark ? '-dark' : ''}');
    }
  });

  both('Send text: nothing to paste', (tester, phone) async {
    final at = await _open(tester, phone: phone);
    // An empty clipboard.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.tap(_key('action-text'));
    await at.stage.settle(tester);
    await tester.tap(_key('paste'));
    await at.stage.settle(tester);
    await at.stage.shot(tester, 'compose-nothing-to-paste');
  });

  // ------------------------------------------------ a text that arrived

  both('a text that arrived', (tester, phone) async {
    final at = await _open(tester, phone: phone);
    Future<void> arrives(String text) async {
      unawaited(
        at.texts.showText(
          from: at.app.sender,
          text: text,
          s: at.s,
          copy: () async => true,
          save: () async => at.s.textFileName(_now),
          gone: Completer<void>().future,
        ),
      );
      await at.stage.settle(tester);
    }

    await arrives(_text);
    await at.stage.shot(tester, 'received-text');
    await tester.tap(_key('text-copy'));
    await at.stage.settle(tester);
    await at.stage.shot(tester, 'received-text-copied');
    await tester.tap(_key('text-save'));
    await at.stage.settle(tester);
    await at.stage.shot(tester, 'received-text-saved');
    // A newer one opens over it; closed, the older one is there again.
    await arrives(_newerText);
    await at.stage.shot(tester, 'received-text-newer');
  });

  // What goes wrong on that page is painted with the pictures of
  // receiving (`settings_test.dart`).

  both('a long text that arrived', (tester, phone) async {
    final at = await _open(tester, phone: phone);
    unawaited(
      at.texts.showText(
        from: at.app.sender,
        text: [
          for (var day = 1; day <= 9; day++)
            'Day $day. Up at seven, breakfast at the harbour, then the '
                'coast road as far as the lake. Photos of the day go into '
                'the folder Trip in the evening.',
        ].join('\n\n'),
        s: at.s,
        copy: () async => true,
        save: () async => at.s.textFileName(_now),
        gone: Completer<void>().future,
      ),
    );
    await at.stage.settle(tester);
    await at.stage.shot(tester, 'received-text-long');
  });

  // --------------------------------------------- the Mac: Recent files

  /// Opens Recent files from its card on Home.
  Future<_Scene> recent(
    WidgetTester tester, {
    Object? found,
    Size size = Stage.usual,
    bool dark = false,
    bool squares = false,
  }) async {
    final at = await _open(
      tester,
      phone: false,
      size: size,
      dark: dark,
      set: (app, send) {
        app.fakeShell
          ..recent = found ?? RecentFound(_samples.recent)
          ..pictures.addAll(_samples.pictures);
        if (squares) app.current = app.current.copyWith(recentSquares: true);
      },
    );
    await tester.tap(_key('action-recent'));
    await at.stage.settle(tester);
    if (found == null) await _photos(tester);
    return at;
  }

  Finder row(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(FileRow));

  /// The sign of a row that shows its file in full size.
  Finder full(String name) => find.descendant(
    of: row(name),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey && '${widget.key}'.contains('file-view-'),
    ),
  );

  scene('Recent files, Mac', (tester) async {
    for (final dark in [false, true]) {
      final at = await recent(tester, dark: dark);
      await at.stage.shot(tester, 'recent${dark ? '-dark' : ''}');
      if (dark) continue;
      await tester.tap(row('Beach.jpg'));
      await tester.tap(row('Coast.mov'));
      await at.stage.settle(tester);
      await at.stage.shot(tester, 'recent-ticked');
      if (await at.stage.toEnd(tester, inside: row('Beach.jpg'))) {
        await at.stage.shot(tester, 'recent-end');
      }
    }
  });

  scene('Recent files as squares, Mac', (tester) async {
    final at = await recent(tester);
    await tester.tap(find.byTooltip(at.s.recentAsSquares));
    await at.stage.settle(tester);
    await _photos(tester);
    await at.stage.shot(tester, 'recent-squares');
    await tester.tap(find.text('Lake.jpg'));
    await at.stage.settle(tester);
    await at.stage.shot(tester, 'recent-squares-ticked');
  });

  scene('Recent files: nothing, closed folders, an error, Mac', (tester) async {
    var at = await recent(tester, found: const RecentFound([]));
    await at.stage.shot(tester, 'recent-none');
    at = await recent(
      tester,
      found: const RecentFound([], closed: ['Desktop', 'Documents']),
    );
    await at.stage.shot(tester, 'recent-none-closed');
    at = await recent(
      tester,
      found: RecentFound(_samples.recent, closed: const ['Desktop']),
    );
    await _photos(tester);
    await at.stage.shot(tester, 'recent-closed');
    at = await recent(tester, found: StateError('no'));
    await at.stage.shot(tester, 'recent-failed');
    at = await recent(tester, found: Completer<RecentFound>());
    await tester.pump(const Duration(milliseconds: 400));
    await at.stage.shot(tester, 'recent-looking', settled: false);
  });

  scene('a file in full size, Mac', (tester) async {
    final before = ViewPage.newPlayer;
    ViewPage.newPlayer = () =>
        _Still(_samples.pictures[_samples.at('Trip', 'Coast.mov')]!);
    addTearDown(() => ViewPage.newPlayer = before);
    for (final (file, name) in [
      ('Beach.jpg', 'view-picture'),
      ('Coast.mov', 'view-film'),
      ('Route.pdf', 'view-document'),
      ('Guide.pdf', 'view-plain'),
    ]) {
      final at = await recent(tester);
      if (file == 'Guide.pdf') {
        await at.stage.toEnd(tester, inside: row('Beach.jpg'));
      }
      await tester.tap(full(file));
      await at.stage.settle(tester);
      await _photos(tester);
      await at.stage.shot(tester, name);
      if (file == 'Guide.pdf') {
        // No app on this Mac opens it.
        at.app.fakeShell.opens = false;
        await tester.tap(_key('view-open'));
        await at.stage.settle(tester);
        await at.stage.shot(tester, 'view-no-app');
      }
      if (file != 'Beach.jpg') continue;
      await tester.tap(_key('view-tick'));
      await at.stage.settle(tester);
      await at.stage.shot(tester, 'view-picture-ticked');
    }
  });

  // ------------------------------------- the Mac: files over the window

  scene('files held over the window, Mac', (tester) async {
    for (final dark in [false, true]) {
      final at = await _open(tester, phone: false, dark: dark);
      at.app.fakeShell.drops!.entered();
      await at.stage.settle(tester);
      await at.stage.shot(tester, 'home-drop${dark ? '-dark' : ''}');
    }
  });

  // ------------------------------------ the Mac: the window small, wide

  for (final (size, word) in [
    (Stage.compact, 'compact'),
    (Stage.wide, 'wide'),
  ]) {
    scene('the $word window: Home', (tester) async {
      Future<void> paint(
        String name, {
        List<DeviceChoice>? devices,
        String? language,
        bool dark = false,
        FutureOr<void> Function(_App app, FakeSend send)? set,
      }) async {
        final at = await _open(
          tester,
          phone: false,
          size: size,
          devices: devices,
          language: language,
          dark: dark,
          set: set,
        );
        await at.stage.shot(tester, name);
      }

      // The names of the set before: `mac-compact`, `mac-wide-many`.
      await paint(word);
      await paint('$word-dark', dark: true);
      await paint('$word-empty', devices: _usual(false, ticked: false));
      await paint('$word-many', devices: _thirteen(false));
      await paint('$word-russian', language: 'ru');
      await paint('$word-serbian', language: 'sr');
      await paint('$word-no-results', devices: const []);
      await paint('$word-active', set: _sending);
      await paint(
        '$word-both',
        set: (app, send) {
          _sending(app, send);
          _receiving(app, send);
        },
      );
      await paint(
        '$word-many-both',
        devices: _thirteen(false),
        set: (app, send) {
          _sending(app, send);
          _receiving(app, send);
        },
      );
    });

    scene('the $word window: the order, Send text, a text, Recent files', (
      tester,
    ) async {
      var at = await _open(
        tester,
        phone: false,
        size: size,
        devices: _six(false),
      );
      final pointer = await tester.startGesture(
        tester.getCenter(_key('ipad')),
        kind: PointerDeviceKind.mouse,
      );
      await pointer.moveBy(const Offset(12, 6));
      await tester.pump();
      // The small window shows two rows of the devices, and a tile held
      // at the foot of them moves the rows: there the first one is taken.
      final onto = size == Stage.compact ? 'px' : 'desk';
      await pointer.moveBy(
        tester.getCenter(_key(onto)) - tester.getCenter(_key('lifted-tile')),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await at.stage.shot(tester, 'order-swap-$word');
      await pointer.up();
      await pointer.removePointer();
      await at.stage.settle(tester);
      await at.stage.shot(tester, 'order-saved-$word');

      at = await _open(tester, phone: false, size: size);
      at.app.fakeShell.drops!.entered();
      await at.stage.settle(tester);
      await at.stage.shot(tester, 'home-drop-$word');
      at.app.fakeShell.drops!.exited();
      await tester.pump();
      await tester.tap(_key('action-text'));
      await at.stage.settle(tester);
      await tester.enterText(find.byType(TextField), _text);
      await at.stage.settle(tester);
      await at.stage.shot(tester, 'compose-$word');

      at = await _open(tester, phone: false, size: size);
      unawaited(
        at.texts.showText(
          from: at.app.sender,
          text: _text,
          s: at.s,
          copy: () async => true,
          save: () async => at.s.textFileName(_now),
          gone: Completer<void>().future,
        ),
      );
      await at.stage.settle(tester);
      await at.stage.shot(tester, 'received-text-$word');

      at = await recent(tester, size: size);
      await tester.tap(row('Beach.jpg'));
      await at.stage.settle(tester);
      await at.stage.shot(tester, 'recent-$word');
      await tester.tap(find.byTooltip(at.s.recentAsSquares));
      await at.stage.settle(tester);
      await _photos(tester);
      await at.stage.shot(tester, 'recent-squares-$word');
      await tester.tap(find.byTooltip(at.s.recentAsList));
      await at.stage.settle(tester);
      await tester.tap(full('Beach.jpg'));
      await at.stage.settle(tester);
      await _photos(tester);
      await at.stage.shot(tester, 'view-picture-$word');
    });
  }
}
