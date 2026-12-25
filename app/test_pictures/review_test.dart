/// Paints "Review before sending" in every state it has, for the Android
/// phone and for the Mac: `android-review*.png` and `mac-review*.png`.
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity.dart';
import 'package:screensync/src/duplicate_check.dart';
import 'package:screensync/src/link_share.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/sync_arrival.dart';
import 'package:screensync/src/sync_manager.dart';
import 'package:screensync/src/sync_parts.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync_protocol/protocol.dart';

import '../test/activity_samples.dart' show History, transfer;
import '../test/fakes.dart';
import '../test/review_samples.dart';
import '../test/sync_fakes.dart';
import 'stage.dart';

const laptop = Peer(id: 'aaaaaaaaaaaaaa04', name: 'Windows laptop');

/// Where the sample folder Trip lies for the test: small coloured
/// pictures made here, never anybody's photos.
late Directory _samples;

/// The pictures "the system makes" of the two films, by their paths.
final _films = <String, Uint8List>{};

/// A small landscape in the colours of [n]: a sky, a sun, hills, water.
Future<Uint8List> _landscape(int n) async {
  const skies = [
    (Color(0xFF7FC4F2), Color(0xFFE4F3FF)),
    (Color(0xFFF29A6B), Color(0xFFFFE2B8)),
    (Color(0xFF6C8FE8), Color(0xFFCDE0FF)),
    (Color(0xFF58B8A6), Color(0xFFDFF5EC)),
    (Color(0xFF8E7BE0), Color(0xFFF3D6F0)),
    (Color(0xFFE0A23F), Color(0xFFFFF0C2)),
  ];
  const grounds = [
    (Color(0xFF3F8F6B), Color(0xFF2B6FA8)),
    (Color(0xFF7A4A6B), Color(0xFF3B4C8C)),
    (Color(0xFF4F7FB0), Color(0xFF2F5F96)),
    (Color(0xFF2F7F5F), Color(0xFF3C9FB0)),
    (Color(0xFF5B4FA0), Color(0xFF34407F)),
    (Color(0xFF9C6B3F), Color(0xFF6F8F4F)),
  ];
  const w = 480.0;
  const h = 360.0;
  final (top, low) = skies[n % skies.length];
  final (hill, water) = grounds[n % grounds.length];
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, w, h),
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, h * 0.7), [
        top,
        low,
      ]),
  );
  canvas.drawCircle(
    Offset(w * (0.25 + 0.1 * (n % 5)), h * 0.3),
    34,
    Paint()..color = const Color(0xFFFFF6D6),
  );
  final far = Path()
    ..moveTo(0, h * 0.62)
    ..quadraticBezierTo(w * 0.25, h * (0.36 + 0.03 * (n % 3)), w * 0.5, h * 0.6)
    ..quadraticBezierTo(w * 0.75, h * (0.42 + 0.04 * (n % 4)), w, h * 0.56)
    ..lineTo(w, h)
    ..lineTo(0, h)
    ..close();
  canvas.drawPath(far, Paint()..color = hill.withValues(alpha: 0.75));
  final near = Path()
    ..moveTo(0, h * 0.74)
    ..quadraticBezierTo(w * 0.3, h * 0.58, w * 0.62, h * 0.76)
    ..quadraticBezierTo(w * 0.82, h * 0.84, w, h * 0.7)
    ..lineTo(w, h)
    ..lineTo(0, h)
    ..close();
  canvas.drawPath(near, Paint()..color = hill);
  canvas.drawRect(
    const Rect.fromLTWH(0, h * 0.84, w, h * 0.16),
    Paint()..color = water,
  );
  final image = await recorder.endRecording().toImage(w.round(), h.round());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

/// Makes the sample folder: a real small JPEG for every photo, an empty
/// file for a film (its picture is the fake shell's to give) and for a
/// document.
Future<void> _makeSamples() async {
  _samples = Directory.systemTemp.createTempSync('review-pictures');
  for (final (n, file) in tripFiles.indexed) {
    final path = '${_samples.path}/${file.path}';
    File(path).createSync(recursive: true);
    if (file.name.endsWith('.pdf')) continue;
    final png = File('${_samples.path}/$n.png')
      ..writeAsBytesSync(await _landscape(n));
    final jpeg = file.name.endsWith('.jpg') ? path : '${_samples.path}/$n.jpg';
    final made = await Process.run('/usr/bin/sips', [
      '-s',
      'format',
      'jpeg',
      png.path,
      '--out',
      jpeg,
    ]);
    if (made.exitCode != 0) throw StateError('no JPEG: ${made.stderr}');
    if (jpeg != path) _films[path] = File(jpeg).readAsBytesSync();
  }
}

/// The day each file of Trip was changed: the days of the trip, and the
/// two documents before it.
const _days = {
  'Coast.mov': (20, 10, 14),
  'Sunset.mov': (21, 19, 2),
  'Beach.jpg': (20, 15, 40),
  'Lake.jpg': (21, 11, 25),
  'Route.pdf': (18, 21, 5),
  'Trail.jpg': (22, 9, 48),
  'Town.jpg': (22, 16, 30),
  'Guide.pdf': (17, 20, 12),
};

/// The folder Trip as it was chosen: each file with the day it was
/// changed and where it lies, for its small picture.
List<FileView> get _trip => [
  for (final file in tripFiles)
    FileView(
      name: file.name,
      bytes: file.bytes,
      folder: file.folder,
      modified: switch (_days[file.name]!) {
        (final day, final hour, final minute) => DateTime(
          2026,
          11,
          day,
          hour,
          minute,
        ),
      },
      source: '${_samples.path}/${file.path}',
    ),
];

/// Photos and films chosen one by one, as the system's chooser gives
/// them: none lies in a folder. With [documents], the two documents too.
List<FileView> _loose({bool documents = false}) => [
  for (final file in _trip)
    if (documents || !file.name.endsWith('.pdf'))
      FileView(
        name: file.name,
        bytes: file.bytes,
        modified: file.modified,
        source: file.source,
      ),
];

const _studio = Peer(id: 'aaaaaaaaaaaaaa05', name: 'Studio');
const _all = {0, 1, 2, 3, 4, 5, 6, 7};

/// One review on a phone or on the Mac, with everything the real app has
/// around it: sharing by link, auto-sync folders, the devices it knows.
class _Review {
  _Review(
    this.phone, {
    bool dark = false,
    String? language,
    Size window = Stage.usual,
  }) : app = FakeApp(),
       manager = FakeManager(),
       stage = phone ? Stage.phone() : Stage.mac(size: window) {
    app.current = look(
      app.current.copyWith(
        name: phone ? 'Pixel 8' : 'MacBook Pro',
        folder: phone
            ? '/storage/emulated/0/Download/File Syncer'
            : '/Users/me/Documents/File Syncer',
      ),
      dark: dark,
      language: language,
    );
    app.fakeShell
      ..sendsMedia = phone
      ..listsRecent = !phone
      ..pictures.addAll(_films);
    app.links = LinkShare(app: app);
    send = FakeSend(app);
    addTearDown(send.dispose);
    // What kind each device is: its picture by its name.
    app
      ..sawDevice(first, type: firstType)
      ..sawDevice(ipad, type: DeviceType.tablet)
      ..sawDevice(laptop, type: DeviceType.pc);
    // Trip as auto-sync counts it.
    manager.measured = const SyncCount(8, 1212 * mb);
  }

  final bool phone;
  final FakeApp app;
  final FakeManager manager;
  final Stage stage;
  late final FakeSend send;

  /// The device the files are for: the Mac from the phone, the phone
  /// from the Mac. The second one is the iPad.
  Peer get first => phone ? macbook : pixel;
  DeviceType get firstType => phone ? DeviceType.pc : DeviceType.phone;

  String get home => phone ? '' : '/Users/me';

  /// Where the folder Trip "lies" on this device.
  String get tripFolder =>
      phone ? '/storage/emulated/0/DCIM/Trip' : '/Users/me/Pictures/Trip';

  Future<void> open(WidgetTester tester) => stage.open(
    tester,
    app: app,
    // A navigator of its own, so that the pages are under auto-sync as
    // in the app, where it stands over everything.
    home: AutoSyncScope(
      manager: manager,
      incoming: incomingOf(app, canOpen: !phone),
      news: SyncNews(),
      home: home,
      child: Navigator(
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => PopupHost(
            app: app,
            send: send,
            home: home,
            child: const Scaffold(),
          ),
        ),
      ),
    ),
  );

  /// What the check found on the first device: by default it has the
  /// five first files of Trip.
  DeviceCheckView one({
    List<FileView>? files,
    Set<int> matches = const {0, 1, 2, 3, 4},
    Set<int> different = const {},
    Set<int> unverified = const {},
    DeviceCheckState? state,
    bool copies = false,
    int checked = 0,
    int? current,
  }) => checkedDevice(
    first.id,
    first.name,
    files: files ?? _trip,
    matches: matches,
    different: different,
    unverified: unverified,
    state: state,
    copies: copies,
    checked: checked,
    current: current,
  );

  /// What it found on the iPad: Sunset.mov and Town.jpg are there.
  DeviceCheckView pad({
    List<FileView>? files,
    Set<int> matches = const {1, 6},
    DeviceCheckState? state,
    bool copies = false,
    int checked = 0,
    int? current,
  }) => checkedDevice(
    ipad.id,
    ipad.name,
    files: files ?? _trip,
    matches: matches,
    state: state,
    copies: copies,
    checked: checked,
    current: current,
  );

  /// Shows the list [devices] were asked about: the whole folder Trip,
  /// which can be copied by itself from now on, or [files], which
  /// cannot. [away]: the devices that are not there now.
  Future<void> show(
    WidgetTester tester,
    List<DeviceCheckView> devices, {
    List<FileView>? files,
    bool changed = false,
    List<String> mayLoseFolders = const [],
    PickSource source = PickSource.folder,
    Set<String> away = const {},
    bool outdated = false,
    int? retryOf,
    List<String> awaited = const [],
  }) async {
    final list = files ?? _trip;
    send
      ..folderOfDraft = files == null ? tripFolder : null
      ..targetsOfDraft = [
        for (final device in devices)
          SavedDevice(id: device.id, name: device.name),
      ]
      ..rows = [
        for (final (peer, type, minutes) in [
          (first, firstType, 3),
          (ipad, DeviceType.tablet, 3),
          (laptop, DeviceType.pc, 12),
        ])
          DeviceChoice(
            SavedDevice(id: peer.id, name: peer.name),
            found: peer != laptop && !away.contains(peer.id),
            chosen: devices.any((device) => device.id == peer.id),
            type: type,
            lastSeen: app.now().subtract(Duration(minutes: minutes)),
          ),
        if (outdated)
          DeviceChoice(
            SavedDevice(id: _studio.id, name: _studio.name),
            found: true,
            chosen: false,
            outdated: true,
            type: DeviceType.pc,
          ),
      ];
    send.show(
      SendView(
        draft: 'first',
        targets: [for (final device in devices) device.name],
        phase: SendPhase.choosing,
        files: [
          for (final (i, file) in list.indexed)
            FileView(
              name: file.name,
              bytes: file.bytes,
              folder: file.folder,
              index: i,
              modified: file.modified,
              source: file.source,
            ),
        ],
        source: source,
        mayLoseFolders: mayLoseFolders,
        check: CheckView(devices: devices, sourcesChanged: changed),
        retryOf: retryOf,
        awaited: awaited,
      ),
    );
    await settle(tester);
  }

  /// Lets a page come and its small pictures be read: a photo is read
  /// from its file on the real clock, a step at a time.
  Future<void> settle(WidgetTester tester) async {
    await stage.settle(tester);
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Taps what [finder] finds. With [reach] the page is moved first, for
  /// what lies under the foot; a list is never moved for a tap, so that
  /// the picture after it starts at its top.
  Future<void> tap(
    WidgetTester tester,
    Finder finder, {
    bool reach = false,
  }) async {
    if (reach) {
      await tester.ensureVisible(finder.first);
      await tester.pump();
    }
    await tester.tap(finder.first);
    await settle(tester);
  }

  /// Takes the picture [name]; with [end] also `<name>-end`, of the
  /// foot of a page that is longer than the screen.
  Future<void> shot(
    WidgetTester tester,
    String name, {
    bool end = false,
  }) async {
    await stage.shot(tester, name);
    if (end && await stage.toEnd(tester)) {
      await stage.shot(tester, '$name-end');
    }
  }
}

Finder _key(String name) => find.byKey(ValueKey(name));

void main() {
  setUpAll(() async {
    await loadPaintFonts();
    await _makeSamples();
  });
  tearDownAll(() => _samples.deleteSync(recursive: true));

  for (final phone in [true, false]) {
    final on = phone ? 'phone' : 'Mac';

    /// A review that is opened and shows what [devices] makes of it.
    Future<_Review> review(
      WidgetTester tester,
      List<DeviceCheckView> Function(_Review r) devices, {
      bool dark = false,
      String? language,
      Size window = Stage.usual,
      List<FileView>? files,
      bool changed = false,
      List<String> Function(_Review r)? mayLoseFolders,
      PickSource source = PickSource.folder,
      Set<String> away = const {},
      bool outdated = false,
      bool running = false,
    }) async {
      final r = _Review(phone, dark: dark, language: language, window: window);
      r.send.busySending = running;
      await r.open(tester);
      await r.show(
        tester,
        devices(r),
        files: files,
        changed: changed,
        mayLoseFolders: mayLoseFolders?.call(r) ?? const [],
        source: source,
        away: away,
        outdated: outdated,
      );
      return r;
    }

    // The example: three new files, five that are there.

    scene('the review, $on', (tester) async {
      final r = await review(tester, (r) => [r.one()]);
      await r.shot(tester, 'review', end: true);
    });

    for (final (ending, dark, language) in [
      ('dark', true, null),
      ('russian', false, 'ru'),
      ('serbian', false, 'sr'),
    ]) {
      scene('the review, $ending, $on', (tester) async {
        final r = await review(
          tester,
          (r) => [r.one()],
          dark: dark,
          language: language,
        );
        await r.shot(tester, 'review-$ending', end: true);
      });
    }

    if (!phone) {
      for (final (ending, window) in [
        ('compact', Stage.compact),
        ('wide', Stage.wide),
      ]) {
        scene('the review, $ending, $on', (tester) async {
          final r = await review(tester, (r) => [r.one()], window: window);
          await r.shot(tester, 'review-$ending', end: true);
        });
        scene('two devices, $ending, $on', (tester) async {
          final r = await review(
            tester,
            (r) => [r.one(), r.pad()],
            window: window,
          );
          await r.shot(tester, 'review-two-$ending', end: true);
        });
      }
    }

    scene('checking, $on', (tester) async {
      final r = await review(
        tester,
        (r) => [
          r.one(state: DeviceCheckState.checking, checked: 3, current: 3),
        ],
      );
      await r.shot(tester, 'review-checking');
    });

    scene('copies asked for, $on', (tester) async {
      final r = await review(tester, (r) => [r.one(copies: true)]);
      await r.shot(tester, 'review-copies');
    });

    scene('all new, $on', (tester) async {
      final r = await review(tester, (r) => [r.one(matches: {})]);
      await r.shot(tester, 'review-new');
    });

    scene('everything is there, $on', (tester) async {
      final r = await review(tester, (r) => [r.one(matches: _all)]);
      await r.shot(tester, 'review-all-there');
    });

    scene('everything is there, as copies, $on', (tester) async {
      final r = await review(
        tester,
        (r) => [r.one(matches: _all, copies: true)],
      );
      await r.shot(tester, 'review-all-there-copies');
    });

    scene('one file that is there, $on', (tester) async {
      final file = _loose().sublist(0, 1);
      final r = await review(
        tester,
        (r) => [
          r.one(files: file, matches: {0}),
        ],
        files: file,
        source: PickSource.files,
      );
      await r.shot(tester, 'review-one-file');
    });

    scene('could not check, $on', (tester) async {
      final r = await review(
        tester,
        (r) => [
          r.one(matches: {0, 1, 2}, unverified: {3, 4}),
        ],
      );
      await r.shot(tester, 'review-unverified');
      await r.tap(tester, find.text('Couldn’t check 2 files'));
      await r.shot(tester, 'review-unverified-files');
    });

    scene('could not check one file, $on', (tester) async {
      final r = await review(
        tester,
        (r) => [
          r.one(matches: {0, 1, 2, 3}, unverified: {4}),
        ],
      );
      await r.shot(tester, 'review-unverified-one');
    });

    scene('another version is there, $on', (tester) async {
      final r = await review(
        tester,
        (r) => [
          r.one(matches: {0, 1}, different: {2, 3}),
        ],
      );
      await r.shot(tester, 'review-different');
    });

    scene('a device that cannot check, $on', (tester) async {
      final r = await review(
        tester,
        (r) => [r.one(state: DeviceCheckState.cannotCheck)],
        mayLoseFolders: (r) => [r.first.name],
      );
      await r.shot(tester, 'review-cannot-check');
    });

    scene('a file changed, $on', (tester) async {
      final r = await review(tester, (r) => [r.one()], changed: true);
      await r.shot(tester, 'review-changed');
    });

    scene('another transfer runs, $on', (tester) async {
      final r = await review(tester, (r) => [r.one()], running: true);
      await r.shot(tester, 'review-waits');
    });

    scene('nothing selected, $on', (tester) async {
      final r = _Review(phone);
      await r.open(tester);
      r.send.show(
        SendView(
          draft: 'first',
          targets: [r.first.name],
          phase: SendPhase.choosing,
          files: const [],
        ),
      );
      await r.settle(tester);
      await r.shot(tester, 'review-empty');
    });

    // Several devices.

    scene('two devices, $on', (tester) async {
      final r = await review(tester, (r) => [r.one(), r.pad()]);
      await r.shot(tester, 'review-two', end: true);
    });

    scene('two devices, dark, $on', (tester) async {
      final r = await review(tester, (r) => [r.one(), r.pad()], dark: true);
      await r.shot(tester, 'review-two-dark', end: true);
    });

    scene('two devices, one away, $on', (tester) async {
      final r = await review(
        tester,
        (r) => [r.one(), r.pad(state: DeviceCheckState.offline)],
        away: {ipad.id},
      );
      await r.shot(tester, 'review-offline', end: true);
    });

    scene('two devices, one still asked, $on', (tester) async {
      final r = await review(
        tester,
        (r) => [
          r.one(),
          r.pad(state: DeviceCheckState.checking, checked: 5, current: 5),
        ],
      );
      await r.shot(tester, 'review-two-checking', end: true);
    });

    scene('two devices, copies for one, $on', (tester) async {
      final r = await review(tester, (r) => [r.one(), r.pad(copies: true)]);
      await r.shot(tester, 'review-two-copies', end: true);
    });

    scene('two devices, one has everything, $on', (tester) async {
      final r = await review(tester, (r) => [r.one(matches: _all), r.pad()]);
      await r.shot(tester, 'review-two-up-to-date', end: true);
    });

    // Behind the cards.

    scene('the lists behind the cards, $on', (tester) async {
      final r = await review(tester, (r) => [r.one()]);
      await r.tap(tester, _key('new-${r.first.id}'));
      await r.shot(tester, 'review-new-files');
      await r.tap(tester, _key('back-to-review'));
      await r.tap(tester, _key('match-${r.first.id}'));
      await r.shot(tester, 'review-already-there');
    });

    scene('the files that are there, as copies, $on', (tester) async {
      final r = await review(tester, (r) => [r.one(copies: true)]);
      await r.tap(tester, _key('match-${r.first.id}'));
      await r.shot(tester, 'review-already-there-copies');
    });

    // Edit selection.

    scene('Edit selection, $on', (tester) async {
      final r = await review(tester, (r) => [r.one()]);
      await r.tap(tester, _key('edit-files'));
      await r.shot(tester, 'review-edit');
      await r.tap(tester, _key('sort-size'));
      await r.tap(tester, _key('pick-1'));
      await r.shot(tester, 'review-edit-sorted');
      // Select all, then Clear selection.
      await r.tap(tester, _key('sort-original'));
      await r.tap(tester, _key('select-all'));
      await r.tap(tester, _key('select-all'));
      await r.shot(tester, 'review-edit-none');
    });

    scene('Edit selection, dark, $on', (tester) async {
      final r = await review(tester, (r) => [r.one()], dark: true);
      await r.tap(tester, _key('edit-files'));
      await r.shot(tester, 'review-edit-dark');
    });

    scene('Edit selection, two devices, $on', (tester) async {
      final r = await review(tester, (r) => [r.one(), r.pad()]);
      await r.tap(tester, _key('edit-files'));
      await r.shot(tester, 'review-edit-two');
    });

    // Change devices.

    scene('Change devices, $on', (tester) async {
      final r = await review(tester, (r) => [r.one()]);
      await r.tap(tester, _key('change-devices'));
      await r.shot(tester, 'review-devices');
      await r.tap(tester, _key('review-device-${r.first.id}'));
      await r.shot(tester, 'review-devices-none');
    });

    scene('Change devices, one needs an update, $on', (tester) async {
      final r = await review(tester, (r) => [r.one()], outdated: true);
      await r.tap(tester, _key('change-devices'));
      await r.shot(tester, 'review-devices-outdated');
    });

    // Auto-sync this folder.

    scene('Auto-sync this folder, $on', (tester) async {
      final r = await review(tester, (r) => [r.one()]);
      await r.tap(tester, _key('review-auto-sync'), reach: true);
      await r.shot(tester, 'review-auto-sync', end: true);
    });

    // Loose files: photos and films on the phone, files on the Mac.

    scene('loose files, $on', (tester) async {
      final files = _loose(documents: !phone);
      final name = phone ? 'review-media' : 'review-files';
      final r = await review(
        tester,
        (r) => [
          r.one(files: files, matches: {0, 2}),
        ],
        files: files,
        source: phone ? PickSource.media : PickSource.files,
      );
      await r.shot(tester, name);
      await r.tap(tester, _key('new-${r.first.id}'));
      await r.tap(tester, _key('sort-date'));
      await r.shot(tester, '$name-new');
    });

    // Sending again from Activity.

    for (final offline in [false, true]) {
      scene('sending again${offline ? ', the device away' : ''}, $on', (
        tester,
      ) async {
        final r = _Review(phone);
        final history = History();
        r.app.activity = history.activity;
        final missed = _trip.sublist(5);
        final op = history.add(
          transfer(
            'trip',
            DateTime.utc(2026, 11, 29, 14, 20),
            kind: ActivityKind.folder,
            folder: 'Trip',
            names: [for (final file in missed) file.name],
            peers: [
              ActivityPeer(r.first.id, r.first.name),
              ActivityPeer(ipad.id, ipad.name),
            ],
            outcome: (_, peer) => peer.id == ipad.id
                ? ActivityOutcome.stopped
                : ActivityOutcome.delivered,
          ),
        );
        await r.open(tester);
        await r.show(
          tester,
          [
            r.pad(
              files: missed,
              matches: {},
              state: offline ? DeviceCheckState.offline : null,
            ),
          ],
          files: missed,
          source: PickSource.files,
          away: {if (offline) ipad.id},
          retryOf: op,
          awaited: [if (offline) ipad.name],
        );
        await r.shot(tester, 'review-again${offline ? '-offline' : ''}');
      });
    }
  }
}
