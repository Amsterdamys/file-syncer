import 'package:flutter_test/flutter_test.dart' show addTearDown;
import 'package:screensync/src/activity.dart';

import 'store_helpers.dart';

/// The devices of the sample history, as the design's.
const mac = ActivityPeer('mac-1', 'MacBook Pro');
const pad = ActivityPeer('pad-1', 'iPad');

/// The moment the sample history is looked at.
final sampleNow = DateTime.utc(2026, 12, 15, 10, 32);

const megabyte = 1000000;

/// A history in memory, with a clock that stands at [sampleNow], where
/// the device's day is the UTC day, and with the files of [onDisk]
/// there.
class History {
  History({Set<String>? onDisk, this.tag = 'aaaaaaaaaaaaaaaa'})
    : onDisk = onDisk ?? {} {
    activity = Activity(
      store: memoryStore().activity,
      circle: () => tag,
      now: () => clock,
      localOf: (utc) => utc,
      exists: (path) => this.onDisk.contains(path),
    );
    addTearDown(activity.dispose);
  }

  late final Activity activity;
  DateTime clock = sampleNow;
  final Set<String> onDisk;

  /// The circle the device is in; `null` for none.
  String? tag;

  int? add(ActivityDraft draft) => activity.record(draft);
}

/// One transfer. Each of [names] is a file of [size] megabytes (by its
/// place, the last for the rest); [dir] is where they are on this device,
/// [savedAs] the name a file has here when it is another than it was sent
/// under, and [outcome] how each went for each device.
ActivityDraft transfer(
  String key,
  DateTime at, {
  ActivityDirection direction = ActivityDirection.sent,
  ActivityKind kind = ActivityKind.files,
  List<String> names = const [],
  List<double> size = const [1],
  List<ActivityPeer> peers = const [mac],
  String? folder,
  String? dir,
  Map<String, String> savedAs = const {},
  ActivityOutcome Function(String name, ActivityPeer peer)? outcome,
  ActivityWhy? Function(String name, ActivityPeer peer)? why,
}) {
  final fine = direction == ActivityDirection.sent
      ? ActivityOutcome.delivered
      : ActivityOutcome.received;
  return ActivityDraft(
    key: key,
    at: at,
    direction: direction,
    kind: kind,
    folder: folder,
    files: [
      for (final (i, name) in names.indexed)
        ActivityDraftFile(
          item: '$i',
          place: i,
          name: name,
          bytes: (size[i < size.length ? i : size.length - 1] * megabyte)
              .round(),
          localName: dir == null ? null : (savedAs[name] ?? name),
          localPath: dir == null ? null : '$dir/${savedAs[name] ?? name}',
        ),
    ],
    outcomes: [
      if (names.isEmpty)
        for (final peer in peers)
          ActivityDraftOutcome(
            item: '',
            peer: peer,
            outcome: outcome?.call('', peer) ?? fine,
          ),
      for (final (i, name) in names.indexed)
        for (final peer in peers)
          ActivityDraftOutcome(
            item: '$i',
            peer: peer,
            outcome: outcome?.call(name, peer) ?? fine,
            why: why?.call(name, peer),
          ),
    ],
  );
}

const camera = '/Users/me/Pictures/Camera';
const inbox = '/Users/me/Documents/phone-screenshots';

/// The ten files of the second send of the sample day.
const tenFiles = [
  'Lake view.jpg',
  'Reservations.docx',
  'Marina.jpg',
  'Hotel booking.pdf',
  'Scenic route.jpg',
  'City guide.pdf',
  'Wildflowers.jpg',
  'Museum pass.pdf',
  'Airport pickup.pdf',
  'Travel notes.docx',
];

/// The design's sample history: today three transfers (five files and
/// ten files sent to MacBook Pro, two received from iPad), yesterday
/// four (a file that reached one of two devices, a text, a numbered copy,
/// a folder with a file that was there already), one declined request
/// two days ago and one send of last year.
void seed(History h) {
  DateTime at(
    int day,
    int hour,
    int minute, {
    int year = 2026,
    int month = 12,
  }) => DateTime.utc(year, month, day, hour, minute);
  h.onDisk.addAll({
    for (final name in ['Lake Bled.jpg', 'Itinerary.pdf', 'Pine trail.jpg'])
      '$camera/$name',
    '$inbox/Amalfi coast.jpg',
    '$inbox/Train tickets (2).pdf',
    '/Users/me/Documents/Studio notes.docx',
  });
  h.add(
    transfer('old', at(2, 9, 0, year: 2025, month: 11), names: ['Old.txt']),
  );
  h.add(
    transfer(
      'declined',
      at(13, 12, 0),
      direction: ActivityDirection.received,
      peers: [pad],
      names: ['One.pdf', 'Two.pdf'],
      outcome: (_, _) => ActivityOutcome.declined,
    ),
  );
  h.add(
    transfer(
      'road',
      at(14, 16, 0),
      kind: ActivityKind.folder,
      folder: 'Road trip',
      names: ['Route.jpg', 'Trail map.pdf', 'Packing list.docx', 'Cabin.jpg'],
      size: [0.9],
      outcome: (name, _) => name == 'Trail map.pdf'
          ? ActivityOutcome.alreadyThere
          : ActivityOutcome.delivered,
    ),
  );
  h.add(
    transfer(
      'copy',
      at(14, 17, 0),
      direction: ActivityDirection.received,
      peers: [pad],
      names: ['Train tickets.pdf'],
      size: [0.3],
      dir: inbox,
      savedAs: {'Train tickets.pdf': 'Train tickets (2).pdf'},
    ),
  );
  h.add(
    transfer(
      'text',
      at(14, 18, 0),
      direction: ActivityDirection.received,
      kind: ActivityKind.text,
      peers: [pad],
    ),
  );
  h.add(
    transfer(
      'partial',
      at(14, 20, 46),
      peers: [mac, pad],
      names: ['Studio notes.docx'],
      size: [0.1],
      dir: '/Users/me/Documents',
      outcome: (_, peer) =>
          peer == mac ? ActivityOutcome.delivered : ActivityOutcome.notSent,
      why: (_, peer) => peer == pad ? ActivityWhy.noAnswer : null,
    ),
  );
  h.add(
    transfer(
      'in',
      at(15, 9, 12),
      direction: ActivityDirection.received,
      peers: [pad],
      names: ['Amalfi coast.jpg', 'City guide.pdf'],
      size: [3.2, 0.2],
      dir: inbox,
    ),
  );
  h.add(
    transfer('ten', at(15, 10, 8), names: tenFiles, size: [1.58], dir: camera),
  );
  h.add(
    transfer(
      'five',
      at(15, 10, 24),
      names: [
        'Lake Bled.jpg',
        'Itinerary.pdf',
        'Pine trail.jpg',
        'Packing list.docx',
        'Meadow.jpg',
      ],
      size: [2.8, 0.4, 4.1, 0.1, 3.7],
      dir: camera,
    ),
  );
}
