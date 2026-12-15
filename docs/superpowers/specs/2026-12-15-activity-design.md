# Activity: the design

Written on 2026-12-15 for the agents who build it. The product is
described in `designs/latest/activity/GUIDE.md` (the handoff, with its
prototype and pictures); this page says what was decided, what is kept,
where it is written from, what the pages can ask, and what is left.

**Stage 1 (done, branch `tutorial`):** the records in the database, the
recording in every flow, the reads for the pages, clearing, and the
preference for thumbnails. No page, no text for the user, nothing in
`l10n.dart`: after stage 1 the app looks and behaves as before, and the
new tables fill. **Stage 2:** every page, text and native part; it starts
at "For the screens".

Activity answers "what did I send or receive, which device was involved,
and where is the file now?". It is a history of this installation.

## Decisions

Taken on 2026-12-15 while the owner was away; **awaiting the owner's
check** (`docs/decisions.md`, "Activity").

1. **Nothing new travels between devices.** The history is made of what
   this device saw itself, and never leaves it. What cannot be known
   without a change to the protocol is not recorded and not shown
   (`docs/open-items.md` lists it).
2. **How much is kept.** No end by age. The newest 2,000 operations stay
   (`kActivityKeep`); older ones go in the same transaction as the write
   that passes the limit, with their files and outcomes.
3. **Scope.** A record belongs to the circle it was made in (its public
   tag, like `device_order`). A new key or **Reset encryption**
   (`LocalStore.keepOnly`) removes the history of the circle that was
   left. Forgetting one device keeps its records, under the name it had
   then; a retry to a forgotten device is not offered.
4. **No Pause/Resume, no "Waiting for Wi-Fi", no going on from the
   middle.** The engine cannot do them and gets no new work for them. A
   retry sends a file from its start.
5. **Thumbnails** are made by the page from the local file when it shows
   it. Nothing is cached on disk and the database holds no picture.
6. **The history stays out of** the Copy report, the app's log,
   notifications and every request to another device. The log still
   names no file and no path.
7. **A text is a fact, not its words.** Time, direction, device, how it
   went. Never the body, a piece of it, the name of the file it travels
   as, or anything made from it.
8. **Rule 8 stands.** Received files are never hidden and never replaced;
   the history only reads where they are.

Rulings made while building, also awaiting the check, are in "What was
settled while building".

## What is kept

`local.db`, schema step 5 → 6 (`activitySchemaStep` in
`app/lib/src/activity_store.dart`; `LocalStore.newest = 6`). The step
touches no other table. Times are UTC milliseconds.

**`activity_ops`**: one row for one thing the user sent with one
**Send**, one request that arrived, one declined request, one text, or
one batch of an auto-sync folder, once it has reached its end.

| Column | |
|---|---|
| `id` | The local id: stable while the record is kept; never used again. |
| `circle` | The circle's tag. |
| `key` | The identity the job was given when it began: random (`newActivityKey`), said to nobody, made of nothing the job is about. Unique in a circle. Writing the same key again is the same operation. |
| `at` | When it ended. The day and the time of the group come from this. |
| `seq` | Orders two operations of the same millisecond: the later write has the higher. |
| `direction` | `sent`, `received`. |
| `kind` | `files`, `folder`, `text`, `autoSync`. |
| `result` | `done`, `partial`, `failed`, `declined`, `stopped`, `notSaved` (`activityResultOf`). |
| `attention` | 1 when `result` is not `done`. |
| `file_count`, `bytes` | The files, each once whatever the number of devices, and their sizes together as far as known. |
| `folder` | The folder's own name, for `folder` and `autoSync`. |
| `rule` | The id of the auto-sync rule. |
| `retry_of` | The `id` of the operation that this one tries again. |
| `search` | `folder` in small letters. |

**`activity_files`**: (`op`, `item`) is the key. `item` is the file's
identity inside the operation: its place in what was confirmed, as text
(`r<row>` for a file a sender did not list, `n<i>` for a saved name no
event told of). Never made from a name, a size or a time, so two files
of one name in different folders stay two. `place` (the order), `name`
(as it was sent; empty when the other device never said it), `folder`
(below what was sent, parts joined with `/`; for a file that is here,
the folder it has here), `bytes`, `local_name` and `local_path` (the
name and the place on this device, when it is here), `category`
(`media`, `document`, `other`, by the ending), `search` (the names and
the folder in small letters).

**`activity_outcomes`**: (`op`, `item`, `peer`) is the key: exactly one
outcome for each file and device. For a text, and for a request of which
no file is known, `item` is `''`. `peer` (the id), `peer_name` (the name
at that time), `outcome`, `why`, `saved_as` (the name the other device
said it saved the file under), `copy` (a copy the user asked for),
`search` (the device's name in small letters).

| `outcome` | Meaning | Success |
|---|---|---|
| `delivered` | The device confirmed the file. | yes |
| `alreadyThere` | The check found the same file there; nothing was sent. | yes |
| `received` | Saved on this device (a text: it arrived). | yes |
| `notSent` | It did not get to the device. | |
| `declined` | The request was declined (there, or here). | |
| `stopped` | The transfer was stopped before this file got there. | |
| `notSaved` | It was on its way to this device and was not saved. | |

`why` (`ActivityWhy`), only where it is known: `notFound`,
`connectionLost`, `noAnswer`, `cantSave`, `busy`, `outdated`, `stale`,
`stoppedThere`, `keyChanged`, `unreadable`, `cutOff`.

`result` from the outcomes: all successes → `done`; else any `stopped` →
`stopped`; else some success → `partial`; else all `declined` →
`declined`; else `failed` (sent) or `notSaved` (received).

The database holds names, sizes, times, paths on this device and
devices' names. No text, no contents, no picture, no key, no code, no
token (tested: the columns, and that a sent and a received text leave no
word in any table).

## Where it is written from

Every flow calls `Activity.record(ActivityDraft)` at its end, through
`AppController.activity`. `record` never throws and never waits; a
failure is one log line without a name, and the transfer is over as it
was. Live work is not in the history: a record appears when the
operation ends.

| Flow | Where | One operation is |
|---|---|---|
| A send by hand | `SendController._finish`, when the last send of a `_Group` is over (`_record`, `_recordOf`) | One **Send**, however many devices. The key is `_Group.activityKey`, made at `_enqueue`. |
| Files that arrive | `AppController._decide` and `_onEvent` tell `ArrivalRecorder` (`activity_recording.dart`); it writes at `BatchFinished` | One request (`Offer.id`), with a key of its own. |
| A declined request | `_decide`, when the user's answer is no | One request. |
| A text that arrives | `_onEvent`, `TextReceived` | One text. |
| An auto-sync batch, sending | `SyncManager._batch` (a wrapper around the batch itself, `_copyBatch`) | One batch to one device. |
| An auto-sync batch, receiving | `SyncIncoming._finished`, before the "save quietly" return | One `SyncBatchFinished`. |

`attachActivity(app, known)` (`activity_recording.dart`) makes the
`Activity` on the database of the known devices and gives it to the
controller; `desktop_main.dart` (Mac and Windows) and `phone_main.dart`
call it before `app.start()`. `AutoSync.attach` hands
`() => app.activity` to both sides of auto-sync.

### A send by hand

- Files: one row of the first `_Send` for each file (`item` = its index
  in what was confirmed), with the source's path, unless the file is a
  copy made only for sending (`_Group.copies`), which is deleted
  afterwards: then no path is kept.
- `kind` is `folder` when every file lies in a folder and all share the
  first part (`sharedTopFolder`), else `files`; a text is `text`.
- For each device and file: `FileStage.done` → `delivered` (with
  `savedAs`, and `copy` for a wanted copy); `skipped` → `alreadyThere`;
  else by how that device's send ended: `declined` → `declined`;
  `cancelled` → `stopped`; `keyChanged` → `stopped` + `keyChanged`;
  `cancelledThere` → `stopped` + `stoppedThere`; `notFound`,
  `connectionLost`, `noAnswer`, `cantSave`, `busy`, `outdated`, `stale` →
  `notSent` with that `why`; ended `done` with the file not there →
  `notSent` (`unreadable` when it could not be read); no result at all →
  `notSent`. A timeout is never a decline.
- **The live Resend** (the result page's own) ends the same `_Group`
  again: the same key, so the same record is brought up to date, with a
  new `at`. **A retry from the history** is a new **Send** and a new
  record (below).
- `Confirmed.nothing` (everything is everywhere) never reaches
  `_enqueue`: nothing is recorded. A list that is given up records
  nothing. A send that is still waiting when the app closes records
  nothing.

### What arrives by hand

`ArrivalRecorder` keeps, for each open request, the `Offer` and what the
receiver told of each row.

- `offered` at the decision point; `accepted` when the answer is yes or
  nobody is asked; `declined` when the answer is no. A request the
  sender withdrew (`OfferWithdrawn`), and one that was open when the app
  stopped listening, is forgotten first: closing the question for the
  user is not their decline.
- `FileSaved(index, row, name)`: the file on `row` is the `index`-th
  saved, which is its place in `BatchFinished.names`: the path it has
  inside the receiving folder (`Trip (2)/Day 1/a.jpg`), so the record
  has the real saved name and the original one (`Offer.files[row]`).
- At the end: each listed file is `received`, or `stopped` when the
  user stopped here, or `notSaved`. A file that came without being
  listed (a sender from before) is recorded with the name it has here
  and no original name. A saved name that no `FileSaved` told of is
  recorded as a file of its own, `received`. With no file known at all
  the request has one outcome with `item` `''`; no file is made up from
  the count.
- `cutOff` (from `_stopReceiving`): a request whose end the receiver did
  not tell any more is recorded with what is known to be saved and
  `why` `cutOff`.
- Whether the user wanted a notification, the folder opened or neither
  plays no part.

### Auto-sync

Recorded apart from manual work (`kind` `autoSync`, with `rule` and the
folder's name), on both devices, each from what it saw itself.

- **Sending:** the files of a batch that the device confirmed:
  `delivered` (also one that the device's book confirmed after a lost
  answer) and `alreadyThere` (matched in the check). **A batch in which
  nothing was sent and confirmed records nothing**: one that found
  everything there, one that did not get through. Auto-sync tries again
  by itself, and its own pages say how it stands.
- **Receiving:** `SyncBatchFinished.names`, what was written now, each
  with the path it has here and its size read from the file. What was in
  the book already (`already`) is not a second arrival and is not
  recorded. A batch that saved nothing records nothing.
- The history reads nothing from and writes nothing to the tables of
  auto-sync. Clearing the history leaves `sync_delivered`, `sync_book`
  and `sync_arrived` as they are, so nothing is copied again (tested on
  both sides).

### Clearing, and a late write

`Activity.clear()` deletes the three tables in one transaction and
returns `true`; when that fails it returns `false` and every record is
as it was. It touches no file, no transfer, no device, no order, nothing
of auto-sync and not the thumbnails preference.

Writes are made at once, in the call that tells of the end, so there is
no queue of late writes. For a caller that does hold a write back,
`record(draft, generation: g)` drops it when `Activity.generation` is no
longer `g` (it counts the clearings of this run). A job that really ends
after the clearing writes with the generation of then, and makes a new
record, with a new id, also under a key that was cleared.

## The API

All in `app/lib/src/`. `activity.dart` exports the types of
`activity_store.dart`.

```dart
// activity.dart
String newActivityKey();
String? sharedTopFolder(Iterable<String?> folders);

class Activity extends ChangeNotifier {          // app.activity
  Activity({required ActivityStore? store, required String? Function() circle,
      DateTime Function() now, DateTime Function(DateTime utc)? localOf,
      bool Function(String path)? exists, void Function(String)? log,
      int keep = kActivityKeep});

  bool get available;      // a database and a circle
  bool get failed;         // the last read or write failed
  int get generation;

  int? record(ActivityDraft draft, {int? generation});
  void circleChanged();

  bool get isEmpty;                                   // no record at all
  ActivityPage? page({ActivityFilter filter, ActivityCursor? after, int limit = 50});
  List<ActivityDay> days([ActivityFilter filter]);    // totals over all records
  ActivityDay dayOf(DateTime at);
  ActivityOp? op(int id);
  List<ActivityFile> files(int op, {ActivityFilter? filter});
  List<ActivityFileOutcome> outcomes(int op, {String? item});
  List<ActivityPeer> peers();
  List<ActivityUnfinished> unfinished(int op, {bool Function(String peerId)? known});
  ActivityFileState fileState(ActivityFile file);     // here, gone, unknown
  DateTime localOf(DateTime utc);                     // the clock a record's time is shown by
  bool clear();
}

// activity_store.dart
class ActivityFilter { direction?, peer?, category = all, query = '' }
enum ActivityCategory { all, media, documents, text, folders, autoSync, attention }
class ActivityOp { id, at, seq, direction, kind, result, fileCount, bytes,
    matched, folder, rule, retryOf, peers, counts; count(outcome); attention }
class ActivityFile { op, item, place, category, name, folder, bytes,
    localName, localPath; shownName; renamed }
class ActivityFileOutcome { op, item, peer, outcome, why, savedAs, copy }
class ActivityUnfinished { file, outcome }
class ActivityPage { ops, next }        // next: where the following page begins
class ActivityDay { date, kind (today / yesterday / earlier), thisYear, transfers }

// activity_recording.dart
Activity attachActivity(AppController app, KnownDevices known, {now, log});
class ArrivalRecorder { … }             // the controller's
ActivityDraft syncArrivalRecord({…});
ActivityDraft? syncBatchRecord({…});

// send_controller.dart: a retry from the history
Future<void> prepare(List<PickedFile> picked,
    {PickSource from, List<SavedDevice>? to, int? retryOf});

// settings.dart / controller.dart
bool Settings.activityThumbnails;                 // default true
Future<void> AppController.setActivityThumbnails(bool value);
```

How the reads behave:

- **Pages** are of operations, newest first (`at`, then `seq`), by a
  cursor: an operation is never split or repeated, and one that is
  written while the list is read does not move the pages after it. The
  files of a group are read when it is opened (`files`).
- **A filter** narrows by direction, by one device (a send to two
  appears once when either matches), by one category and by a query,
  together. `text`, `folders`, `autoSync` are kinds of operation;
  `media` and `documents` are operations with such a file; `attention`
  is `result` ≠ `done`.
- **Search** is trimmed and whatever the case (also for letters that are
  not Latin: the `search` columns are in small letters), over the name a
  file has here, the name it was sent under, folders and devices' names.
  It is no pattern (`%` and `_` are letters). A query that matches the
  operation's device or folder keeps the whole operation; one that
  matches files keeps those.
- **`ActivityOp.matched`** is how many of its files the filter lets
  through; with `fileCount` it is "2 of 10". `files(op, filter:)` gives
  exactly those; `files(op)` gives all (**View all**). Under
  `attention` only the files that did not get somewhere match.
- **Days** are days where the device is (`localOf`, by default the
  system's zone), so a day with a clock change is one day; `kind` comes
  from the clock that was given (`now`). `days(filter)` counts all
  matching records, not a page.
- **`fileState`** looks at the disk each time and keeps nothing: a
  receipt stays a receipt when its file is gone.

## For the screens

`app.activity` may be `null` (tests) or not `available` (no database, no
key): then there is no history to show. Listen to it
(`addListener`) for a new record, a clearing and a new circle.

| The guide's | Call |
|---|---|
| **No activity yet** | `activity.isEmpty` (ask `failed` first) |
| **No matching transfers** | `!isEmpty` and `page(filter:).ops` is empty; offer **Clear filters**, never clearing the history |
| The storage failed | `activity.failed` after a read gave `null`; `!activity.available` without a database. Reading again tries again. |
| Day headings, "3 transfers" | `activity.days(filter)`: `kind` (Today, Yesterday, a date; the year when `!thisYear`), `transfers`. Ask again at local midnight and when the app comes back. |
| The list | `activity.page(filter:, after:, limit:)`, then `page.next` for more. Put each op under `activity.dayOf(op.at)`. |
| A transfer's header | `op.direction`, `op.peers` (one name, or "2 devices"), `op.at`, `op.fileCount`, `op.bytes`, `op.folder`, `op.kind == autoSync`, `op.count(alreadyThere)` (skipped), `op.result` and `op.count(notSent / stopped / declined / notSaved)` ("1 failed") |
| A group's files (lazily) | `activity.files(op.id, filter: filter)`; "2 of 10" is `op.matched` of `op.fileCount` |
| **View all N files**, transfer details | `activity.files(op.id)`, `activity.outcomes(op.id)` |
| A single-file or text record opens directly | `op.fileCount <= 1` |
| A file's detail | `ActivityFile` (`shownName`, `name`, `renamed`, `bytes`, `folder`, `localPath`), `activity.outcomes(op.id, item: file.item)`: one line for each device with `peer.name`, `outcome`, `why`, `savedAs`, `copy` |
| Numbered copy ("Original name") | `file.renamed`: `file.localName` first, `file.name` as the original |
| Already there | `outcome == alreadyThere` |
| A text | `op.kind == text`; `activity.outcomes(op.id)` (one for each device, `item` `''`). No preview, copy or resend: nothing of the text is kept. |
| Auto-sync, folder | `op.kind`, `op.folder`, `op.rule` |
| **File no longer here** / **Original unavailable** | `activity.fileState(file)`: `gone`; `unknown` when no path was ever kept (a copy made for sending, a file that was not saved). Check again right before opening, revealing or retrying. |
| Thumbnail | From `file.localPath` when `fileState` is `here`, `file.category == media` and `app.settings.activityThumbnails`. Made when shown, kept nowhere. |
| **View file**, **Show in folder** | The shell (`showInFinder` and what stage 2 adds), with `file.localPath` |
| Search, All / Sent / Received | `ActivityFilter(query:, direction:)` |
| The filter sheet | `activity.peers()` for the devices; `ActivityCategory` for the seven categories |
| **Needs attention** | `ActivityCategory.attention`. "File no longer here" is not part of what the store filters: see "Left for stage 2". |
| **Retry for iPad only**, **Retry N unfinished files**, **Send again** | `activity.unfinished(op.id, known: (id) => app.knownDevices.containsKey(id))`: the exact pairs. Then, for each device, `send.prepare([PickedFile(File(path), folder: file.folder), …], to: [SavedDevice(id:, name:, address:)], retryOf: op.id)`, which opens the review; **Send** is `send.confirmChecked()`, Back is `send.closeShown()`. The chosen devices on Home are not touched. |
| Recipient offline at a retry | The review's own check (`send.shown.check`, `DeviceCheckState.offline`) and `send.recipients` |
| Live work above the results | As Home has it: `homePanelsOf(app, send, sync:)`, `send.showCurrent()`, `app.showArrival()` |
| **Show photo thumbnails** | `app.settings.activityThumbnails`, `app.setActivityThumbnails(value)` |
| **Clear history** | `activity.clear()`: `true` → the empty list; `false` → say that it could not be cleared, the records are there |

Every text is stage 2's, in `l10n.dart`, in three languages; the guide's
table has starting translations.

## What was settled while building

Awaiting the owner's check with the decisions above.

1. **A stopped transfer is `stopped` also when something of it got
   there** (the guide's Weekend: one delivered, five stopped), not
   `partial`.
2. **A send whose check at its start finds everything there** (the
   device was away at the review) is recorded, with `alreadyThere`: the
   user confirmed a **Send**. Only `Confirmed.nothing` records nothing.
3. **A request that was accepted and brought nothing** is recorded as
   `notSaved`. The receiver cannot tell whether the sender stopped, the
   connection broke or the disk was full: there is no `why`.
4. **Auto-sync failures are not in the history** (see "Auto-sync").
5. **`folder` of a received file is the folder it has here**
   (`Trip (2)/Day 1`), and the operation's `folder` the name the folder
   got here.
6. **The peers of the filter** are in the order of their newest record.
7. **A retry is one review for one set of devices.** `prepare(to:)`
   sends every file of the list to every device of `to`. When the
   unfinished pairs differ by device, stage 2 makes a review for each
   device, or one review for all and lets the check for duplicates leave
   out what is there.
8. **`retry_of` may point at an operation that is gone** (retention,
   clearing): `activity.op(id)` is then `null`.

## Stage 2, part A: the pages (built 2026-12-15)

Built: the clock on Send and Help's move, the list, search and filters,
the records, the wide window's two panes, what runs above the results,
and the privacy page. `docs/how-it-works.md` ("Activity", "The pages")
says where each is; `docs/decisions.md` ("The pages") what was ruled.

Added to the API for it: `Activity.localOf` (the time of day of a
record), and on the shell `openFile`, `opensFiles` and `revealsFiles`
(`shell.dart`).

For part B (the retries):

- A record is `ActivityRecord` (`activity_detail.dart`); the buttons
  that try again go where `ValueKey('activity-retry')` stands, over
  **View file**. It has `widget.op`, `widget.file` and
  `widget.activity`; it has no `SendController` yet: hand one down
  through `ActivityContent` (the page and the pane both build it).
- A record is opened with `ActivityRecordPage.open(context, app,
  activity, ActivityTarget(op.id, item: file.item))` on a phone and in a
  narrow window; in a wide one `ActivityScreen` shows the same
  `ActivityContent` in its pane (`_show`).
- **Retry N unfinished files** belongs on the whole transfer:
  `ActivityTransfer` in the same file.

## Left for stage 2, and not built

- Every page, text, icon and native part of the guide; the route from
  the clock on Send; Help's move; opening and revealing a file on each
  system (`showInFinder` is empty on Android at this tag).
- **Needs attention does not include a record whose only trouble is that
  its file is gone**: that is looked at live (`fileState`). To put such
  records into the filter the page has to look at the files of the
  records it shows; the store cannot, and should not walk 2,000
  operations' files on disk for a filter.
- Lost access as something else than "gone": `fileState` says `gone`
  for both.
- Thumbnails; "discard stale previews" is the page's, since nothing is
  cached.
- Not recorded, because nothing tells this device: the name a receiver
  saved a file under when its answer was lost; why a file was not saved
  here; a decline on the other device of an auto-sync question; a send
  that was still waiting when the app closed. See `docs/open-items.md`.
- Nothing of stage 1 was run on a device, an emulator or a simulator:
  only the Dart tests.

## Stage 2, part B: sending again, and Android (built 2026-12-15)

Built: the retries of a record and of a transfer, **Choose original
again**, the review's part of a retry, and **View file** / **Show in
folder** on Android. `docs/how-it-works.md` ("Activity") says where
each is, `docs/decisions.md` ("Sending again") what was ruled,
`docs/open-items.md` what was seen and what was not.

Added to the API: `activity_retry.dart` (`RetryOffer`, `retryOffer`,
`startRetry`, `chooseOriginalAgain`, `chooseAgainTargets`,
`retryHave`); `SendView.retryOf` and `SendView.awaited`;
`SendController(lookEvery:)`; `Shell.revealFile`. Ruling 7 above was
settled as "one review for all, and the check for duplicates".
