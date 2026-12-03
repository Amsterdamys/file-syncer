# A popup for every send of files: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

> Carried out on 2026-12-03 in one session, test first. What came out
> otherwise than written here: the receiving popup does not ask (Task 7
> and 8: every way of asking stayed as it was, the in-app question
> gained the list, and the popup opens with the first file; the design
> says why under "Changed while building"); the second copy of the Mac
> app only received (Task 9: nobody clicked in its window, so sending
> from a computer and the Mac's own question beside the popup were not
> run). `docs/open-items.md` says what was seen where.

**Goal:** Files are sent only after **Send** in a popup that lists them;
the popup shows each file's progress, up to three files go at once, and
the receiving device shows the same list.

**Architecture:** Bottom-up. The wire gets three additions that an old
device ignores (the list in a request, "how many at once" in its answer,
the file's place in an upload). The receiver tells the app about each
file. `SendRunner` sends up to three files at once and tells about each
file. `SendController` and `AppController` hold what a popup shows and
whether it is open; two widgets draw that, and a host widget puts them
on and off the screen.

**Tech Stack:** Dart, Flutter (`flutter_test`), `package:test` in
`protocol/` and `receiver/`.

**Spec:** `docs/superpowers/specs/2026-12-03-send-popup-design.md`

## Global Constraints

- A device with version 1.0.0 goes on sending to and receiving from a
  new one. Nothing that 1.0.0 sends or expects is changed or removed.
- Every text a user sees is in `app/lib/src/l10n.dart` in English,
  Russian and Serbian (Latin).
- A failing test before the code, each time. Swift, Kotlin and C++ are
  not changed.
- All three analyzers clean and all three suites green at every commit.
- No personal details in tests, documents or commits ("MacBook Pro",
  "Pixel 8", "iPad", code `483 920`).
- `protocol/lib/token.dart` is never opened, printed or committed.
- Limits: `kUploadsAtOnce = 3`, `kMaxOfferBytes = 256 * 1024`; the popup
  closes by itself 2 seconds after a send or an arrival that went well.

## Review Focus

- A long list to a 1.0.0 receiver (request over 4096 bytes → "400"):
  the send must still go, without the list (Task 3; and by running the
  1.0.0 receiver, Task 9).
- Three uploads at once where one fails, one is stopped by the user, or
  the receiver's user stops: counts, end reason and "no file twice"
  (Task 3).
- Two files of the same name in one send arriving at once: both saved
  under different names, each on its own row (Task 2).
- **Close** on a popup, then more progress of the same send: it must not
  reopen; a waiting send whose device answers must open it once (Task 4).
- The list with 200 files, and with long names in Russian and Serbian on
  a 320-wide phone: scrolls, buttons in reach, nothing runs over
  (Tasks 6, 8).

---

### Task 1: The wire's new names

**Files:** `protocol/lib/protocol.dart`, `protocol/test/protocol_test.dart`

**Produces:**

```dart
const String kFilesKey = 'files';     // in a request: [{name, bytes}, …]
const String kAtOnceKey = 'atOnce';   // in the answer to a request
const int kUploadsAtOnce = 3;
const String kFileHeader = 'x-file';  // on an upload: place in the list, from 0
const int kMaxOfferBytes = 256 * 1024;

class OfferFile {
  const OfferFile(this.name, this.bytes);
  final String name; final int bytes;
  Map<String, Object> toJson();
  /// The files in [json] when it is a list of exactly [count] entries,
  /// each with a name of 1…1024 characters and a size of 0 or more, whose
  /// sizes add up to [bytes]; else empty.
  static List<OfferFile> listFrom(Object? json, {required int count, required int bytes});
}
```

- [x] Tests: round trip; each way a list can be wrong gives empty.
- [x] Red, code, green, analyze, commit.

### Task 2: The receiver knows the files

**Files:** `receiver/lib/src/receiver.dart`, tests in
`receiver/test/receiver_test.dart`, `receiver_progress_test.dart`,
`helpers.dart` (`Wire.offer(files:)`, `Wire.send(file:)`)

**Produces:**

```dart
class Offer { …; final List<OfferFile> files; }   // empty when not told
class FileArriving extends ReceiverEvent {         // started, or more of it is in
  FileArriving({required this.id, required this.row, required this.name,
      required this.bytes, required this.received});
}
class FileSaved extends ReceiverEvent {
  FileSaved(this.index, this.count, this.name, {this.id = '', this.row = -1});
}
class FileDropped extends ReceiverEvent { FileDropped(this.id, this.row); }
```

- A request up to `kMaxOfferBytes`; `files` through `OfferFile.listFrom`
  (a wrong list is ignored, the request taken); none for a text.
- The answer to a request carries `kAtOnceKey: kUploadsAtOnce`.
- An upload's row: its `kFileHeader` when that is a whole number inside
  the list and no other upload of this request took it; else the next
  number from the list's length up (from 0 without a list).
- `FileArriving` when a file starts and then at most every
  `progressEvery` per file; `FileSaved` with id and row; `FileDropped`
  for every upload that started and was not saved.
- `Arriving.index` is "files saved + 1", at most `count`.

- [x] Tests: unknown keys and a list are taken (pins what 1.0.0 does
  for a short request); a 100 kB list is taken, 300 kB is "400"; wrong
  lists are ignored; the answer says 3; three uploads at once with two
  of the same name → three files, three rows, the events of each row in
  order; a header out of range, or used twice → a row after the list;
  a dropped upload → `FileDropped`; stop here with two arriving → both
  dropped, then `BatchFinished`; `Arriving.index` with two at once.
- [x] Red, code, green, whole suite, analyze, commit.

### Task 3: The sender: the list, three at once, each file's progress

**Files:** `app/lib/src/transfer.dart` (`FileStage`),
`app/lib/src/peer_client.dart`, `app/lib/src/send_runner.dart`; tests
`peer_client_test.dart`, `send_runner_test.dart`,
`end_to_end_test.dart`; the fakes of `send_controller_test.dart` follow
the new signatures.

**Produces:**

```dart
enum FileStage { waiting, going, done, failed }           // transfer.dart

class OfferReply { const OfferReply(this.state, [this.id, this.who, this.atOnce = 1]); }
PeerClient.offer(base, {…, List<OfferFile> files = const [], …})
PeerClient.upload(base, file, offerId, {int? index, int sharing = 1, onProgress, cancel})
PeerClient.answerDeadline(bytes, [stall, sharing = 1])   // sharing times as long per 50 kB
SendRunner.run(files, {…, void Function(int index, FileStage stage, int sent)? onFile})
```

- `offer`: the list goes along when there is one and the request stays
  within `kMaxOfferBytes`; a "400" to a request with a list → once more
  without. `atOnce` from the answer: a whole number from 1, at most
  `kUploadsAtOnce`; anything else 1.
- `upload`: `kFileHeader` when `index` is given; the answer to a
  finished file may take `sharing` times as long per buffered 50 kB (the
  runner hands in how many go at once).
- `run`: the list for files, none for a text. Up to `reply.atOnce`
  uploads at once (1 for a text). `sendingOf(n, total)` and
  `SendProgress.index` are "files over + 1", at most `total`;
  `SendProgress.sent` is what is through of finished and going files.
  A file that fails: asked how the request stands, as today; "declined"
  or "gone" or no network end the send and stop every upload that is
  going; else it counts as failed and the others go on. `onFile` for
  each start, each piece, each end; a file stopped with the send goes
  back to `waiting` with 0.

- [x] Tests (client, against a little HTTP server): the list in the
  body; a "400" with a list → a second request without; no second
  request without a list; `atOnce` read and clamped; the header.
- [x] Tests (runner, fakes): with `atOnce` 3 never more than three at
  once and all sent; with 1, or a text, one at a time in order; one of
  three fails → the others arrive, counts; the user stops with three
  going → cancelled, `done` told once; "declined" there → the rest
  stopped, "stopped there"; `onFile` and `onProgress` values.
- [x] Test (end to end, real `Receiver`): seven files, two of the same
  name from two folders, all arrive whole; the receiver saw the list.
- [x] Red, code, green, whole suite, analyze, commit.

### Task 4: `SendController`: the list before sending, and which send is shown

**Files:** `app/lib/src/send_controller.dart`, test
`send_controller_test.dart`, `fakes.dart`

**Produces:**

```dart
enum SendPhase { choosing, underWay, waiting, over }
class SendFile { name; bytes; stage; sent; Transfer? progress; }
class SendView {
  target (name); files; phase; bytes;
  String? line(Strings s); String? detail(Strings s); bool ok;
}
SendController({…, Duration closeAfter = const Duration(seconds: 2)})
SendView? get shown;
Future<void> prepare(List<PickedFile> picked);   // the list, shown
void leaveOut(int index);                        // last one out = cancel
Future<void> sendPrepared();                     // into the queue; stays shown
void closeShown();                               // the list: cancel; a send: hide
void stopShown();                                // ends that one send
void showCurrent();                              // the send in front, else the oldest that waits
```

- `prepare` with no target says so as today and shows nothing; copies
  made for sending are deleted on cancel and on leaving a file out.
- A shown send's line: the status line while it is in front; the waiting
  line of its own device with the time left while it waits; how it went
  when over.
- Opens by itself: only when a send that waited reaches its device.
  If a list, or the popup of a send that did not go, is open then, it
  opens when that is closed, if the send is still under way. Closes by
  itself: `closeAfter` after a shown send ended well. Never for a text.
- A shown send that stands behind another one that travels says
  `afterTransfer` ("Starts when the transfer under way is over.").
- `stopShown` on a send that waits ends only that send.
- Each file's stage, bytes through and `Transfer` (own `Pace`), reset at
  each try.

- [x] Tests for each line above, and: **Close** during "Sending…" then
  more progress → stays closed; a failed send stays shown; a second
  `prepare` replaces a list and deletes its copies; dispose.
- [x] Red, code, green, whole suite, analyze, commit.

### Task 5: The words

**Files:** `app/lib/src/l10n.dart`, `app/test/l10n_test.dart`

- [x] "Send 3 files?" / "Send 1 file?"; "Stop sending"; "Don't send
  this file" (the ✕); "Not sent"; "Not received"; "Failed"; "Sent" and
  "Saved" (what the tick says aloud); one file's progress ("2.1 MB of
  3.8 MB · 2 s left"); "3 files · 48 MB". Three languages, plural forms,
  in `phrases()`.
- [x] Red, code, green, commit.

### Task 6: The sending popup on the screen

**Files:** new `app/lib/src/popups.dart` (`FileRows`, `SendPopup`,
`PopupHost`), `home_screen.dart`, `window.dart`, `phone_main.dart`,
`desktop_main.dart`, `parts.dart` (`StatusView.onTap`), `widgets.dart`;
tests new `popups_test.dart`, `home_screen_test.dart`, `window_test.dart`

- **Send file** calls `send.prepare`. `PopupHost` (around the home of
  both apps) pushes a `panelRoute` that is not dismissible when
  `send.shown` appears and removes it when it goes; back is
  `closeShown`.
- A tap on the status line: `send.showCurrent()` while it is about
  sending or waiting.

- [x] Widget tests: the list with sizes, total, ✕, Cancel, Send; rows in
  each stage; Stop sending / Close; opens and closes with `shown`; 200
  files scroll; 320 × 640 in Russian and Serbian.
- [x] Pictures (throwaway `test/preview.dart`, not committed): phone and
  Mac, each phase.
- [x] Red, code, green, whole suite, analyze, commit.

### Task 7: `AppController`: the arrival, and who asks

**Files:** `app/lib/src/controller.dart`, `shell.dart` (`Incoming.files`),
`in_app.dart` (the question lists the files); their tests

**Produces:**

```dart
class Arrival { from; count; bytes; List<FileView> files; over; saved; ok; }
AppController({…, Duration closeAfter = const Duration(seconds: 2)})
Arrival? get arrival;          // what the popup shows; null when closed
void closeArrival();  void showArrival();   // Stop is cancelReceiving()
```

- (Changed while building, see the spec.) Asking stays as it is in
  every shell; `Incoming` carries the files and the in-app question
  lists them. The arrival is made when the first file of a request
  starts, from the request that was last decided about.
- A new arrival replaces the one that is shown.

- [x] Tests: rows from a list and without one; each event; over well →
  closes after `closeAfter`; stopped or a file lost → stays; no popup
  for a text, for a declined request, or before the first file; Close
  and the tap on the status; suspend; the question lists the files.
- [x] Red, code, green, whole suite, analyze, commit.

### Task 8: The receiving popup on the screen

**Files:** `popups.dart` (`ArrivalPopup`, the host), tests
`popups_test.dart`, `home_screen_test.dart`, `window_test.dart`

- [x] Widget tests: receiving with Stop / Close; over; opens over a
  sending popup; small phone in Russian and Serbian.
- [x] Pictures as in Task 6.
- [x] Commit.

### Task 9: Running it

- [x] The new sender against the receiver of 1.0.0 (a worktree of the
  tag): a short list, a list over 4096 bytes, seven files.
- [x] iPhone simulator with the played device: the list, Send, the
  bars, a device that is off and comes back, Cancel.
- [x] A second copy of the Mac app with a temporary home: the popup in
  the window, sending and receiving, and its own question window beside
  the popup.
- [x] Write down what was seen and what was not.

### Task 10: Documents, and a second pair of eyes

- [x] `README.md`, `docs/decisions.md`, `docs/how-it-works.md` (the
  wire), `docs/open-items.md`, `docs/lessons.md`, `designs/README.md`,
  the counts in `AGENTS.md`.
- [ ] A fresh reviewer reads the branch; real findings are fixed with a
  failing test first.
