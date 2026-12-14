import 'package:screensync/src/duplicate_check.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/transfer.dart';

/// The design's example: the folder Trip with eight files, 1.21 GB. The
/// five first are 1.2 GB together, the three last 12 MB.
const mb = 1000000;
const tripFiles = [
  FileView(name: 'Coast.mov', bytes: 850 * mb, folder: 'Trip/Day 1'),
  FileView(name: 'Sunset.mov', bytes: 330 * mb, folder: 'Trip/Day 2'),
  FileView(name: 'Beach.jpg', bytes: 10 * mb, folder: 'Trip/Day 1'),
  FileView(name: 'Lake.jpg', bytes: 8 * mb, folder: 'Trip/Day 2'),
  FileView(name: 'Route.pdf', bytes: 2 * mb, folder: 'Trip'),
  FileView(name: 'Trail.jpg', bytes: 4 * mb, folder: 'Trip/Day 3'),
  FileView(name: 'Town.jpg', bytes: 5 * mb, folder: 'Trip/Day 3'),
  FileView(name: 'Guide.pdf', bytes: 3 * mb, folder: 'Trip'),
];

/// One device of a review of [files]: which of them it has ([matches]),
/// has in another version ([different]) and could not tell
/// ([unverified]), by their places.
DeviceCheckView checkedDevice(
  String id,
  String name, {
  List<FileView> files = tripFiles,
  Set<int> matches = const {},
  Set<int> different = const {},
  Set<int> unverified = const {},
  DeviceCheckState? state,
  bool copies = false,
  int checked = 0,
  int? current,
}) => DeviceCheckView(
  id: id,
  name: name,
  state:
      state ??
      (unverified.isEmpty
          ? DeviceCheckState.done
          : DeviceCheckState.unverified),
  copies: copies,
  checked: checked,
  total: files.length,
  current: current,
  place: 'place-1',
  sizes: [for (final file in files) file.bytes],
  names: [for (final file in files) file.name],
  findings: [
    for (var i = 0; i < files.length; i++)
      state == DeviceCheckState.checking ||
              state == DeviceCheckState.offline ||
              state == DeviceCheckState.cannotCheck
          ? FileFinding.pending
          : matches.contains(i)
          ? const FileFinding(Finding.match)
          : different.contains(i)
          ? const FileFinding(Finding.different)
          : unverified.contains(i)
          ? const FileFinding(Finding.unverified, why: CheckFailure.access)
          : const FileFinding(Finding.fresh),
  ],
);

/// A list that is reviewed, with what the check found on [devices].
SendView checkedReview(
  List<DeviceCheckView> devices, {
  List<FileView> files = tripFiles,
  bool changed = false,
  List<String> mayLoseFolders = const [],
  PickSource source = PickSource.folder,
  Object? draft = 'first',
}) => SendView(
  draft: draft,
  targets: [for (final device in devices) device.name],
  phase: SendPhase.choosing,
  files: [
    for (final (i, file) in files.indexed)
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
);

/// The Mac of the example: it has the five first files.
DeviceCheckView macOf({bool copies = false, Set<int>? matches}) =>
    checkedDevice(
      'mac1',
      'MacBook Pro',
      matches: matches ?? {0, 1, 2, 3, 4},
      copies: copies,
    );

/// The iPad of the example: it has Sunset.mov and Town.jpg.
DeviceCheckView padOf({bool copies = false, Set<int>? matches}) =>
    checkedDevice('pad1', 'iPad', matches: matches ?? {1, 6}, copies: copies);
