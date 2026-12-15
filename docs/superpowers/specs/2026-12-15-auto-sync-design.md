# Auto-sync folders: the design

Written on 2026-12-15 for the agents who build the app side. The product
is described in `designs/latest/auto-sync/GUIDE.md` (the handoff); this
page says what was decided, what travels between devices, what the
receiving side does already, and how the app side is proposed to be
built. The owner was away and said to decide; the decisions below are
final for now and are his to change.

**Stage 1 (done, this branch):** `protocol/lib/sync.dart`,
`receiver/lib/src/sync_book.dart`, the routes in
`receiver/lib/src/receiver.dart`, tests in `protocol/test/sync_test.dart`
and `receiver/test/receiver_sync_test.dart`. **Stage 2 (done, this
branch):** the engine in the app, without any page: "The app side, as
built". **Stage 3:** the pages, the texts and the documents; it starts
at "What stage 3 gets".

## Decisions

1. **Who can be a source.** Mac, Windows and Android (real paths;
   Android has all-files access). iPhone and iPad only receive: the app
   cannot come back to a picked folder there.
2. **When it works.** While the app runs (Mac menu bar, Windows tray,
   Android while the receiving service keeps the app alive). No new
   background mechanism. On start, wake and reconnect it reconciles.
3. **One way, adding only.** A copy from the source to each receiver.
   Deletions and edits are never mirrored; nothing is ever replaced
   (rule 8: a second file of a name becomes `name (2).ext`).
4. **Permission** lives on the receiving device, for one (sender device
   id, rule id), with a scope: `new` (files added after the rule started
   for that device) or `all` (the earlier ones too). A rule is one source
   folder; another folder is another rule with another id.
5. **Identity** is the sender's device id inside the circle's encrypted
   connection. All devices of a circle are one person's own, and all hold
   the same key. **Known limit:** there are no keys per device, so any
   device of the circle could name another's id. A permission therefore
   guards against mistakes and surprises, not against one of the user's
   own devices turned hostile.
6. **Where files go.** One folder for a rule on each receiver: by default
   `<receiving folder>/<source folder's name>`; the receiver's user may
   choose another where the system has a folder chooser. A change is for
   what is saved from then on.
7. **After files arrive**, set on the receiver for each incoming rule:
   notify (default), open the folder (computers only), save quietly.
8. **No loops.** On one device a source folder may not contain, equal or
   lie inside the receiving folder or the folder of any incoming rule;
   and every path that auto-sync saved is remembered and is never sent on
   by a rule.
9. **Devices from before** keep working and never get an unattended
   upload: a sender uses auto-sync only with a device that says `sync`.

## On the wire

All of it is added. HTTPS to port 8765 with the bearer, like a send
(`docs/how-it-works.md`, "A send, on the wire"). Every JSON answer also
has `who`. Names and parsing: `protocol/lib/sync.dart`.

**A device says it can**: `sync=1` in its announcement TXT (`kSyncKey`,
`kCanSync`; `announcer.dart`, read into `FoundDevice.syncs` by
`finder.dart` and `direct_search.dart`) and `"sync": true` in `GET /who`
(only when the receiver was given a book, which the app does when it
has a database). A device that does not
say it answers the paths below with `404` and **would take a request
marked with a rule for one sent by hand**: never send it one.

**Ids.** A rule id is 16 lowercase hex (`newRuleId`, `isRuleId`). A
delivery id is 1–64 of `A-Z a-z 0-9 _ -` (`isDeliveryId`); the sender
makes it with `syncDeliveryId(rule, path, bytes, modified)`: the SHA-256
of the rule, the path inside the source folder (parts joined with `/`),
the size and the time of change in ms. The receiver reads nothing from it.

### `POST /sync/ask`

```json
{"from": {"id": "…", "name": "Pixel 8"}, "to": "<receiver's id>",
 "rule": "<16 hex>", "folder": "Screenshots", "scope": "new" | "all",
 "count": 42, "bytes": 86000000, "again": true}
```

`folder` is the source folder's own name (one name, not hidden, no path;
else `400`). `count` and `bytes` are only for the question; no file name
travels before the user allowed. `again` is sent only when the sender's
user asked once more by hand. At most 64 KB.

Answer: `{"state": …, "scope": …, "wider": …, "who": …}`

| `state` | Meaning |
|---|---|
| `asking` | The user is being asked. Ask again later (the same request). |
| `allowed` | Allowed for `scope` (`new` or `all`). `wider`, when there, says how a later question for the earlier files stands: `asking` or `declined`. New files are allowed whatever `wider` says. |
| `declined` | The user said no. |
| `stopped` | The user allowed it once and then stopped receiving. |
| `other` | The request names another device than the one that got it. |

Rules (`SyncRecord.asked`, tested through the route):

- Asking again returns how it stands and never asks the user again.
- While a question is open, a request that says something else (scope,
  count, bytes, folder name, sender's name) updates the open question;
  the user is not asked anew.
- After `declined` or `stopped`: the user is asked again only with
  `"again": true` (which makes it `asking`, once).
- `all` after `new` is allowed: answer `allowed` + `scope: new` +
  `wider: asking`; the `new` permission stays in force. A "no" gives
  `wider: declined` (asked again only with `again`); a "yes" gives
  `scope: all` and no `wider`.
- `new` when `all` is allowed: `allowed`, `scope: all`.
- A rule the sender ended (below) is asked about like a first one, and
  nothing of the old permission or folder is kept.

### `POST /sync/<rule>/end`

Body `{"from": Peer, "to"?: id}`. The sender stopped the rule or took
this device out of it. Answer always `{"state": "ended"}` (also for an
unknown rule, and twice). A rule that was `asking` or `allowed` becomes
`ended`; one that was `declined` or `stopped` stays that. Files stay. An
open batch of the rule is ended.

### Files: `POST /offer` with `"sync": "<rule>"`

The request of a send, with two more keys: `sync` and, for a batch of
earlier files, `"scope": "all"` (default `new`). Only `kind: files`; a
bad rule or scope is `400`. A `plan` is passed by.

| Answer | When |
|---|---|
| `{"state": "accepted", "id", "atOnce"}` | The rule of `from.id` is allowed for that scope. **At once, whatever "Ask me first" says;** `decide` is not called. |
| `{"state": "unapproved", "why": …}` | Not allowed; nothing written, nobody asked. `why`: `never` (nobody was asked, or the device keeps no rules), `asking`, `declined`, `stopped`, `ended`, `scope` (allowed for new files only, and the batch said `all`). |
| `{"state": "busy"}` | Any request by hand is open (asking or accepted), **also one of the same sender**; or a batch of another rule or sender. Only a batch of the same rule of the same sender is replaced by a new one. |
| `{"state": "unavailable"}` | The rule's folder cannot be written to. |
| `other` | As for a send. |

A request by hand never waits for a batch of a rule: it ends that batch
at once (the file that is arriving is dropped, what arrived whole stays),
and the batch's sender then hears `gone` / `409 no offer` and comes again
later.

**Uploads** are `PUT /upload/<name>` as ever, with `x-offer`, and:

- `x-sync-file: <delivery id>`: required (`400 bad delivery` without).
- `x-folder`: the folder of the file **inside the source folder**, parts
  joined with `/`, as one URL component; none for a file at the top. The
  source folder's own name is not in it: the receiver saves into
  `<rule's folder>/<x-folder>/<name>`, into the folders that are there
  (no numbered folder, batch after batch).
- A folder that cannot be one here (`..`, hidden, absolute, deeper than
  24) is `400 bad folder`: nothing is saved "beside the others" as for a
  send by hand. A link, or a file where a folder would be, on the way is
  `409 bad place`. A bad name is `400` as ever.
- A name that is taken gets the next free one (`a (2).png`); the answer's
  `x-saved-as` says the path inside the rule's folder.
- The permission is looked at again for every upload: after **Stop
  receiving** the next file is `409 no offer` and the batch is `gone`.
- **The book.** After a file is whole and in place, and before
  `200 saved` goes out, the receiver writes down delivery id → saved
  path. An upload whose delivery id is in the book is read to its end and
  answered `200 saved` with the same `x-saved-as`, and nothing is
  written: also when the user has deleted the file since. If the book
  cannot be written, the file just saved is removed and the answer is
  `500`. The same delivery arriving twice at once: the second is
  `409 arriving`.
- Half files are `*.screensync.part` and are deleted on a break, as ever.

`GET /offer/<id>` and `POST /offer/<id>/done` as ever.

### `POST /sync/<rule>/known`

Body `{"from": Peer, "to"?: id, "ids": ["<delivery id>", …]}` (at most
500). For an allowed rule:
`{"state": "allowed", "known": [{"id": "…", "as": "Trip/a.png"}, …]}`,
only the ids that are in the book. Else `unapproved` + `why`. For the
sender to settle what it does not know the end of, without sending the
bytes again.

### `POST /check` and `/check/same` with `"sync": "<rule>", "from": Peer`

Both keys or neither (`PresenceRequest.sync`, `.from`; the same for
`SameRequest`). With them the files are looked for in the rule's folder,
by the same rules as ever (`folder` of an item is the path inside the
source folder), and `place` is that folder's token. For a rule that is
not allowed: `{"state": "unapproved", "why": …}`, no `items` (which the
existing `PresenceReply.fromJson` reads as no answer). A device without a
book answers `unapproved` too: it never looks in its receiving folder
for a rule.

## The receiving side, as built

`Receiver.start(…, syncBook: SyncBook?)`. Without a book: no `sync` in
`/who`, the three `/sync` routes are `404`, a request or a check that
names a rule is `unapproved`/`never`.

```dart
abstract interface class SyncBook {            // synchronous: sqlite3 is
  SyncRecord? rule(String sender, String rule);
  void save(SyncRecord record);
  String? delivered(String sender, String rule, String delivery);
  void deliver(String sender, String rule, String delivery, String savedAs,
      {required String destination});          // must be on disk on return
}
```

`SyncRecord` (never changes; each step gives a new one): `sender` (Peer),
`rule`, `folder`, `state` (`asking`, `allowed`, `declined`, `stopped`,
`ended`), `scope` (what is allowed), `wider` (`asking`, `declined` or
none), `askedScope`, `count`, `bytes` (of the last question),
`destination` (a path, or none: `<receiving folder now>/<folder>`).
Steps: `SyncRecord.asked(now, ask)` (the receiver calls it),
`answered(allow, destination:)`, `stoppedHere()`, `movedTo(path)` (the
app calls these and saves the result), `endedBySender()`.
`MemorySyncBook` is for tests.

**The app answers a question by writing to its book**, not through the
receiver. When allowing, write the destination into the record, so that a
later change of the receiving folder does not move the rule's folder.

Events are on a stream of their own, `receiver.syncEvents` (a new kind
on `events` would break the app's exhaustive `switch`). A batch of a
rule tells **nothing** on `events`.

| Event | The app should |
|---|---|
| `SyncAsked(record, fresh)` | With `fresh`: show **Allow auto-sync?**. Without: refresh the open question, no new prompt. |
| `SyncEnded(record)` | Close an open question; mark the incoming folder as ended. |
| `SyncBatchStarted(id, rule, from, count, bytes, folder)` | Show "Receiving". |
| `SyncProgress(id, rule, from, done, count, received, bytes)` | Progress. |
| `SyncBatchFinished(id, rule, from, folder, names, already)` | Once a batch. `names` were written now (paths inside `folder`); `already` were in the book. With `nothingSaved`: no notification, no window. |
| `SyncFolderUnusable(rule, from, folder)` | Show the problem on that incoming folder. |

`Receiver.cancel()` also stops an open batch of a rule (the sender then
reads `declined` for that batch only; it is not a revocation).

## The app side, as built (stage 2)

No page, no text for the user, nothing in `l10n.dart`: stage 3 draws on
what is listed under "What stage 3 gets" below. Files, all in
`app/lib/src/`:

| File | What |
|---|---|
| `sync_store.dart` | The tables (one step of `LocalStore`, schema 4), the cleanups, `SyncStore` (reads and writes), the row classes. |
| `sync_scan.dart` | One look into a folder (`scanSyncFolder`), what is left out, `syncFoldersOverlap`. |
| `sync_manager.dart` | `SyncManager`: the rules of this device at work, and what a page shows of them. |
| `sync_incoming.dart` | `SyncIncoming`: the receiver's `SyncBook` on the database, the questions, the incoming folders, the one action after a batch. |
| `sync_wiring.dart` | `AutoSync.attach(…)`: makes both and ties them to the controller, the client and the list of devices. |
| `peer_client.dart` | `whoSyncs`, `syncAsk`, `syncEnd`, `syncKnown`, `syncPresence`, `syncSame`; `offer(…, sync:, syncScope:, onUnapproved:)`; `upload(…, delivery:)`. |

Tests: `app/test/sync_store_test.dart`, `sync_scan_test.dart`,
`sync_incoming_test.dart`, `sync_manager_test.dart`,
`sync_wiring_test.dart`, with `sync_helpers.dart` (timers a test fires
itself, a whole receiving device, a client that loses an answer). They
run against the real receiver on loopback and wait for no clock.

### Tables in `local.db` (step 3 → 4, `syncSchemaStep`)

One step that touches no other table. Everything has a `circle` column
(the circle's tag). `LocalStore.keepOnly` drops all of it for the
circles that are left (`clearSyncExcept`); `LocalStore.forget` drops
what belongs to one device (`forgetSyncDevice`): it as a destination,
and its own rules and their book here. The paths in `sync_arrived` stay
when a device is forgotten.

- `sync_rules`: `id`, `path`, `name`, `scope`, `paused`, `ended` (the
  user stopped it; the row stays until every device was told),
  `created_at`, `last_scan_at` (the last look that could read the
  folder), `last_scan_ok` (it saw all of it), `problem` (`gone` /
  `noAccess`).
- `sync_destinations`: (`rule`, `device`): `name`, `state` (`asking`,
  `allowed`, `declined`, `stopped`), `scope_allowed`, `wider`,
  `baseline_at`, `asked_at`, `again`, `last_confirmed_at`,
  `saved_count`, `matched_count`, `end_due` (the `/end` still has to
  reach the device), `problem` (`full`).
- `sync_baseline`: what was in the folder when the device was added.
- `sync_pending`: references to what waits: `delivery`, `existing`
  (needs the scope `all`), `tries`, `tried` (an upload was started and
  its end is not known: the book is asked first), `last_error`
  (`unreadable`, `refused`, `unsure`).
- `sync_delivered`: `sha256`, `delivery`, `saved_as`, `how` (`saved` /
  `matched`), `at`, `gone` (the file left that path here).
- `sync_incoming`: the fields of `SyncRecord`, plus `after_arrival`,
  `saved_count`, `last_saved_at`, `asked_at`.
- `sync_book`: delivery → `saved_as`, `destination`, `at`.
- `sync_arrived`: every whole path auto-sync saved a file under (as
  `syncPathKey` writes it): never sent on by a rule.
- `sync_peers`: the devices that said `sync` (so `known_devices` has no
  new column).

The database holds folders' paths, files' names and SHA-256s: a rule is
made of them. No contents, no key, no code. The log names no file, no
folder, no digest and no address (tested).

### What was settled beyond the proposal

1. **Whether a device knows auto-sync** is asked of the device itself
   (`GET /who`, through the circle's client) before the first question,
   and remembered in `sync_peers`. The announcement says `sync=1` too
   and `FoundDevice.syncs` reads it, but the manager does not rely on
   the list of devices for it. A device that said yes and later answers
   `404` is asked who it is again and shows as "needs an update".
2. **Finding a device.** The list of devices is searched only while the
   window is open. For a device that work waits for and that the list
   does not show, the manager runs `Search.find` itself: at once on a
   reconnect or **Check now**, else spaced out (25 s, 1, 2, then every
   5 minutes). A device there is nothing to do for is never looked for,
   and nothing is asked of it.
3. **The baseline** is the look taken at **Start auto-sync** (or when
   the device is added, or at **Ask again** after a no). A file whose
   time of change lies in the last two seconds of that look counts as
   new, not as "was there": it is being written right now. Later, "new"
   is "a path that is not in the baseline and was not delivered",
   never a time.
4. **Written.** A file counts on the second look that finds it with the
   same size and time (2 s apart after a change; 30 s apart else). The
   first look after a start of the app proves nothing by itself.
5. **Renames.** A new path with the size and SHA-256 of a delivered
   file that left its path is that file: not sent. A new path with the
   size *and time* of a baseline file that left its path is that
   earlier file renamed (no hashing of the archive). A delivered path
   that was seen gone and is there again is a new file (the next free
   name on the receiver); an edit in place is not sent.
6. **Every file that is uploaded is hashed first** (once more than the
   proposal said): the digest is needed for the check, and to know the
   file again after a rename.
7. **A batch names no files in its request** (`files` is left out of
   `POST /offer`): names travel only in the check and in the uploads,
   both of which the receiver gates on the permission.
8. **Batches:** 50 files or 200 MB; a file over `SendRunner.kAloneOver`
   alone, after the small ones; new files before earlier ones; a batch
   of earlier files says `scope: all`. Uploads go through `SendRunner`
   itself (with `retries: 0`: a broken connection ends the batch, and
   the book is asked before anything goes again).
9. **Waits.** After no answer, `busy`, `unavailable`, a batch the other
   user cancelled, or a send by hand in the way: 5 s, 15 s, 45 s, 2 min,
   then every 5 min, for that rule and device. A question that is still
   open is asked again after 5 s, 30 s, 2 min, then every 5 min (5 s
   then every 30 s while `SyncManager.watching` is set by an open
   page). A reconnect (`deviceSeen`) and **Check now** try at once.
10. **A file that does not go through** (cannot be read here, refused
    there) is tried three times by itself, then waits for **Check now**.
    One the other device "cannot tell" about is never sent blind.
11. **`unapproved`:** `never`, `ended`, `asking` → asked like a first
    time (no `again`), never read as a yes; `declined`, `stopped` → the
    state is shown, what waited is dropped, nothing more is asked;
    `scope` → the earlier files wait, new files go on.
12. **Ask again** after `declined`/`stopped` takes a new baseline: what
    appeared while the device said no is not sent afterwards.
13. **Stop** deletes the rule's rows once every device was told
    (the proposal kept the delivered rows; with the rule gone nothing
    reads them). A device that was never asked is not told.
14. **Open questions are capped at 10** on a receiving device. A
    further one is answered `asking`, not kept and not shown; it is
    kept when its sender asks again and there is room.
15. **When a destination is allowed its path is written into the
    record**, so a later change of the receiving folder does not move
    it. A destination may not overlap a source of this device
    (`IncomingRefusal.overlap`), and a source may not overlap the
    receiving folder, an incoming destination or another source.
16. **A database that could not be opened** and was started anew
    (`LocalStore.startedAnew`) holds no rules: nothing is copied, and
    `SyncManager.lostRules` says so until acknowledged. One that fails
    while the app runs suspends auto-sync (`suspended`, `recover()`).
    Without a database a device does not say `sync`.
17. **The key changes** (`AutoSync` listens to the controller): batches
    stop, and the store's own cleanup has dropped the circle's rows.

### What stage 3 gets

`AutoSync` is handed to `DesktopApp(sync:)` and `PhoneApp(sync:)`;
`sync.manager` and `sync.incoming` are `ChangeNotifier`s.

**Setup → Auto-sync folders** (`SyncManager`; hide it when
`!manager.canSend`, i.e. iPhone and iPad):

| The guide's | Call |
|---|---|
| The row's count and status; the list | `manager.rules` → `SyncRuleView` (`name`, `parent`, `path`, `scope`, `paused`, `state`, `scanIncomplete`, `lastCheck`, `destinations`) |
| Folder picked: may it be a source? | `manager.canUse(path)` → `SyncFolderIssue?` (`alreadySetUp` → open `manager.ruleFor(path)`) |
| Counts for the two choices ("Copy 42 files (86 MB)") | `await manager.measure(path)` → `SyncCount(count, bytes, readable, complete)`; not `readable` is never "empty", not `complete` is "scan incomplete" |
| **Start auto-sync** | `await manager.createRule(path:, scope:, destinations: [SyncTarget(id, name)])` → `SyncCreated.rule` / `.issue` |
| A device's line | `SyncDestinationView`: `state` (`SyncDestState`), `reachable`, `needsApproval`, `pending`, `pendingBytes`, `earlierWaiting`, `saved`, `matched`, `unreadable`, `earlierAsked`, `earlierDeclined`, `scopeAllowed`, `lastConfirmed`, `progress` |
| **Pause** / **Resume** | `manager.pause(rule)` / `await manager.resume(rule)` |
| **Check now** | `await manager.checkNow(rule)` |
| **Stop → Stop sync** | `await manager.stopRule(rule)` |
| Remove one device / add one | `manager.removeDestination(rule, device)` / `manager.addDestination(rule, SyncTarget)` |
| **Include existing files**: the counts first | `await manager.existingFor(rule)` → device id → `SyncCount` |
| **Include N files** | `await manager.includeExisting(rule)` |
| **Ask again** (after a no, a stop, or a no to the earlier files) | `await manager.askAgain(rule, device)` |
| **Choose folder again** | `await manager.folderChosenAgain(rule, pickedPath)` → `null`, `anotherFolder` or `unreadable` |
| The page is open | `manager.watching = true` (and `false` on leaving) |
| The transfer indicator on home | `manager.transfers` → `SyncTransferView(rule, folder, device, deviceName, progress)`; receiving: `incoming.receiving` |
| "Set your folders up again" after a lost database | `manager.lostRules`, `manager.acknowledgeLoss()` |
| The database failed | `manager.suspended`, `manager.recover()`; no database at all: `!manager.available` |

`SyncDestState` is the guide's table "What the sender shows":
`waitingForApproval`, `offline` (with `pending` and `needsApproval`),
`copying` (with `progress`), `upToDate` (with `saved` and `matched`
apart), `paused`, `declined`, `stopped`, `needsUpdate`, `sourceLost`,
`receiverFull`, and two the table does not name: `waiting` (allowed and
there, files wait for their turn: the device is busy, a send by hand
goes first, or a file could not be read, see `unreadable`) and
`checking` (the folder was not yet looked into whole in this run).
"Open File Syncer to catch up" (background limits) is not a state: on
a phone, show it by the platform.

**Allow auto-sync?** and **Receiving → Incoming folders**
(`SyncIncoming`):

| The guide's | Call |
|---|---|
| A new question to put before the user | `incoming.onQuestion = (IncomingQuestion q) {…}` (set once); all open ones: `incoming.questions` |
| What the question shows | `IncomingQuestion`: `sender`, `folder`, `scope`, `count`, `bytes`, `wider` (new files are allowed already; this asks for the earlier ones), `destination` (the default) |
| **Allow** | `incoming.allow(sender, rule, destination:, after:)` → `IncomingRefusal?` (`overlap`: choose another folder) |
| **Decline** | `incoming.decline(sender, rule)` |
| The list | `incoming.folders` → `IncomingFolder` (`sender`, `folder`, `state`, `scope`, `destination`, `after`, `saved`, `lastSavedAt`, `unusable`, `receiving`) |
| **Stop receiving** (after the confirmation) | `incoming.stopReceiving(sender, rule)` |
| Change the save location (future files) | `incoming.changeDestination(sender, rule, path)` |
| **After files arrive** | `incoming.changeAfterArrival(sender, rule, AfterArrival.notify / .open / .quiet)`; `open` only where `incoming.canOpenFolder` |
| **Show files** | `incoming.savedFiles(sender, rule)`, then the shell's reveal |
| A folder its sender ended | `state == SyncState.ended`; `incoming.dismiss(sender, rule)` takes it out |
| The one notification or reveal after a batch | `incoming.sink = <a SyncArrivalSink>`: `arrived(SyncArrival)` with `action` `notify` or `open`, `from`, `folderName`, `directory`, `names`. Called once for a batch that saved something; never for "quiet", never for a batch of files that were there already |

Not built in stage 2, for stage 3 or later:

- Every page and text; the notification and the reveal behind
  `SyncArrivalSink`; keeping a phone awake while a batch arrives.
- Folder pickers and lasting access to a picked folder (macOS, Android):
  the manager takes a path. A Mac wake is not signalled to it; the
  30-second look picks up after a wake.
- The shortcut from the folder review (**Auto-sync this folder**).
- "Confirm before including a file that may predate the rule" (the
  guide's timing section): decision 3 above decides alone.
- Pruning the book of a rule that ended.

## Open questions and risks

1. **Hostile device of the circle** (decision 5). Per-device keys would
   close it; not in this version.
2. **A sender that does not check before sending** saves a second copy
   (`a (2).png`) of a file that is in the destination from elsewhere.
   The receiver does not compare contents on upload; the sender must run
   the check with `sync` first. Should the receiver refuse a batch that
   was not checked? Not built.
3. **The scope is the sender's word.** The receiver refuses a batch that
   *says* `all` under a `new` permission; it cannot know whether a file
   is old.
4. **Questions pile up.** Any device of the circle can open a question
   for any rule id. The app should cap or group open questions for one
   sender.
5. **Android in the background**: the scan runs only while the service
   keeps the app alive; battery savers may stop it. To measure on
   hardware (`docs/open-items.md` in stage 3). Nothing of stage 2 was
   run on a device, an emulator or a simulator: only the Dart tests.
6. **Windows has no system notification yet** (`WindowShell.notify`):
   offer the in-app response there, or build it first.
7. **Time of change is kept to the second on some disks**, and a file
   copied onto the source keeps an old time: "new" is decided by the
   baseline inventory (the path was not there), never by the time alone.
8. **A destination that the user moved or deleted**: the book still says
   delivered (wanted: no re-import of what the user removed). A way to
   "send everything again" would need a new rule or a book reset: not
   designed.
9. **The book grows** by one row for each delivered file. Fine for
   screenshots; a rule over a very large archive may want pruning by
   age once the rule has ended.
10. **Release.** Additive, so no hard cut; but all of the owner's devices
    should get the version together (rule 5), and the tutorial and
    `docs/how-it-works.md`, `decisions.md`, `open-items.md`, `README.md`
    are stage 3's to update: stages 1 and 2 were told to touch no other
    document.
11. **Each uploaded file is read twice** (the digest, then the upload).
    Nothing for screenshots; an import of a very large archive takes
    about twice the disk time on the sender.
12. **"Being written right now"** is decided by the time of change at
    the moment a baseline is taken (two seconds). A file copied into
    the folder in those seconds with an old time counts as "was there";
    a file saved in those seconds counts as new. The guide's
    "seek confirmation" for such files is not built.
13. **A new key drops the list of what auto-sync saved**
    (`sync_arrived`) with everything else of the circle. A rule made in
    the new circle on a folder that holds files received in the old one
    is refused only while an incoming rule or the receiving folder
    still covers that folder.
14. **Finding a device from the background** rests on `Search.find`
    (announcements and the direct search). Where neither carries (some
    networks, a VPN), a device is reached only when it speaks first, or
    when the user opens the list.
15. **A send by hand that waits for a device** counts as "a send by
    hand is under way" for that device, so its auto-sync batches wait
    too, until that send is over or given up.
