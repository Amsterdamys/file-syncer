/// The pictures of receiving and of the settings: the question about
/// incoming files, the page of what arrives, a text that arrived, the
/// three sections of the settings and the pages they open; for the
/// Android phone and the Mac, and what Windows and an iPhone have
/// otherwise.
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/file_names.dart';
import 'package:screensync/src/home_screen.dart';
import 'package:screensync/src/in_app.dart';
import 'package:screensync/src/journal.dart';
import 'package:screensync/src/link_share.dart';
import 'package:screensync/src/phone_settings.dart';
import 'package:screensync/src/phone_shell.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/settings_page.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/sync_arrival.dart';
import 'package:screensync/src/sync_incoming.dart';
import 'package:screensync/src/sync_parts.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfers_page.dart';
import 'package:screensync/src/updater.dart';
import 'package:screensync/src/window.dart';
import 'package:screensync_protocol/protocol.dart';

import '../test/fakes.dart';
import '../test/link_fakes.dart';
import '../test/sync_fakes.dart'
    show
        FakeManager,
        asks,
        dest,
        incomingOf,
        ipad,
        macbook,
        pixel,
        ruleB,
        ruleView;
import '../test/transfer_samples.dart' show midway;
import 'stage.dart';

/// The systems the pictures are painted for.
enum On { android, iphone, mac, windows }

const int _mb = 1000 * 1000;

/// The moment the pictures are taken at.
final _now = DateTime(2026, 12, 24, 9, 41);

/// Where the scenes keep what they need on the disk: the small photos
/// that "arrived", and a log to copy.
final Directory _work = Directory('$picturesOut/../work/settings');

/// Says "Version 2.7.0" and what a test tells it to say beside the
/// button; it looks for nothing.
class PaintUpdater extends Updater {
  PaintUpdater({required super.system, bool canInstall = true})
    : super(
        latest: () async => null,
        download: (info, file, {progress, stopped}) async => null,
        install: canInstall ? (_) async => true : null,
        enabled: () => true,
        checkedAt: () => null,
        saveChecked: (_) async {},
        offered: () => null,
        saveOffered: (_, _) async {},
        log: (_) {},
      );

  UpdateNote said = UpdateNote.none;

  @override
  UpdateNote get note => said;

  @override
  Future<void> checkNow() async {}

  @override
  Future<void> cameToFront() async {}

  void say(UpdateNote note) {
    said = note;
    notifyListeners();
  }
}

/// One device with everything the real app gives its screens: the
/// settings, the search, the updater, auto-sync, links and the log.
class Bench {
  Bench(this.on, {bool dark = false, String language = 'en'}) {
    app = switch (on) {
      On.android => FakeApp(),
      On.iphone => FakeApp(apple: 'iPhone'),
      On.mac => FakeApp(),
      On.windows => FakeApp(windows: true),
    };
    // An Android phone and an iPhone have Media and no Recent files; a
    // computer the other way round.
    app.fakeShell
      ..sendsMedia = phone
      ..listsRecent = !phone;
    // Files can be dragged onto a computer's window.
    if (!phone) app.fakeShell.drops = FileDrops((_) {});
    app.current = look(
      app.current.copyWith(
        name: switch (on) {
          On.android => 'Pixel 8',
          On.iphone => 'iPhone',
          On.mac => 'MacBook Pro',
          On.windows => 'Windows laptop',
        },
        folder: switch (on) {
          On.android => kPhoneFolder,
          On.iphone => '/var/mobile/Containers/Data/Application/NOW/Documents',
          On.mac => '/Users/me/Documents/File Syncer',
          On.windows => r'C:\Users\me\Documents\File Syncer',
        },
        background: on != On.iphone,
        deviceType: phone ? DeviceType.phone : DeviceType.pc,
      ),
      dark: dark,
      language: language,
    );
    send = FakeSend(app, connection: quietTools(), now: () => _now);
    addTearDown(send.dispose);
    joiner = FakeJoiner(app);
    updater = switch (on) {
      On.android => PaintUpdater(system: 'android'),
      On.iphone => null,
      On.mac => PaintUpdater(system: 'macos', canInstall: false),
      On.windows => PaintUpdater(system: 'windows'),
    };
    if (updater case final updater?) addTearDown(updater.dispose);
    manager = FakeManager()..source = on != On.iphone;
    incoming = incomingOf(app, canOpen: !phone);
    app.links = LinkShare(
      app: app,
      page: () async => (page: '', policy: ''),
      open: FakeDoors().open,
      addresses: () async => const [],
      now: () => _now,
      lookEvery: const Duration(days: 1),
    );
    // The log the user can copy: with it the App section has **Logs**.
    final log = Directory('${_work.path}/log-${on.name}-${_logs++}');
    if (log.existsSync()) log.deleteSync(recursive: true);
    log.createSync(recursive: true);
    journal = Journal(log, now: () => _now);
    app.journal = journal;
    addTearDown(journal.close);
    stage = switch (on) {
      On.android => Stage.phone(),
      On.iphone => Stage.phone(prefix: 'iphone', apple: true),
      On.mac => Stage.mac(),
      On.windows => Stage.mac(prefix: 'windows'),
    };
  }

  static int _logs = 0;

  final On on;
  late final FakeApp app;
  late final FakeSend send;
  late final FakeJoiner joiner;
  late final PaintUpdater? updater;
  late final FakeManager manager;
  late final SyncIncoming incoming;
  late final Journal journal;
  final news = SyncNews();
  late Stage stage;
  final navigator = GlobalKey<NavigatorState>();

  bool get phone => on == On.android || on == On.iphone;

  /// The user's own folder on a computer.
  String get home => switch (on) {
    On.mac => '/Users/me',
    On.windows => r'C:\Users\me',
    _ => '',
  };

  /// The receiving folder as this device's user knows it.
  String get folderShown => switch (on) {
    On.android => phoneFolderShown(app.settings.folder),
    On.iphone => app.strings.filesFolder,
    _ => shortFolder(app.settings.folder, home, windows: on == On.windows),
  };

  /// The device that sends to this one in the pictures.
  String get sender => on == On.mac ? 'Pixel 8' : 'MacBook Pro';

  Widget _scope(Widget child) => AutoSyncScope(
    manager: manager,
    incoming: incoming,
    news: news,
    home: home,
    child: child,
  );

  /// The app's first screen: Home on a phone, the window on a computer.
  Widget get first => _scope(
    phone
        ? HomeScreen(
            app: app,
            send: send,
            joiner: joiner,
            hasAccess: () async => true,
            askAccess: () async {},
            updater: updater,
          )
        : DesktopWindow(
            app: app,
            send: send,
            joiner: joiner,
            home: home,
            windows: on == On.windows,
            onQuit: on == On.windows ? () {} : null,
            updater: updater,
          ),
  );

  /// The other devices of this one's, two of them ticked.
  void devices() {
    final others = [
      if (on != On.mac) (macbook, DeviceType.pc, true),
      if (on != On.android) (pixel, DeviceType.phone, true),
      (ipad, DeviceType.tablet, on == On.android || on == On.mac),
      if (on != On.windows)
        (
          const Peer(id: 'aaaaaaaaaaaaaa04', name: 'Windows laptop'),
          DeviceType.pc,
          false,
        ),
    ];
    send.rows = [
      for (final (peer, type, chosen) in others)
        DeviceChoice(
          SavedDevice(id: peer.id, name: peer.name),
          found: peer.name != 'Windows laptop',
          chosen: chosen,
          type: type,
          lastSeen: peer.name == 'Windows laptop'
              ? _now.subtract(const Duration(hours: 15, minutes: 20))
              : null,
        ),
    ];
    app.current = app.current.copyWith(
      targets: [
        for (final row in send.rows)
          if (row.chosen) row.device,
      ],
    );
  }

  /// Home, with the devices.
  Future<void> openHome(WidgetTester tester) async {
    devices();
    await stage.open(tester, app: app, home: first, navigatorKey: navigator);
  }

  /// The settings on the section [tab]: a page of its own on a phone,
  /// inside the window on a computer, opened with the bar's button.
  Future<void> openSettings(
    WidgetTester tester, {
    SettingsTab tab = SettingsTab.setup,
  }) async {
    if (phone) {
      await stage.open(
        tester,
        app: app,
        navigatorKey: navigator,
        home: _scope(
          PhoneSettings(app: app, send: send, joiner: joiner, updater: updater),
        ),
      );
    } else {
      await openHome(tester);
      await tester.tap(find.byKey(const ValueKey('bar-settings')));
      await stage.settle(tester);
    }
    if (tab != SettingsTab.setup) await toTab(tester, tab);
  }

  Future<void> toTab(WidgetTester tester, SettingsTab tab) async {
    await tester.tap(find.byKey(ValueKey('segment-$tab')));
    await stage.settle(tester);
  }

  /// Taps what [key] names, scrolled into view first unless it is [inView].
  Future<void> tap(
    WidgetTester tester,
    String key, {
    bool inView = false,
  }) async {
    final target = find.byKey(ValueKey(key));
    if (!inView) {
      await tester.ensureVisible(target);
      await stage.settle(tester, frames: 3);
    }
    await tester.tap(target);
    await stage.settle(tester);
  }

  /// The foot of the settings; whether more than [least] of it was out
  /// of sight.
  Future<bool> settingsEnd(WidgetTester tester, {double least = 1}) async {
    final position = tester
        .state<ScrollableState>(
          find
              .ancestor(
                of: find.byKey(const ValueKey('settings-tabs')),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    if (position.maxScrollExtent <= position.pixels + least) return false;
    position.jumpTo(position.maxScrollExtent);
    await stage.settle(tester, frames: 4);
    return true;
  }

  /// The picture [name] of the settings and, where the section is
  /// longer than the screen, its foot as [foot].
  Future<void> shotSettings(
    WidgetTester tester,
    String name, {
    String? foot,
  }) async {
    await stage.shot(tester, name);
    // A foot that hides only the page's own margin is a twin.
    if (await settingsEnd(tester, least: 20)) {
      await stage.shot(tester, foot ?? '$name-end');
    }
  }

  /// Lets the small photos of saved files be read from the disk: each
  /// step of reading one waits for the next frame.
  Future<void> settlePhotos(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await stage.settle(tester, frames: 3);
    }
  }

  /// Scrolls every list on the screen that has more below to its end;
  /// whether any moved.
  Future<bool> listsToEnd(WidgetTester tester) async {
    var moved = false;
    for (final state in tester.stateList<ScrollableState>(
      find.byType(Scrollable),
    )) {
      final position = state.position;
      if (position.maxScrollExtent > position.pixels + 20) {
        position.jumpTo(position.maxScrollExtent);
        moved = true;
      }
    }
    if (moved) await stage.settle(tester, frames: 4);
    return moved;
  }

  /// The page that follows what arrives, and what is sent with [sending].
  Future<void> openArrival(
    WidgetTester tester,
    Arrival arrival, {
    Transfer? progress,
    SendView? sending,
  }) async {
    app.coming = arrival;
    app.arriving = progress;
    send.view = sending;
    await stage.open(
      tester,
      app: app,
      navigatorKey: navigator,
      home: TransfersPage(app: app, send: send, home: home),
    );
  }

  /// The question about [request], as the device's shell shows it.
  Future<void> openOffer(WidgetTester tester, Incoming request) => stage.open(
    tester,
    app: app,
    home: OfferPage(
      request: request,
      s: app.strings,
      folder: folderShown,
      onAnswer: (_) {},
    ),
  );
}

// ------------------------------------------------------------ the samples

/// The folder "Trip" as it is offered: where each file lies, and its
/// megabytes.
const _trip = [
  ('Coast.mov', 850, 'Trip/Day 1'),
  ('Beach.jpg', 10, 'Trip/Day 1'),
  ('Sunset.mov', 330, 'Trip/Day 2'),
  ('Lake.jpg', 8, 'Trip/Day 2'),
  ('Route.pdf', 2, 'Trip'),
  ('Guide.pdf', 3, 'Trip'),
  ('Trail.jpg', 6, 'Trip'),
  ('Town.jpg', 3, 'Trip'),
];

/// The five files that arrive, and their megabytes.
const _five = [
  ('Guide.pdf', 5.0),
  ('Lake.jpg', 22.0),
  ('Sunset.mov', 68.0),
  ('Trail.jpg', 15.0),
  ('Town.jpg', 2.0),
];

/// Five files sent one by one.
Incoming plainOffer(Bench bench) => Incoming(
  from: bench.sender,
  count: _five.length,
  bytes: 112 * _mb,
  folder: bench.app.settings.folder,
  files: [
    for (final (name, size) in _five) OfferFile(name, (size * _mb).round()),
  ],
);

/// The folder "Trip", its files under the folders they lie in.
Incoming folderOffer(Bench bench) => Incoming(
  from: bench.sender,
  count: _trip.length,
  bytes: _trip.fold(0, (sum, file) => sum + file.$2) * _mb,
  folder: bench.app.settings.folder,
  files: [
    for (final (name, size, folder) in _trip)
      OfferFile(name, size * _mb, folder: folder),
  ],
);

/// A send that was checked for duplicates: the last three files are new;
/// with [copies] the first five come once more, else they stay out.
Incoming checkedOffer(Bench bench, {required bool copies}) {
  final files = [
    for (final (i, (name, size, folder)) in _trip.indexed)
      if (copies || i >= 5)
        OfferFile(name, size * _mb, folder: folder, copy: i < 5),
  ];
  final old = _trip.take(5).fold(0, (sum, file) => sum + file.$2) * _mb;
  return Incoming(
    from: bench.sender,
    count: files.length,
    bytes: files.fold(0, (sum, file) => sum + file.bytes),
    folder: bench.app.settings.folder,
    files: files,
    checked: true,
    copies: copies ? 5 : 0,
    copyBytes: copies ? old : 0,
    skipped: copies ? 0 : 5,
    skippedBytes: copies ? 0 : old,
  );
}

/// Eighteen files of one send: the list scrolls in its card.
Incoming longOffer(Bench bench) {
  final files = midway();
  return Incoming(
    from: bench.sender,
    count: files.length,
    bytes: files.fold(0, (sum, file) => sum + file.bytes),
    folder: bench.app.settings.folder,
    files: [for (final file in files) OfferFile(file.name, file.bytes)],
  );
}

/// The five files, each as far as [moved] says (in megabytes); those of
/// [failed] were not saved. With [sources] a saved one lies there.
List<FileView> fiveFiles(
  List<double> moved, {
  Set<int> failed = const {},
  Map<String, String> sources = const {},
}) => [
  for (final (i, (name, size)) in _five.indexed)
    FileView(
      index: i,
      name: name,
      bytes: (size * _mb).round(),
      through: (moved[i] * _mb).round(),
      stage: failed.contains(i)
          ? FileStage.failed
          : moved[i] >= size
          ? FileStage.done
          : moved[i] > 0
          ? FileStage.going
          : FileStage.waiting,
      source: moved[i] >= size ? sources[name] : null,
    ),
];

const _all = <double>[5, 22, 68, 15, 2];

/// One saved, three on their way, one next.
Arrival receivingNow(Bench bench) => Arrival(
  id: 'arrival',
  from: bench.sender,
  count: 5,
  bytes: 112 * _mb,
  files: fiveFiles(const [5, 16.5, 38.08, 4.8, 0]),
);

const _receivingProgress = Transfer(
  done: 64400000,
  total: 112 * _mb,
  speed: 9 * _mb,
  left: Duration(seconds: 6),
);

/// All five saved.
Arrival savedAll(Bench bench, Map<String, String> sources) => Arrival(
  id: 'arrival',
  from: bench.sender,
  count: 5,
  bytes: 112 * _mb,
  files: fiveFiles(_all, sources: sources),
  over: true,
  ok: true,
  saved: 5,
  canShowSaved: true,
);

/// Ended after the first two files: by this device's own Stop, or cut
/// off.
Arrival cut(Bench bench, {required bool stopped}) => Arrival(
  id: 'arrival',
  from: bench.sender,
  fromId: 'mac1',
  request: 'r1',
  count: 5,
  bytes: 112 * _mb,
  files: fiveFiles(const [5, 22, 31, 0, 0]),
  over: true,
  saved: 2,
  stopped: stopped,
  canShowSaved: true,
);

/// Eighteen files of the folder "Trip": seven saved, three on their
/// way, eight to come.
Arrival batchNow(Bench bench) {
  final files = midway();
  return Arrival(
    id: 'arrival',
    from: bench.sender,
    count: files.length,
    bytes: files.fold(0, (sum, file) => sum + file.bytes),
    files: files,
  );
}

Transfer batchProgress() {
  final files = midway();
  return Transfer(
    done: files.fold(0, (sum, file) => sum + file.through),
    total: files.fold(0, (sum, file) => sum + file.bytes),
    speed: 11 * _mb,
    left: const Duration(seconds: 34),
  );
}

/// What a checked send left here: three new files and, with [copies],
/// five numbered copies; without, the five were left out.
Arrival checkedSaved(Bench bench, {required bool copies}) {
  final files = [
    for (final (i, (name, size, folder)) in _trip.indexed)
      if (copies || i >= 5)
        FileView(
          index: i,
          name: name,
          folder: folder,
          bytes: size * _mb,
          through: size * _mb,
          stage: FileStage.done,
          copy: i < 5,
        ),
  ];
  final old = _trip.take(5).fold(0, (sum, file) => sum + file.$2) * _mb;
  return Arrival(
    id: 'arrival',
    from: bench.sender,
    count: files.length,
    bytes: files.fold(0, (sum, file) => sum + file.bytes),
    files: files,
    over: true,
    ok: true,
    saved: files.length,
    canShowSaved: true,
    checked: true,
    copies: copies ? 5 : 0,
    copyBytes: copies ? old : 0,
    skipped: copies ? 0 : 5,
    skippedBytes: copies ? 0 : old,
  );
}

const _text =
    'Let’s meet at the lake at 10. I’ve saved the route in the Trip folder.';

// ------------------------------------------------------- the small photos

/// A small photo, painted: the sky in [sky], the land in [land], and a
/// sun.
Future<Uint8List> _photo(
  WidgetTester tester, {
  required List<Color> sky,
  required List<Color> land,
  Offset sun = const Offset(350, 110),
}) async {
  final bytes = await tester.runAsync(() async {
    const size = Size(480, 360);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), sky),
    );
    canvas.drawCircle(sun, 34, Paint()..color = const Color(0xFFFFF3C4));
    for (final (i, color) in land.indexed) {
      final top = 200.0 + 45 * i;
      final path = Path()
        ..moveTo(0, top + 40)
        ..quadraticBezierTo(120, top - 50 + 30 * i, 250, top + 20)
        ..quadraticBezierTo(380, top + 60 - 40 * i, 480, top)
        ..lineTo(480, 360)
        ..lineTo(0, 360)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }
    final image = await recorder.endRecording().toImage(480, 360);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  return bytes!;
}

/// Puts the photos and the film of the five files where the page of an
/// arrival reads them: where each "was saved".
Future<Map<String, String>> savedSources(
  WidgetTester tester,
  Bench bench,
) async {
  final dir = Directory('${_work.path}/saved')..createSync(recursive: true);
  final looks = {
    'Lake.jpg': (
      const [Color(0xFF8EC5FC), Color(0xFFE0F4FF)],
      const [Color(0xFF3E8E6B), Color(0xFF2B6CB0), Color(0xFF1E4E8C)],
    ),
    'Sunset.mov': (
      const [Color(0xFF4B2C82), Color(0xFFFF9E6D)],
      const [Color(0xFF8A3A5E), Color(0xFF4A2350), Color(0xFF2A1638)],
    ),
    'Trail.jpg': (
      const [Color(0xFFBEE3F8), Color(0xFFF7FAFC)],
      const [Color(0xFF68A357), Color(0xFF3F7D3A), Color(0xFF8C6D46)],
    ),
    'Town.jpg': (
      const [Color(0xFFFBD38D), Color(0xFFFEEBC8)],
      const [Color(0xFFC05621), Color(0xFF9C4221), Color(0xFF6B4226)],
    ),
  };
  final sources = <String, String>{};
  for (final MapEntry(key: name, value: (sky, land)) in looks.entries) {
    final bytes = await _photo(tester, sky: sky, land: land);
    final path = '${dir.path}/$name';
    if (name.endsWith('.mov')) {
      // A film's picture is the system's to make.
      bench.app.fakeShell.pictures[path] = bytes;
    } else {
      File(path).writeAsBytesSync(bytes);
    }
    sources[name] = path;
  }
  return sources;
}

// ------------------------------------------------------------ the scenes

/// An iPhone's words are set in the system's font under two names of
/// Flutter's own, which the stage does not load: the Mac's font stands
/// in for both.
Future<void> _loadIphoneFonts() async {
  final font = File('/System/Library/Fonts/SFNS.ttf');
  if (!font.existsSync()) return;
  for (final family in ['CupertinoSystemText', 'CupertinoSystemDisplay']) {
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())));
    await loader.load();
  }
}

void main() {
  setUpAll(() async {
    await loadPaintFonts();
    await _loadIphoneFonts();
  });

  const computers = [On.android, On.mac];

  // ------------------------------------------------- Save incoming files?

  for (final on in computers) {
    scene('the question about incoming files, ${on.name}', (tester) async {
      for (final (name, request, dark) in [
        ('incoming-offer', plainOffer, false),
        ('incoming-offer-dark', plainOffer, true),
        ('incoming-offer-folders', folderOffer, false),
        ('incoming-offer-long', longOffer, false),
      ]) {
        final bench = Bench(on, dark: dark);
        await bench.openOffer(tester, request(bench));
        await bench.stage.shot(tester, name);
      }
      for (final copies in [true, false]) {
        final bench = Bench(on);
        await bench.openOffer(tester, checkedOffer(bench, copies: copies));
        await bench.stage.shot(
          tester,
          copies ? 'incoming-offer-checked' : 'incoming-offer-skipped',
        );
      }
    });
  }

  scene('the question on Windows and on an iPhone', (tester) async {
    for (final on in [On.windows, On.iphone]) {
      final bench = Bench(on);
      await bench.openOffer(tester, plainOffer(bench));
      await bench.stage.shot(tester, 'incoming-offer');
    }
  });

  // ------------------------------------------------------------ receiving

  for (final on in computers) {
    scene('files come in, ${on.name}', (tester) async {
      var bench = Bench(on);
      // Between Save and the first file.
      await bench.openArrival(
        tester,
        Arrival(
          id: 'arrival',
          from: bench.sender,
          count: 5,
          bytes: 112 * _mb,
          files: fiveFiles(const [0, 0, 0, 0, 0]),
        ),
      );
      await bench.stage.shot(tester, 'receiving-start', settled: false);

      for (final dark in [false, true]) {
        bench = Bench(on, dark: dark);
        await bench.openArrival(
          tester,
          receivingNow(bench),
          progress: _receivingProgress,
        );
        await bench.stage.shot(
          tester,
          dark ? 'receiving-dark' : 'receiving',
          settled: false,
        );
      }

      // Stop receiving asks first.
      await bench.stage.settle(tester);
      bench = Bench(on);
      await bench.openArrival(
        tester,
        receivingNow(bench),
        progress: _receivingProgress,
      );
      await tester.tap(find.byKey(const ValueKey('arrival-stop')));
      await bench.stage.settle(tester);
      await bench.stage.shot(tester, 'receiving-stop', settled: false);
    });

    scene('a long batch comes in, ${on.name}', (tester) async {
      final bench = Bench(on);
      await bench.openArrival(
        tester,
        batchNow(bench),
        progress: batchProgress(),
      );
      await bench.stage.shot(tester, 'receiving-batch', settled: false);
      // The files that wait scroll in their own list.
      if (await bench.listsToEnd(tester)) {
        await bench.stage.shot(tester, 'receiving-batch-end', settled: false);
      }
    });

    scene('one file is not saved while the rest comes in, ${on.name}', (
      tester,
    ) async {
      final bench = Bench(on);
      await bench.openArrival(
        tester,
        Arrival(
          id: 'arrival',
          from: bench.sender,
          count: 5,
          bytes: 112 * _mb,
          files: fiveFiles(const [5, 9, 38.08, 4.8, 0], failed: {1}),
        ),
        progress: const Transfer(
          done: 47880000,
          total: 112 * _mb,
          speed: 9 * _mb,
          left: Duration(seconds: 8),
        ),
      );
      await bench.stage.shot(tester, 'receiving-file-failed', settled: false);
    });

    scene('how receiving ended, ${on.name}', (tester) async {
      var bench = Bench(on);
      await bench.openArrival(
        tester,
        savedAll(bench, await savedSources(tester, bench)),
      );
      await bench.settlePhotos(tester);
      await bench.stage.shot(tester, 'received');

      // Came as the folder "Trip": it is in that folder.
      bench = Bench(on);
      final folder = '${bench.app.settings.folder}/Trip';
      final trip = checkedSaved(bench, copies: true);
      await bench.openArrival(
        tester,
        Arrival(
          id: 'arrival',
          from: bench.sender,
          count: trip.count,
          bytes: trip.bytes,
          files: [
            for (final file in trip.files)
              FileView(
                index: file.index,
                name: file.name,
                folder: file.folder,
                bytes: file.bytes,
                through: file.bytes,
                stage: FileStage.done,
              ),
          ],
          over: true,
          ok: true,
          saved: trip.count,
          folder: folder,
          canShowSaved: true,
        ),
      );
      await bench.stage.shot(tester, 'received-folder');

      for (final copies in [true, false]) {
        bench = Bench(on);
        await bench.openArrival(tester, checkedSaved(bench, copies: copies));
        await bench.stage.shot(
          tester,
          copies ? 'received-copies' : 'received-skipped',
        );
      }

      for (final stopped in [false, true]) {
        bench = Bench(on);
        await bench.openArrival(tester, cut(bench, stopped: stopped));
        await bench.stage.shot(
          tester,
          stopped ? 'received-stopped' : 'received-interrupted',
        );
        if (stopped) continue;
        for (final (answer, name) in [
          (null, 'silent'),
          (RestAnswer.accepted, 'asked'),
        ]) {
          bench.app.restAnswer = answer;
          await tester.tap(find.byKey(const ValueKey('arrival-rest')));
          await bench.stage.settle(tester);
          await bench.stage.shot(tester, 'received-interrupted-$name');
        }
      }

      // Nothing was saved.
      bench = Bench(on);
      await bench.openArrival(
        tester,
        Arrival(
          id: 'arrival',
          from: bench.sender,
          count: 5,
          bytes: 112 * _mb,
          files: fiveFiles(const [0, 0, 0, 0, 0]),
          over: true,
        ),
      );
      await bench.stage.shot(tester, 'received-nothing');
    });

    // The page of a text that arrived is painted with Home's pictures
    // (`home_test.dart`); here only what goes wrong on it.
    scene('a text that arrived cannot be saved, ${on.name}', (tester) async {
      final bench = Bench(on);
      await bench.stage.open(
        tester,
        app: bench.app,
        home: ReceivedTextPage(
          from: bench.sender,
          text: _text,
          s: bench.app.strings,
          copy: () async => true,
          save: () async => null,
          onClose: () {},
        ),
      );
      await tester.tap(find.byKey(const ValueKey('text-save')));
      await bench.stage.settle(tester);
      await bench.stage.shot(tester, 'received-text-cant-save');
    });

    // The other strips of Home are painted with Home's pictures.
    scene('what keeps the device from receiving, ${on.name}', (tester) async {
      var bench = Bench(on);
      bench.app.problemLine = bench.app.strings.cantSave;
      await bench.openHome(tester);
      await bench.stage.shot(tester, 'home-cant-save');
      if (on == On.android) {
        bench = Bench(on);
        bench.app.problemLine = bench.app.strings.phoneNotFindable;
        await bench.openHome(tester);
        await bench.stage.shot(tester, 'home-not-findable');
      }
    });
  }

  scene('files saved on Windows and on an iPhone', (tester) async {
    for (final on in [On.windows, On.iphone]) {
      final bench = Bench(on);
      await bench.openArrival(
        tester,
        savedAll(bench, await savedSources(tester, bench)),
      );
      await bench.settlePhotos(tester);
      await bench.stage.shot(tester, 'received');
    }
  });

  // ------------------------------------------------------------- settings

  for (final on in computers) {
    scene('the three sections, ${on.name}', (tester) async {
      var bench = Bench(on);
      await bench.openSettings(tester);
      await bench.shotSettings(
        tester,
        'settings',
        // The name the picture of the Mac's foot had before.
        foot: on == On.mac ? 'settings-bottom' : null,
      );

      bench = Bench(on);
      await bench.openSettings(tester, tab: SettingsTab.receiving);
      await bench.shotSettings(tester, 'settings-receiving');

      if (on == On.android) {
        bench = Bench(on);
        bench.app.stopsApps = true;
        await bench.openSettings(tester, tab: SettingsTab.receiving);
        await bench.shotSettings(tester, 'settings-receiving-honor');
        final link = find.byKey(const ValueKey('receiving-keep-running'));
        await tester.ensureVisible(link);
        await tester.tap(link);
        await bench.stage.settle(tester);
        await bench.stage.shot(tester, 'keep-running');
      }

      bench = Bench(on);
      await bench.openSettings(tester, tab: SettingsTab.app);
      await bench.shotSettings(tester, 'settings-app');

      // Dark.
      for (final (tab, name) in [
        (SettingsTab.setup, 'settings-dark'),
        (SettingsTab.receiving, 'settings-receiving-dark'),
        (SettingsTab.app, 'settings-app-dark'),
      ]) {
        bench = Bench(on, dark: true);
        await bench.openSettings(tester, tab: tab);
        await bench.stage.shot(tester, name);
      }

      // The look follows the system.
      bench = Bench(on);
      bench.app.current = bench.app.current.copyWith(
        appearance: Appearance.system,
      );
      await bench.openSettings(tester, tab: SettingsTab.app);
      await bench.stage.shot(tester, 'settings-app-system');
    });

    scene('Russian and Serbian, ${on.name}', (tester) async {
      for (final (code, word) in [('ru', 'russian'), ('sr', 'serbian')]) {
        var bench = Bench(on, language: code);
        await bench.openSettings(tester);
        await bench.shotSettings(tester, 'settings-$word');
        bench = Bench(on, language: code);
        await bench.openSettings(tester, tab: SettingsTab.app);
        await bench.shotSettings(tester, 'settings-app-$word');
      }
    });

    scene('Setup: the name, the type, the folders, ${on.name}', (tester) async {
      var bench = Bench(on);
      await bench.openSettings(tester);
      await bench.tap(tester, 'setup-rename');
      await bench.stage.shot(tester, 'name', settled: false);
      // A blank name is not taken.
      await tester.enterText(find.byType(TextField), '');
      await tester.tap(find.text(bench.app.strings.save));
      await bench.stage.settle(tester);
      await bench.stage.shot(tester, 'name-empty', settled: false);

      bench = Bench(on);
      await bench.openSettings(tester);
      await bench.tap(tester, 'setup-type');
      await bench.shotSettings(tester, 'device-type');

      // With auto-sync folders set up, the row says how they stand.
      bench = Bench(on);
      bench.manager.shown = [
        ruleView(
          name: on == On.mac ? 'Trip' : 'Camera',
          parent: on == On.mac
              ? '/Users/me/Pictures'
              : '/storage/emulated/0/DCIM',
          destinations: [dest(on == On.mac ? pixel : macbook), dest(ipad)],
        ),
        ruleView(
          id: ruleB,
          name: 'Screenshots',
          parent: on == On.mac
              ? '/Users/me/Pictures'
              : '/storage/emulated/0/Pictures',
          destinations: [dest(on == On.mac ? pixel : macbook)],
        ),
      ];
      await bench.openSettings(tester);
      await bench.settingsEnd(tester);
      await bench.stage.shot(tester, 'settings-folders');
    });

    scene('Setup: Encryption & recovery, ${on.name}', (tester) async {
      final bench = Bench(on);
      await bench.openSettings(tester);
      await bench.tap(tester, 'setup-recovery');
      await bench.stage.shot(tester, 'recovery');
      await bench.tap(tester, 'recovery-reset');
      await bench.stage.shot(tester, 'reset');
      await bench.tap(tester, 'reset-confirm');
      await bench.stage.shot(tester, 'reset-done');
    });

    scene('Receiving: every choice, ${on.name}', (tester) async {
      var bench = Bench(on);
      bench.app.current = bench.app.current.copyWith(askFirst: true);
      await bench.openSettings(tester, tab: SettingsTab.receiving);
      await bench.stage.shot(tester, 'settings-receiving-ask');

      // Another device asks to copy a folder here by itself.
      bench = Bench(on);
      asks(
        bench.incoming,
        from: on == On.mac ? pixel : macbook,
        folder: on == On.mac ? 'Camera' : 'Trip',
      );
      asks(bench.incoming, from: ipad, rule: ruleB, folder: 'Screenshots');
      await bench.openSettings(tester, tab: SettingsTab.receiving);
      await bench.stage.shot(tester, 'settings-receiving-requests');

      if (on == On.mac) {
        bench = Bench(on);
        bench.app.current = bench.app.current.copyWith(showOnReceive: true);
        await bench.openSettings(tester, tab: SettingsTab.receiving);
        await bench.settingsEnd(tester);
        await bench.stage.shot(tester, 'settings-receiving-show');
        return;
      }

      // The phone does not receive while the app is closed.
      bench = Bench(on);
      bench.app.current = bench.app.current.copyWith(background: false);
      await bench.openSettings(tester, tab: SettingsTab.receiving);
      await bench.settingsEnd(tester);
      await bench.stage.shot(tester, 'settings-receiving-closed-off');

      // Notifications are off.
      bench = Bench(on);
      bench.app.current = bench.app.current.copyWith(askFirst: true);
      bench.app.note = bench.app.strings.noticesOff;
      await bench.openSettings(tester, tab: SettingsTab.receiving);
      await bench.stage.shot(tester, 'settings-receiving-notifications-off');

      // A folder was picked that Android lets the app save nothing into:
      // the phone's own shell says so, over the settings.
      bench = Bench(on);
      await bench.openSettings(tester, tab: SettingsTab.receiving);
      final messenger = tester.binding.defaultBinaryMessenger;
      final shell = PhoneShell(bench.navigator, savable: (_) => false);
      messenger.setMockMethodCallHandler(
        phoneChannel,
        (call) async => call.method == 'pickFolder'
            ? {
                'authority': 'com.android.externalstorage.documents',
                'docId': 'primary:Pictures/Trip',
              }
            : null,
      );
      addTearDown(() => messenger.setMockMethodCallHandler(phoneChannel, null));
      unawaited(shell.chooseFolder(kPhoneFolder, bench.app.strings));
      await bench.stage.settle(tester);
      await bench.stage.shot(tester, 'folder-unusable');
    });

    scene('App: the language, the version, the log, ${on.name}', (
      tester,
    ) async {
      var bench = Bench(on);
      await bench.openSettings(tester, tab: SettingsTab.app);
      await bench.tap(tester, 'app-language');
      await bench.stage.shot(tester, 'language');

      // What the look for a newer version says under the version.
      for (final (note, name) in [
        (UpdateNote.checking, 'settings-app-checking'),
        (UpdateNote.latest, 'settings-app-latest'),
        (UpdateNote.cantCheck, 'settings-app-cant-check'),
      ]) {
        bench = Bench(on);
        bench.updater!.said = note;
        await bench.openSettings(tester, tab: SettingsTab.app);
        await bench.settingsEnd(tester);
        await bench.stage.shot(tester, name);
      }

      // Automatic updates switched off.
      bench = Bench(on);
      bench.app.current = bench.app.current.copyWith(autoUpdate: false);
      await bench.openSettings(tester, tab: SettingsTab.app);
      await bench.settingsEnd(tester);
      await bench.stage.shot(tester, 'settings-app-auto-off');

      // The same on a dark screen: a switch that is off beside what is on.
      bench = Bench(on, dark: true);
      bench.app.current = bench.app.current.copyWith(autoUpdate: false);
      await bench.openSettings(tester, tab: SettingsTab.app);
      await bench.settingsEnd(tester);
      await bench.stage.shot(tester, 'settings-app-dark-auto-off');

      if (on == On.mac) {
        // macOS does not let the app start at login.
        bench = Bench(on);
        bench.app
          ..current = bench.app.current.copyWith(startAtLogin: false)
          ..loginRefused = true;
        await bench.openSettings(tester, tab: SettingsTab.app);
        await bench.tap(tester, 'app-login', inView: true);
        await bench.stage.shot(tester, 'settings-app-login-refused');
      }

      // The log: three buttons, and what a press says.
      bench = Bench(on);
      for (var i = 0; i < 148; i++) {
        bench.journal.add(
          _now.subtract(Duration(minutes: 2 + i * 9)),
          'a line of the log',
        );
      }
      await bench.openSettings(tester, tab: SettingsTab.app);
      await bench.tap(tester, 'app-logs');
      await bench.stage.shot(tester, 'logs');
      await bench.tap(tester, 'logs-copy-day');
      await bench.stage.shot(tester, 'logs-copied');

      bench = Bench(on);
      await bench.openSettings(tester, tab: SettingsTab.app);
      await bench.tap(tester, 'app-logs');
      await bench.tap(tester, 'logs-copy-hour');
      await bench.stage.shot(tester, 'logs-empty');
    });
  }

  // ------------------------------------------- Windows, where it differs

  scene('the settings on Windows', (tester) async {
    var bench = Bench(On.windows);
    await bench.openSettings(tester);
    await bench.stage.shot(tester, 'settings');

    // The folder is shown in Explorer, and so are the files that arrive.
    bench = Bench(On.windows);
    bench.app.current = bench.app.current.copyWith(showOnReceive: true);
    await bench.openSettings(tester, tab: SettingsTab.receiving);
    await bench.settingsEnd(tester);
    await bench.stage.shot(tester, 'settings-receiving');

    // The foot of App: the way out of the app.
    bench = Bench(On.windows);
    await bench.openSettings(tester, tab: SettingsTab.app);
    await bench.settingsEnd(tester);
    await bench.stage.shot(tester, 'settings-app');
  });

  // ------------------------------------------- an iPhone, where it differs

  scene('Home and the settings on an iPhone', (tester) async {
    var bench = Bench(On.iphone);
    await bench.openHome(tester);
    await bench.stage.shot(tester, 'home');

    bench = Bench(On.iphone);
    await bench.openSettings(tester);
    await bench.shotSettings(tester, 'settings');

    bench = Bench(On.iphone);
    await bench.openSettings(tester, tab: SettingsTab.receiving);
    await bench.shotSettings(tester, 'settings-receiving');

    bench = Bench(On.iphone);
    await bench.openSettings(tester, tab: SettingsTab.app);
    await bench.shotSettings(tester, 'settings-app');
  });
}
