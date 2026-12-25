/// Paints Activity (the history of what was sent and received) and
/// sharing by link, for `designs/screenshots/`: the Android phone and the
/// Mac. `stage.dart` says how a scene is made.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity.dart';
import 'package:screensync/src/activity_recording.dart';
import 'package:screensync/src/duplicate_check.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/home_screen.dart';
import 'package:screensync/src/link_page.dart';
import 'package:screensync/src/link_share.dart';
import 'package:screensync/src/prefs_parts.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/settings_page.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/vpn.dart';
import 'package:screensync/src/window.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import '../test/activity_samples.dart' show megabyte, transfer;
import '../test/fakes.dart';
import '../test/link_fakes.dart';
import '../test/store_helpers.dart';
import 'stage.dart';

// ------------------------------------------------------ the sample files

/// Where an Android phone keeps the user's files, and a Mac user's home.
const _storage = '/storage/emulated/0';
const _home = '/Users/me';

/// The folder the sample files really lie in: a path of the phone or of
/// the Mac's sample user is a path under it ([_SampleDisk]).
late Directory _disk;

/// The pictures that were made, by the name of their file.
final _pictures = <String, Uint8List>{};

/// Makes `File('/Users/me/…')` and `File('/storage/emulated/0/…')` the
/// file of that path under [_disk], so that a record or a link can name
/// a sample path and the app still finds a real picture there.
final class _SampleDisk extends IOOverrides {
  @override
  File createFile(String path) => super.createFile(_real(path));
}

String _real(String path) =>
    path.startsWith('$_storage/') || path.startsWith('$_home/')
    ? '${_disk.path}$path'
    : path;

/// The files of the made-up folder "Trip", with their sizes in megabytes.
const _trip = <String, double>{
  'Coast.mov': 48.2,
  'Sunset.mov': 31.6,
  'Beach.jpg': 4.2,
  'Lake.jpg': 3.8,
  'Route.pdf': 1.2,
  'Trail.jpg': 2.9,
  'Town.jpg': 3.4,
  'Guide.pdf': 0.8,
};

int _bytes(String name) => (_trip[name]! * megabyte).round();

/// What a sample picture is painted with: the sky from its top to the
/// horizon, the sun, the land far away and the ground in front.
typedef _Scene = ({Color top, Color low, Color sun, Color far, Color near});

const _scenes = <String, _Scene>{
  'Beach.jpg': (
    top: Color(0xFF4AA3E8),
    low: Color(0xFFBFE6F5),
    sun: Color(0xFFFFF3B0),
    far: Color(0xFF2F86C5),
    near: Color(0xFFEBD6A4),
  ),
  'Lake.jpg': (
    top: Color(0xFF7FB7D9),
    low: Color(0xFFE3F1EE),
    sun: Color(0xFFFFFFFF),
    far: Color(0xFF52708C),
    near: Color(0xFF2E8C8A),
  ),
  'Trail.jpg': (
    top: Color(0xFF9CCB8A),
    low: Color(0xFFE9F3C9),
    sun: Color(0xFFFFF7C2),
    far: Color(0xFF3E7F4C),
    near: Color(0xFF8A6A45),
  ),
  'Town.jpg': (
    top: Color(0xFFF2B872),
    low: Color(0xFFFBE3C0),
    sun: Color(0xFFFFF1D6),
    far: Color(0xFFB65A3C),
    near: Color(0xFF7C4A3A),
  ),
  'Coast.mov': (
    top: Color(0xFF3F7FC2),
    low: Color(0xFFCFE4EE),
    sun: Color(0xFFFFFFFF),
    far: Color(0xFF6C7A70),
    near: Color(0xFF1F6F9E),
  ),
  'Sunset.mov': (
    top: Color(0xFF5B3A8C),
    low: Color(0xFFF7A35C),
    sun: Color(0xFFFFE08A),
    far: Color(0xFF4A2F5E),
    near: Color(0xFF2A2140),
  ),
};

/// A small landscape in the colours of [scene], as a PNG.
Future<Uint8List> _paint(_Scene scene) async {
  const size = Size(640, 480);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final horizon = size.height * 0.58;
  canvas.drawRect(
    Offset.zero & size,
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, Offset(0, horizon), [
        scene.top,
        scene.low,
      ]),
  );
  canvas.drawCircle(
    Offset(size.width * 0.72, horizon * 0.5),
    46,
    Paint()..color = scene.sun,
  );
  final far = Path()
    ..moveTo(0, horizon)
    ..lineTo(0, horizon - 60)
    ..quadraticBezierTo(120, horizon - 150, 250, horizon - 70)
    ..quadraticBezierTo(360, horizon - 10, 450, horizon - 90)
    ..quadraticBezierTo(540, horizon - 150, size.width, horizon - 50)
    ..lineTo(size.width, horizon)
    ..close();
  canvas.drawPath(far, Paint()..color = scene.far);
  canvas.drawRect(
    Rect.fromLTRB(0, horizon, size.width, size.height),
    Paint()
      ..shader = ui.Gradient.linear(
        Offset(0, horizon),
        Offset(0, size.height),
        [Color.lerp(scene.near, Colors.white, 0.25)!, scene.near],
      ),
  );
  final front = Path()
    ..moveTo(0, size.height)
    ..lineTo(0, size.height - 70)
    ..quadraticBezierTo(180, size.height - 150, 330, size.height - 60)
    ..quadraticBezierTo(470, size.height - 10, size.width, size.height - 90)
    ..lineTo(size.width, size.height)
    ..close();
  canvas.drawPath(
    front,
    Paint()..color = Color.lerp(scene.near, Colors.black, 0.22)!,
  );
  final image = await recorder.endRecording().toImage(
    size.width.round(),
    size.height.round(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

/// The folders of the sample devices in which the files of "Trip" lie.
const _phoneTrip = '$_storage/Pictures/Trip';
const _phoneSaved = '$_storage/Download/File Syncer';
const _macTrip = '$_home/Pictures/Trip';
const _macSaved = '$_home/Documents/File Syncer';

/// Paints the sample photos as real JPEG files into a temporary folder
/// and lays the files of "Trip" out as the sample phone and the sample
/// Mac have them, each as large as it says it is.
Future<void> _makeSampleFiles() async {
  _disk = Directory.systemTemp.createTempSync('paint_activity');
  IOOverrides.global = _SampleDisk();
  final made = Directory('${_disk.path}/made')..createSync();
  for (final MapEntry(key: name, value: scene) in _scenes.entries) {
    final png = File('${made.path}/$name.png')
      ..writeAsBytesSync(await _paint(scene));
    final jpeg = File('${made.path}/$name.jpg');
    final done = Process.runSync('/usr/bin/sips', [
      '-s',
      'format',
      'jpeg',
      '-s',
      'formatOptions',
      '85',
      png.path,
      '--out',
      jpeg.path,
    ]);
    if (done.exitCode != 0) throw StateError('sips: ${done.stderr}');
    _pictures[name] = jpeg.readAsBytesSync();
  }
  for (final folder in [_phoneTrip, _phoneSaved, _macTrip, _macSaved]) {
    Directory(_real(folder)).createSync(recursive: true);
    for (final name in _trip.keys) {
      final file = File('$folder/$name');
      // A photo is its picture, and what follows a picture's end is not
      // read; every other file is only as long as it says.
      if (name.endsWith('.jpg')) file.writeAsBytesSync(_pictures[name]!);
      file.openSync(mode: FileMode.append)
        ..truncateSync(_bytes(name))
        ..closeSync();
    }
  }
}

// --------------------------------------------------------- the devices

enum On { phone, mac }

const _ipad = ActivityPeer('pad1', 'iPad');
const _laptop = ActivityPeer('win1', 'Windows laptop');
const _wifi = LocalAddress('192.168.1.20', 'en0', NetKind.wifi);

/// What a picture shows in the place of the key in a link and of its six
/// digits, which are made by chance: made-up ones, the key of nothing.
const _sampleKey = 'Vq3mTz8KdR1xYw5LbN7cHf2JsA9uGe4PoXi6tMrCk0E';
const _sampleDigits = '418 205';

/// One sample device with everything a scene needs: the app with its
/// history and its link, and the screen it is painted on.
class Rig {
  Rig(
    this.on, {
    Size size = Stage.usual,
    bool dark = false,
    String language = 'en',
    bool thumbnails = true,
  }) : stage = on == On.phone ? Stage.phone() : Stage.mac(size: size) {
    app = FakeApp()
      ..current = look(
        FakeApp().current.copyWith(
          name: phone ? 'Pixel 8' : 'MacBook Pro',
          folder: phone ? _phoneSaved : _macSaved,
          deviceType: phone ? DeviceType.phone : DeviceType.pc,
          activityThumbnails: thumbnails,
          targets: [_saved(first), _saved(_ipad)],
        ),
        dark: dark,
        language: language,
      );
    // An Android phone has Media and no Recent files; a Mac the other
    // way round. A phone hands a text to another app, a Mac copies it.
    app.fakeShell
      ..sendsMedia = phone
      ..listsRecent = !phone
      ..sharesText = phone;
    // What the system makes a picture of: a film's first sight.
    for (final folder in [trip, saved]) {
      for (final name in _trip.keys.where((name) => name.endsWith('.mov'))) {
        app.fakeShell.pictures['$folder/$name'] = _pictures[name]!;
        app.fakeShell.pictures[_real('$folder/$name')] = _pictures[name]!;
      }
    }
    send = FakeSend(app);
    final types = {
      first.id: phone ? DeviceType.pc : DeviceType.phone,
      _ipad.id: DeviceType.tablet,
      _laptop.id: DeviceType.pc,
    };
    for (final peer in [first, _ipad, _laptop]) {
      app.sawDevice(
        Peer(id: peer.id, name: peer.name),
        type: types[peer.id]!,
      );
    }
    send.rows = [
      for (final peer in [first, _ipad, _laptop])
        DeviceChoice(
          _saved(peer),
          found: true,
          chosen: peer != _laptop,
          type: types[peer.id]!,
        ),
    ];
    send.found = [
      for (final peer in [first, _ipad, _laptop]) _found(peer, types[peer.id]!),
    ];
    activity = Activity(
      store: memoryStore().activity,
      circle: () => 'aaaaaaaaaaaaaaaa',
      now: () => now,
      localOf: (utc) => utc,
      exists: onDisk.contains,
    );
    app.activity = activity;
    links = app.links = LinkShare(
      app: app,
      page: () async => (page: '', policy: ''),
      open: doors.open,
      addresses: () async => addresses,
      now: () => DateTime(2026, 12, 24, 9, 38),
      lookEvery: const Duration(days: 1),
    );
  }

  final On on;
  final Stage stage;
  late final FakeApp app;
  late final FakeSend send;
  late final Activity activity;
  late final LinkShare links;
  final doors = FakeDoors();

  /// The addresses this device has, as its link looks at them.
  List<LocalAddress> addresses = [_wifi];

  /// The files of the history that are still where it says.
  final onDisk = <String>{};

  /// The records of the sample history, by what a scene calls them.
  final ids = <String, int>{};

  /// The moment the history is looked at: the clock of the phone's bar.
  final now = DateTime.utc(2026, 12, 24, 9, 41);

  bool get phone => on == On.phone;

  /// The device this one sends to most: the Mac for the phone, the phone
  /// for the Mac.
  ActivityPeer get first => phone
      ? const ActivityPeer('mac1', 'MacBook Pro')
      : const ActivityPeer('px8', 'Pixel 8');

  /// Where the originals of "Trip" lie, and where what arrives is saved.
  String get trip => phone ? _phoneTrip : _macTrip;
  String get saved => phone ? _phoneSaved : _macSaved;

  static SavedDevice _saved(ActivityPeer peer) =>
      SavedDevice(id: peer.id, name: peer.name);

  static FoundDevice _found(ActivityPeer peer, DeviceType type) => FoundDevice(
    peer: Peer(id: peer.id, name: peer.name),
    address: Uri.parse('https://192.168.1.30:8765'),
    checks: true,
    type: type,
  );

  /// Only [peers] are there now.
  void online(List<ActivityPeer> peers) => send.set(
    devices: [
      for (final device in send.found)
        if (peers.any((peer) => peer.id == device.peer.id)) device,
    ],
  );

  /// Home, as the app starts.
  Future<void> open(WidgetTester tester) async {
    addTearDown(() {
      send.dispose();
      activity.dispose();
      app.dispose();
    });
    await stage.open(
      tester,
      app: app,
      home: phone
          ? HomeScreen(
              app: app,
              send: send,
              joiner: FakeJoiner(app),
              hasAccess: () async => true,
              askAccess: () async {},
            )
          : DesktopWindow(
              app: app,
              send: send,
              joiner: FakeJoiner(app),
              home: _home,
            ),
    );
  }

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await _bring(tester, finder);
    // What is in reach is tapped where it stands: the page stays put.
    if (finder.hitTestable().evaluate().isEmpty) {
      await tester.ensureVisible(finder.first);
      await tester.pump();
    }
    await tester.tap(finder.first);
    await stage.settle(tester);
  }

  /// The history builds its rows as it is scrolled: one that is not
  /// there yet is scrolled to.
  Future<void> _bring(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isNotEmpty) return;
    final list = find.descendant(
      of: key('activity-results'),
      matching: find.byType(Scrollable),
    );
    if (list.evaluate().isEmpty) return;
    final position = tester.state<ScrollableState>(list.first).position;
    while (finder.evaluate().isEmpty &&
        position.pixels < position.maxScrollExtent) {
      position.jumpTo(
        (position.pixels + 150).clamp(0, position.maxScrollExtent).toDouble(),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Home, and Activity over it: a tap on the clock.
  Future<void> openActivity(WidgetTester tester) async {
    await open(tester);
    await tap(tester, key(phone ? 'home-activity' : 'bar-activity'));
  }

  /// A tap on the transfer [name] of the history: what it opens.
  Future<void> openRecord(WidgetTester tester, String name) =>
      tap(tester, key('activity-op-${ids[name]}'));

  /// A tap on the file at [place] of the transfer [name], which is open.
  Future<void> openFile(WidgetTester tester, String name, int place) =>
      tap(tester, key('activity-file-${ids[name]}-$place'));

  /// Takes the picture. A link that is shown has the sample link and the
  /// sample digits in the place of its own.
  Future<void> shot(WidgetTester tester, String name) async {
    await stage.settle(tester, frames: 4);
    // A photo is read from its file in steps (its length, its bytes, its
    // first frame), and each needs a moment on a real clock.
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    final link = links.link;
    final swaps = <String, String>{};
    if (link != null) {
      swaps[spacedCode(link.code)] = _sampleDigits;
      // The address the link has, with the sample key after it.
      final address = link.address;
      if (address != null) {
        final host = address.substring(0, address.indexOf('#') + 1);
        swaps[address] = '$host$_sampleKey';
      }
    }
    void visit(RenderObject object) {
      if (object is RenderParagraph) {
        final text = object.text;
        if (text is TextSpan && swaps.containsKey(text.text)) {
          object.text = TextSpan(text: swaps[text.text], style: text.style);
        }
      }
      object.visitChildren(visit);
    }

    if (swaps.isNotEmpty) visit(tester.binding.rootElement!.renderObject!);
    await stage.shot(tester, name, settled: false);
  }

  /// The end of a scene: nothing of the link may be left running.
  Future<void> close(WidgetTester tester) async {
    links.dispose();
    await tester.pump();
  }

  /// Scrolls the list or page that holds [inside] to its very end; a
  /// list that is built as it is scrolled needs more than one go. Whether
  /// the end was far enough away for a picture of its own: a page that
  /// moves by a few lines shows the same twice.
  Future<bool> toFoot(WidgetTester tester, Finder inside) async {
    var far = false;
    for (var i = 0; i < 8; i++) {
      if (inside.evaluate().isEmpty) break;
      var moved = false;
      // The rows, and the page they stand on when that scrolls as well.
      for (final state in tester.stateList<ScrollableState>(
        _scrolling(inside),
      )) {
        final position = state.position;
        final left = position.maxScrollExtent - position.pixels;
        if (left > 1) {
          position.jumpTo(position.maxScrollExtent);
          moved = true;
          if (left > 30) far = true;
        }
      }
      if (!moved) break;
      await stage.settle(tester, frames: 4);
    }
    return far;
  }

  Finder _scrolling(Finder inside) =>
      find.ancestor(of: inside.first, matching: find.byType(Scrollable));

  /// Back to the top of what holds [inside].
  Future<void> toTop(WidgetTester tester, Finder inside) async {
    if (inside.evaluate().isEmpty) return;
    for (final state in tester.stateList<ScrollableState>(_scrolling(inside))) {
      state.position.jumpTo(0);
    }
    await stage.settle(tester, frames: 4);
  }

  /// The picture, and one more of the foot of what holds [inside] when
  /// that scrolls.
  Future<void> shots(WidgetTester tester, String name, Finder inside) async {
    await shot(tester, name);
    if (await toFoot(tester, inside)) await shot(tester, '$name-end');
  }

  /// Something in the list of the history, to scroll it by.
  Finder get inHistory => find.descendant(
    of: key('activity-results'),
    matching: find.byType(Padding),
  );

  /// The name at the head of a record that is read.
  Finder get inRecord => key('activity-name');

  /// Opens and closes the files of the transfer [name] in the list.
  Future<void> toggle(WidgetTester tester, String name) =>
      tap(tester, key('activity-toggle-${ids[name]}'));

  /// One of **All / Sent / Received**.
  Future<void> way(WidgetTester tester, String label) => tap(
    tester,
    find.descendant(of: key('activity-ways'), matching: find.text(label)),
  );

  /// Settings, at **App**: from Home, as a user gets there.
  Future<void> openAppSettings(WidgetTester tester) async {
    await open(tester);
    await tap(
      tester,
      phone ? find.byTooltip(app.strings.settings) : key('bar-settings'),
    );
    await tap(tester, key('segment-${SettingsTab.app}'));
  }

  // -------------------------------------------------------- the link

  /// What is shared by link: three files of "Trip".
  List<PickedFile> get linkFiles => [
    for (final name in ['Beach.jpg', 'Coast.mov', 'Route.pdf'])
      PickedFile(File('$trip/$name')),
  ];

  /// Lets the files be looked at, on a real clock, until the link is
  /// made or has failed.
  Future<void> made(WidgetTester tester) async {
    bool done() => links.link != null && links.link!.stage != LinkStage.opening;
    for (var i = 0; i < 100 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    await stage.settle(tester);
  }

  /// **By link** on Home and the files chosen, as a user does it: a
  /// phone asks what to share first, a computer opens its chooser at
  /// once. [wait] `false` leaves the link as it is being made.
  Future<void> share(
    WidgetTester tester, {
    List<PickedFile>? files,
    bool wait = true,
  }) async {
    app.fakeShell.nextFiles = files ?? linkFiles;
    await tap(tester, key('action-link'));
    if (phone) {
      await tap(
        tester,
        find.descendant(
          of: find.byType(LinkPage),
          matching: key('action-file'),
        ),
      );
    }
    if (wait) await made(tester);
  }

  /// What the link's server says happened.
  Future<void> tell(WidgetTester tester, List<LinkEvent> events) async {
    for (final event in events) {
      doors.last.tell(event);
    }
    await stage.settle(tester, frames: 6);
  }

  /// This device's network is looked at again, as every 15 seconds.
  Future<void> lookAround(WidgetTester tester) async {
    await links.backOnScreen();
    await stage.settle(tester, frames: 6);
  }

  /// The rows of the link's files, to scroll them by.
  Finder get inLink => find.byType(FileRow);

  // ----------------------------------------------------- the history

  DateTime _at(
    int day,
    int hour,
    int minute, {
    int year = 2026,
    int month = 12,
  }) => DateTime.utc(year, month, day, hour, minute);

  void _add(String name, ActivityDraft draft) =>
      ids[name] = activity.record(draft)!;

  /// The sample history: today a send of five files, two photos and a
  /// text that arrived; yesterday an auto-sync batch, a declined request,
  /// a folder with a file that was there already, a file that reached
  /// one of two devices and a numbered copy; two days ago a send that
  /// was stopped, files shared by link and a send that found nobody; and
  /// one send of last year.
  void seed() {
    List<double> sizes(List<String> names) => [
      for (final name in names) _trip[name]!,
    ];
    onDisk.addAll({
      for (final folder in [trip, saved])
        for (final name in _trip.keys) '$folder/$name',
      '$saved/Guide (2).pdf',
    });
    _add(
      'old',
      transfer(
        'old',
        _at(2, 9, 0, year: 2025, month: 11),
        peers: [first],
        names: ['Guide.pdf'],
        size: [0.8],
        dir: trip,
      ),
    );
    const lost = ['Town.jpg', 'Trail.jpg'];
    _add(
      'lost',
      transfer(
        'lost',
        _at(22, 11, 5),
        peers: [_laptop],
        names: lost,
        size: sizes(lost),
        dir: trip,
        outcome: (_, _) => ActivityOutcome.notSent,
        why: (_, _) => ActivityWhy.notFound,
      ),
    );
    final shared = [
      for (final name in ['Beach.jpg', 'Lake.jpg'])
        LinkFile(
          path: '$trip/$name',
          name: name,
          bytes: _bytes(name),
          changed: _at(20, 12, 0),
        ),
    ];
    _add(
      'link',
      linkRecord(
        key: 'link',
        at: _at(22, 15, 40),
        name: app.strings.linkButton,
        files: shared,
        given: {0, 1},
      ),
    );
    const stopped = [
      'Beach.jpg',
      'Lake.jpg',
      'Trail.jpg',
      'Town.jpg',
      'Coast.mov',
      'Sunset.mov',
    ];
    final draft = transfer(
      'stopped',
      _at(22, 18, 20),
      kind: ActivityKind.folder,
      folder: 'Trip',
      peers: [_ipad],
      names: stopped,
      size: sizes(stopped),
      dir: trip,
      outcome: (name, _) => name == 'Beach.jpg'
          ? ActivityOutcome.delivered
          : ActivityOutcome.stopped,
    );
    _add(
      'stopped',
      ActivityDraft(
        key: draft.key,
        at: draft.at,
        direction: draft.direction,
        kind: draft.kind,
        folder: draft.folder,
        outcomes: draft.outcomes,
        files: [
          for (final file in draft.files)
            ActivityDraftFile(
              item: file.item,
              place: file.place,
              name: file.name,
              folder: 'Trip',
              bytes: file.bytes,
              localName: file.localName,
              localPath: file.localPath,
            ),
        ],
      ),
    );
    _add(
      'declined',
      transfer(
        'declined',
        _at(23, 20, 10),
        direction: ActivityDirection.received,
        peers: [_laptop],
        names: ['Coast.mov', 'Sunset.mov'],
        size: sizes(['Coast.mov', 'Sunset.mov']),
        outcome: (_, _) => ActivityOutcome.declined,
      ),
    );
    _add(
      'copy',
      transfer(
        'copy',
        _at(23, 12, 30),
        direction: ActivityDirection.received,
        peers: [_ipad],
        names: ['Guide.pdf'],
        size: [0.8],
        dir: saved,
        savedAs: {'Guide.pdf': 'Guide (2).pdf'},
      ),
    );
    _add(
      'partial',
      transfer(
        'partial',
        _at(23, 16, 46),
        peers: [first, _ipad],
        names: ['Route.pdf'],
        size: [1.2],
        dir: trip,
        outcome: (_, peer) =>
            peer == first ? ActivityOutcome.delivered : ActivityOutcome.notSent,
        why: (_, peer) => peer == _ipad ? ActivityWhy.noAnswer : null,
      ),
    );
    const folder = ['Beach.jpg', 'Lake.jpg', 'Route.pdf', 'Guide.pdf'];
    _add(
      'folder',
      transfer(
        'folder',
        _at(23, 19, 2),
        kind: ActivityKind.folder,
        folder: 'Trip',
        peers: [_laptop],
        names: folder,
        size: sizes(folder),
        dir: trip,
        outcome: (name, _) => name == 'Route.pdf'
            ? ActivityOutcome.alreadyThere
            : ActivityOutcome.delivered,
      ),
    );
    const synced = ['Trail.jpg', 'Town.jpg', 'Lake.jpg'];
    _add(
      'sync',
      transfer(
        'sync',
        _at(23, 21, 30),
        direction: ActivityDirection.received,
        kind: ActivityKind.autoSync,
        folder: 'Trip',
        peers: [first],
        names: synced,
        size: sizes(synced),
        dir: saved,
      ),
    );
    _add(
      'text',
      transfer(
        'text',
        _at(24, 8, 50),
        direction: ActivityDirection.received,
        kind: ActivityKind.text,
        peers: [first],
      ),
    );
    const photos = ['Beach.jpg', 'Town.jpg'];
    _add(
      'in',
      transfer(
        'in',
        _at(24, 9, 12),
        direction: ActivityDirection.received,
        peers: [_ipad],
        names: photos,
        size: sizes(photos),
        dir: saved,
      ),
    );
    const five = [
      'Beach.jpg',
      'Lake.jpg',
      'Coast.mov',
      'Route.pdf',
      'Trail.jpg',
    ];
    _add(
      'five',
      transfer(
        'five',
        _at(24, 9, 36),
        peers: [first],
        names: five,
        size: sizes(five),
        dir: trip,
      ),
    );
  }
}

/// A scene for the phone and one for the Mac, each with its own [Rig].
void both(
  String name,
  Future<void> Function(WidgetTester tester, Rig rig) body, {
  Size size = Stage.usual,
  bool dark = false,
  String language = 'en',
  bool thumbnails = true,
  List<On> on = On.values,
}) {
  for (final system in on) {
    scene('$name, ${system.name}', (tester) async {
      final rig = Rig(
        system,
        size: size,
        dark: dark,
        language: language,
        thumbnails: thumbnails,
      );
      await body(tester, rig);
      await rig.close(tester);
    });
  }
}

void main() {
  setUpAll(() async {
    await loadPaintFonts();
    await _makeSampleFiles();
  });
  tearDownAll(() => _disk.deleteSync(recursive: true));

  group('Activity, the list', () {
    both('the history, its groups closed, and its foot', (tester, rig) async {
      rig.seed();
      await rig.openActivity(tester);
      await rig.shot(tester, 'activity');
      await rig.toggle(tester, 'five');
      await rig.shot(tester, 'activity-collapsed');
      if (await rig.toFoot(tester, rig.inHistory)) {
        await rig.shot(tester, 'activity-end');
      }
    });

    for (final (ending, dark, language) in const [
      ('dark', true, 'en'),
      ('russian', false, 'ru'),
      ('serbian', false, 'sr'),
    ]) {
      both('the history, $ending', dark: dark, language: language, (
        tester,
        rig,
      ) async {
        rig.seed();
        await rig.openActivity(tester);
        await rig.shot(tester, 'activity-$ending');
      });
    }

    for (final (ending, size) in const [
      ('compact', Stage.compact),
      ('wide', Stage.wide),
    ]) {
      both('the history and a record, $ending', on: [On.mac], size: size, (
        tester,
        rig,
      ) async {
        rig.seed();
        await rig.openActivity(tester);
        await rig.shot(tester, 'activity-$ending');
        await rig.toggle(tester, 'in');
        await rig.openFile(tester, 'in', 0);
        await rig.shot(tester, 'activity-record-$ending');
      });
    }

    both('without small pictures of photos', thumbnails: false, (
      tester,
      rig,
    ) async {
      rig.seed();
      await rig.openActivity(tester);
      await rig.shot(tester, 'activity-no-thumbnails');
    });

    both('nothing yet', (tester, rig) async {
      await rig.openActivity(tester);
      await rig.shot(tester, 'activity-empty');
    });

    both('it cannot be read', (tester, rig) async {
      final broken = Activity(store: null, circle: () => 'aaaaaaaaaaaaaaaa');
      addTearDown(broken.dispose);
      rig.app.activity = broken;
      await rig.openActivity(tester);
      await rig.shot(tester, 'activity-unread');
    });

    both('Sent and Received', (tester, rig) async {
      rig.seed();
      await rig.openActivity(tester);
      await rig.way(tester, rig.app.strings.activitySent);
      await rig.shot(tester, 'activity-sent');
      await rig.way(tester, rig.app.strings.activityReceived);
      await rig.shot(tester, 'activity-received');
    });

    both('a search, and one that finds nothing', (tester, rig) async {
      rig.seed();
      await rig.openActivity(tester);
      await tester.enterText(rig.key('activity-search'), 'Lake');
      await rig.shot(tester, 'activity-search');
      await tester.enterText(rig.key('activity-search'), 'Invoice');
      await rig.shot(tester, 'activity-search-none');
    });

    both('the filter, and the list it leaves', (tester, rig) async {
      rig.seed();
      await rig.openActivity(tester);
      await rig.tap(tester, rig.key('activity-filter'));
      await rig.tap(tester, rig.key('filter-peer-${_ipad.id}'));
      await rig.tap(tester, rig.key('filter-${ActivityCategory.media.name}'));
      await rig.shot(tester, 'activity-filter');
      await rig.tap(tester, rig.key('filter-apply'));
      await rig.shot(tester, 'activity-filtered');
    });

    both('with a link open: what runs stands over the list', (
      tester,
      rig,
    ) async {
      rig.seed();
      await rig.open(tester);
      await rig.share(tester);
      rig.links.hide();
      await rig.stage.settle(tester);
      await rig.tap(
        tester,
        rig.key(rig.phone ? 'home-activity' : 'bar-activity'),
      );
      await rig.shot(tester, 'activity-running');
    });
  });

  group('Activity, a record', () {
    /// The history, and the file at [place] of the transfer [name] opened
    /// from the list: a transfer of several files is opened first.
    Future<void> read(
      WidgetTester tester,
      Rig rig,
      String name, [
      int? place,
    ]) async {
      await rig.openActivity(tester);
      if (place == null) return rig.openRecord(tester, name);
      if (name != 'five') await rig.toggle(tester, name);
      await rig.openFile(tester, name, place);
    }

    both('a photo that arrived', (tester, rig) async {
      rig.seed();
      await read(tester, rig, 'in', 0);
      await rig.shots(tester, 'activity-record', rig.inRecord);
    });

    both('a photo that arrived, dark', dark: true, (tester, rig) async {
      rig.seed();
      await read(tester, rig, 'in', 0);
      await rig.shot(tester, 'activity-record-dark');
    });

    // On the Mac the history opens with this one beside it.
    both('a photo that was sent', on: [On.phone], (tester, rig) async {
      rig.seed();
      await read(tester, rig, 'five', 0);
      await rig.shots(tester, 'activity-record-sent', rig.inRecord);
    });

    both('a file that it could not open', (tester, rig) async {
      rig.seed();
      rig.app.fakeShell.opens = false;
      await read(tester, rig, 'in', 0);
      await rig.tap(tester, rig.key('activity-view'));
      await rig.toFoot(tester, rig.inRecord);
      await rig.shot(tester, 'activity-record-cant-open');
    });

    both('a film of a transfer, and the whole transfer', (tester, rig) async {
      rig.seed();
      await read(tester, rig, 'five', 2);
      await rig.shots(tester, 'activity-record-film', rig.inRecord);
      await rig.tap(tester, rig.key('activity-view-all'));
      await rig.shots(tester, 'activity-transfer', rig.key('activity-all-0'));
    });

    both('a file that reached one of two devices', (tester, rig) async {
      rig.seed();
      await read(tester, rig, 'partial');
      await rig.shots(tester, 'activity-record-partial', rig.inRecord);
    });

    both('the same while that device is away', (tester, rig) async {
      rig.seed();
      rig.online([rig.first, _laptop]);
      await read(tester, rig, 'partial');
      await rig.shots(tester, 'activity-record-offline', rig.inRecord);
    });

    both('a file that was there already', (tester, rig) async {
      rig.seed();
      await read(tester, rig, 'folder', 2);
      await rig.shots(tester, 'activity-record-already-there', rig.inRecord);
    });

    both('a text', (tester, rig) async {
      rig.seed();
      await read(tester, rig, 'text');
      await rig.shots(tester, 'activity-record-text', rig.inRecord);
    });

    both('a file saved as a numbered copy', (tester, rig) async {
      rig.seed();
      await read(tester, rig, 'copy');
      await rig.shots(tester, 'activity-record-copy', rig.inRecord);
    });

    both('a file that is no longer here', (tester, rig) async {
      rig.seed();
      rig.onDisk.remove('${rig.saved}/Guide (2).pdf');
      await read(tester, rig, 'copy');
      await rig.shots(tester, 'activity-record-file-gone', rig.inRecord);
    });

    both('an original that is no longer here', (tester, rig) async {
      rig.seed();
      rig.onDisk.remove('${rig.trip}/Route.pdf');
      await read(tester, rig, 'partial');
      await rig.shots(tester, 'activity-record-original-gone', rig.inRecord);
    });

    both('a request that was declined here', (tester, rig) async {
      rig.seed();
      await rig.openActivity(tester);
      await rig.openRecord(tester, 'declined');
      await rig.shots(
        tester,
        'activity-transfer-declined',
        rig.key('activity-all-0'),
      );
      await rig.tap(tester, rig.key('activity-all-0'));
      await rig.shots(tester, 'activity-record-declined', rig.inRecord);
    });

    both('a file that found nobody', (tester, rig) async {
      rig.seed();
      await read(tester, rig, 'lost', 0);
      await rig.shots(tester, 'activity-record-not-sent', rig.inRecord);
    });

    both('a send that was stopped', (tester, rig) async {
      rig.seed();
      await read(tester, rig, 'stopped', 1);
      await rig.shots(tester, 'activity-record-stopped', rig.inRecord);
      await rig.tap(tester, rig.key('activity-view-all'));
      await rig.shots(
        tester,
        'activity-transfer-stopped',
        rig.key('activity-all-0'),
      );
    });

    both('a file of an auto-sync folder', (tester, rig) async {
      rig.seed();
      await read(tester, rig, 'sync', 0);
      await rig.shots(tester, 'activity-record-auto-sync', rig.inRecord);
    });

    both('a file that was shared by link', (tester, rig) async {
      rig.seed();
      await read(tester, rig, 'link', 0);
      await rig.shots(tester, 'activity-record-link', rig.inRecord);
    });

    both('a file the other device saved under another name', (
      tester,
      rig,
    ) async {
      rig.seed();
      rig._add(
        'renamed',
        ActivityDraft(
          key: 'renamed',
          at: rig._at(24, 9, 39),
          direction: ActivityDirection.sent,
          kind: ActivityKind.files,
          files: [
            ActivityDraftFile(
              item: '0',
              place: 0,
              name: 'Guide.pdf',
              bytes: _bytes('Guide.pdf'),
              localName: 'Guide.pdf',
              localPath: '${rig.trip}/Guide.pdf',
            ),
          ],
          outcomes: [
            ActivityDraftOutcome(
              item: '0',
              peer: rig.first,
              outcome: ActivityOutcome.delivered,
              savedAs: 'Guide (2).pdf',
            ),
          ],
        ),
      );
      await read(tester, rig, 'renamed');
      await rig.shots(tester, 'activity-record-saved-as', rig.inRecord);
    });

    both('a file that could not be saved here', (tester, rig) async {
      rig.seed();
      rig._add(
        'unsaved',
        transfer(
          'unsaved',
          rig._at(24, 9, 39),
          direction: ActivityDirection.received,
          peers: [_ipad],
          names: ['Sunset.mov'],
          size: [_trip['Sunset.mov']!],
          outcome: (_, _) => ActivityOutcome.notSaved,
        ),
      );
      await read(tester, rig, 'unsaved');
      await rig.shots(tester, 'activity-record-not-saved', rig.inRecord);
    });

    both('a stopped send of which an original is gone', (tester, rig) async {
      rig.seed();
      rig.onDisk.remove('${rig.trip}/Town.jpg');
      await rig.openActivity(tester);
      await rig.openRecord(tester, 'stopped');
      await rig.shots(
        tester,
        'activity-transfer-left-out',
        rig.key('activity-all-0'),
      );
    });

    both('a file for a device that was forgotten', (tester, rig) async {
      rig.seed();
      rig._add(
        'forgotten',
        transfer(
          'forgotten',
          rig._at(24, 9, 39),
          peers: [rig.first, const ActivityPeer('tab9', 'Tablet')],
          names: ['Guide.pdf'],
          size: [0.8],
          dir: rig.trip,
          outcome: (_, peer) => peer == rig.first
              ? ActivityOutcome.delivered
              : ActivityOutcome.notSent,
          why: (_, peer) => peer == rig.first ? null : ActivityWhy.notFound,
        ),
      );
      await read(tester, rig, 'forgotten');
      await rig.shots(tester, 'activity-record-forgotten', rig.inRecord);
    });
  });

  group('Activity, sending again', () {
    /// The review of a retry of Route.pdf for iPad, as the controller
    /// would show it: checked and ready, or waiting for iPad.
    SendView review(Rig rig, {required bool away}) => SendView(
      targets: const ['iPad'],
      files: [FileView(name: 'Route.pdf', bytes: _bytes('Route.pdf'))],
      phase: SendPhase.choosing,
      retryOf: rig.ids['partial'],
      awaited: away ? const ['iPad'] : const [],
      draft: Object(),
      check: CheckView(
        devices: [
          DeviceCheckView(
            id: _ipad.id,
            name: _ipad.name,
            state: away ? DeviceCheckState.offline : DeviceCheckState.done,
            findings: [
              away ? FileFinding.pending : const FileFinding(Finding.fresh),
            ],
            sizes: [_bytes('Route.pdf')],
            names: const ['Route.pdf'],
          ),
        ],
      ),
    );

    for (final away in [false, true]) {
      both('the review of a retry${away ? ', its device away' : ''}', (
        tester,
        rig,
      ) async {
        rig.seed();
        rig.send.whenPrepared = () => rig.send.show(review(rig, away: away));
        await rig.openActivity(tester);
        await rig.openRecord(tester, 'partial');
        await rig.tap(tester, rig.key('activity-retry'));
        await rig.shot(tester, 'activity-retry${away ? '-offline' : ''}');
      });
    }
  });

  group('Activity history, in Settings', () {
    both('the page, the question and a clearing that failed', (
      tester,
      rig,
    ) async {
      rig.seed();
      await rig.openAppSettings(tester);
      await rig.tap(tester, rig.key('app-activity-history'));
      await rig.shot(tester, 'activity-history');
      await rig.tap(tester, rig.key('privacy-clear'));
      await rig.shot(tester, 'activity-clear');
    });

    both('a clearing that failed', (tester, rig) async {
      final broken = Activity(store: null, circle: () => 'aaaaaaaaaaaaaaaa');
      addTearDown(broken.dispose);
      rig.app.activity = broken;
      await rig.openAppSettings(tester);
      await rig.tap(tester, rig.key('app-activity-history'));
      await rig.tap(tester, rig.key('privacy-clear'));
      await rig.tap(tester, find.text(rig.app.strings.clearHistory).last);
      await rig.toFoot(tester, find.byType(PrefsSwitch));
      await rig.shot(tester, 'activity-clear-failed');
    });
  });

  group('Sharing by link', () {
    // How it works is said on the page of a link since 2026-12-25: Home
    // has no "i" beside the button.
    both('the button on Home', (tester, rig) async {
      await rig.open(tester);
      await rig.shot(tester, 'link-home');
    });

    // A computer opens its chooser at once: it has no such page.
    both('what to share', on: [On.phone], (tester, rig) async {
      await rig.open(tester);
      await rig.tap(tester, rig.key('action-link'));
      await rig.shot(tester, 'link-choose');
    });

    both('while the link is made', (tester, rig) async {
      rig.doors.hold = Completer<void>();
      await rig.open(tester);
      await rig.share(tester, wait: false);
      await rig.shot(tester, 'link-opening');
    });

    both('an open link from nobody yet to all downloaded', (tester, rig) async {
      await rig.open(tester);
      await rig.share(tester);
      await rig.shots(tester, 'link', rig.inLink);
      await rig.toTop(tester, rig.inLink);
      await rig.tell(tester, const [LinkOpened(1)]);
      await rig.shot(tester, 'link-opened');
      await rig.tell(tester, const [
        LinkGiven(1, 0),
        LinkGiving(1, 1, 19800000),
      ]);
      await rig.shots(tester, 'link-downloading', rig.inLink);
      await rig.toTop(tester, rig.inLink);
      await rig.tell(tester, const [LinkGiven(1, 1), LinkGiven(1, 2)]);
      await rig.shots(tester, 'link-done', rig.inLink);
    });

    both('a download broke off, and a file was changed', (tester, rig) async {
      await rig.open(tester);
      await rig.share(tester);
      await rig.tell(tester, const [
        LinkOpened(1),
        LinkGiven(1, 0),
        LinkGiving(1, 1, 12000000),
        LinkBroken(1, 1),
        LinkFileGone(2),
      ]);
      await rig.shots(tester, 'link-some', rig.inLink);
    });

    both('the link was copied', (tester, rig) async {
      await rig.open(tester);
      await rig.share(tester);
      await rig.tap(tester, rig.key('link-copy'));
      await rig.shot(tester, 'link-copied');
    });

    both('a wrong code was typed', (tester, rig) async {
      await rig.open(tester);
      await rig.share(tester);
      await rig.tell(tester, const [LinkWrongCode(3)]);
      await rig.shot(tester, 'link-wrong-code');
    });

    for (final (ending, dark, language) in const [
      ('dark', true, 'en'),
      ('russian', false, 'ru'),
      ('serbian', false, 'sr'),
    ]) {
      both('an open link, $ending', dark: dark, language: language, (
        tester,
        rig,
      ) async {
        await rig.open(tester);
        await rig.share(tester);
        await rig.shot(tester, 'link-$ending');
      });
    }

    both('this device has another address, or none', (tester, rig) async {
      await rig.open(tester);
      await rig.share(tester);
      rig.addresses = [const LocalAddress('192.168.1.77', 'en0', NetKind.wifi)];
      await rig.lookAround(tester);
      await rig.shot(tester, 'link-moved');
      rig.addresses = [];
      await rig.lookAround(tester);
      await rig.shot(tester, 'link-offline');
    });

    both('with a VPN on', (tester, rig) async {
      rig.addresses = [
        _wifi,
        const LocalAddress('10.8.0.2', 'utun4', NetKind.vpn),
      ];
      await rig.open(tester);
      await rig.share(tester);
      await rig.shot(tester, 'link-vpn');
    });

    both('the hour is over', (tester, rig) async {
      await rig.open(tester);
      await rig.share(tester);
      await rig.tell(tester, const [
        LinkOpened(1),
        LinkGiven(1, 0),
        LinkGiving(1, 1, 31000000),
        LinkOver(LinkEnd.expired),
      ]);
      await rig.shot(tester, 'link-closed-downloading');
      await rig.tell(tester, const [LinkBroken(1, 1)]);
      await rig.shot(tester, 'link-closed');
    });

    both('five wrong codes', (tester, rig) async {
      await rig.open(tester);
      await rig.share(tester);
      await rig.tell(tester, const [
        LinkWrongCode(0),
        LinkOver(LinkEnd.tooManyTries),
      ]);
      await rig.shot(tester, 'link-closed-tries');
    });

    both('no network to share on', (tester, rig) async {
      rig.addresses = [];
      await rig.open(tester);
      await rig.share(tester);
      await rig.shot(tester, 'link-failed');
    });

    both('the files are gone, and something else went wrong', (
      tester,
      rig,
    ) async {
      await rig.open(tester);
      await rig.share(
        tester,
        files: [PickedFile(File('${rig.trip}/Notes.txt'))],
      );
      await rig.shot(tester, 'link-failed-files');
      await rig.tap(tester, find.text(rig.app.strings.cancel));
      rig.doors.fails = StateError('no port');
      await rig.share(tester);
      await rig.shot(tester, 'link-failed-error');
    });

    both('the panel on Home', (tester, rig) async {
      await rig.open(tester);
      await rig.share(tester);
      rig.links.hide();
      await rig.shot(tester, 'link-panel');
      await rig.tell(tester, const [
        LinkOpened(1),
        LinkGiven(1, 0),
        LinkGiving(1, 1, 19800000),
      ]);
      await rig.shot(tester, 'link-panel-downloading');
      await rig.tell(tester, const [
        LinkBroken(1, 1),
        LinkOver(LinkEnd.expired),
      ]);
      await rig.shot(tester, 'link-panel-closed');
    });

    both('the review asks before it closes an open link', (tester, rig) async {
      await rig.open(tester);
      await rig.share(tester);
      rig.links.hide();
      rig.send.show(
        SendView(
          targets: [rig.first.name, _ipad.name],
          phase: SendPhase.choosing,
          files: [
            for (final name in ['Town.jpg', 'Guide.pdf'])
              FileView(name: name, bytes: _bytes(name)),
          ],
        ),
      );
      rig.send.drafted = [
        for (final name in ['Town.jpg', 'Guide.pdf'])
          PickedFile(File('${rig.trip}/$name')),
      ];
      await rig.stage.settle(tester);
      await rig.tap(tester, rig.key('review-by-link'));
      await rig.shot(tester, 'link-replace');
    });
  });
}
