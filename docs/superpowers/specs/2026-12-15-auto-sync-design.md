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
and `receiver/test/receiver_sync_test.dart`. No app uses it: the app
gives the receiver no book, so it says nothing of auto-sync and behaves
exactly as before. **Stage 2:** everything under "The app side".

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
`kCanSync`; *stage 2: `announcer.dart`, `finder.dart`, `direct_search.dart`,
`known_devices`, as `check` is done*) and `"sync": true` in `GET /who`
(done; only when the receiver was given a book). A device that does not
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

## The app side (stage 2, proposed)

### Tables in `local.db` (one new step in `LocalStore._steps`)

All keyed inside the circle (clear them when the circle's key is
replaced: a new circle is new trust).

- `sync_rules`: `id` (rule id), `path` (source folder), `name`, `scope`
  (`new`/`all`), `paused`, `created_at`, `last_scan_at`, `last_scan_ok`,
  `problem` (none / no access / gone).
- `sync_destinations`: (`rule`, `device`): `state` (below), `scope_allowed`,
  `wider`, `baseline_at`, `asked_at`, `again` (ask once more by hand),
  `last_confirmed_at`, `saved_count`, `matched_count`, `ended_sent`
  (the `/end` still has to reach the device).
- `sync_baseline`: (`rule`, `device`, `rel_path`) → `bytes`, `modified`:
  what was there when that device was added. Under scope `new` these are
  never sent; **Include existing files** turns the rows that still exist
  and were never delivered into pending rows, once.
- `sync_pending`: (`rule`, `device`, `rel_path`) → `bytes`, `modified`,
  `delivery` (the id), `existing` (0/1: needs scope `all`), `tries`,
  `last_error`. Only references: no copy of a file is kept.
- `sync_delivered`: (`rule`, `device`, `rel_path`) → `bytes`, `modified`,
  `sha256`, `delivery`, `saved_as`, `how` (`saved` / `matched`), `at`.
- `sync_incoming` (the `SyncBook`'s rules): (`sender`, `rule`) → the
  fields of `SyncRecord`, plus `sender_name`, `after_arrival`
  (`notify`/`open`/`quiet`), `saved_count`, `last_saved_at`.
- `sync_book` (the `SyncBook`'s deliveries): (`sender`, `rule`,
  `delivery`) → `saved_as`, `destination`, `at`. Its
  `destination/saved_as` paths are the "received by File Syncer" list for
  loop safety. Never pruned while the rule is known.

### The rule manager (one object, started by `phone_main`/`desktop_main`)

Apart from the manual send queue and `SendController`.

- **Looking.** Every ~30 s a scan of each active rule's folder (names,
  sizes, times; no hashing), plus file-system events where the platform
  gives them, gathered for 1–3 s. A scan that could not read the folder
  is a failed scan and proves nothing (never "empty", never "deleted").
- **Stable.** A file counts when its size and time of change are the
  same on two looks. A pending file that changes is looked at again and
  sent as it is then (a new delivery id).
- **Left out.** `*.screensync.part`, hidden names, temporary and
  half-downloaded files (`.crdownload`, `.part`, `.tmp`, `~$…`), links
  that lead out of the folder, and every path in `sync_book`.
- **Baseline** for each destination, taken at **Start auto-sync** or when
  a device is added: the inventory of that moment. A file added later,
  also while the device is away or still deciding, is pending for it.
- **Gone before delivery.** A pending file that a *successful* scan does
  not find is dropped. An unreadable folder or volume drops nothing.
- **Rename.** A path that is new, whose size and SHA-256 equal a
  delivered file of that destination that is gone from its old path, is
  that file moved: marked delivered under the new path, not sent. (So a
  new file of a size that some delivered-and-gone file had is hashed
  first; other files are hashed only for the duplicate check.) An edit in
  place of a delivered file is not sent again.
- **Asking.** For each destination not yet allowed and reachable:
  `POST /sync/ask` on start, on reconnect and then spaced out (e.g. 5 s,
  then every 30 s while the page is open, else every few minutes) until
  it is not `asking`. `declined` and `stopped` stop all tries; **Ask
  again** sends `again: true` once.
- **Sending**, for each destination by itself (one that is slow, away or
  asking never holds another): `known` for what has no known end → check
  (`/check`, `/check/same` with `sync`) → offer with `sync` → uploads →
  done. Batches are bounded (proposed: 50 files or 200 MB, files over
  `SendRunner.kAloneOver` alone; at most `atOnce` uploads), so that a
  manual send on the receiver gets in between. `busy` and `gone`: wait
  and come again (not an error). `unapproved`: set the destination's
  state from `why` and stop. A file is done only on `200 saved`, on a
  `known` hit, or on a verified match.
- **Pause / resume**: pause stops asking and sending, also on reconnect;
  the scan goes on, so resume knows what appeared and still exists.
  **Check now**: one scan and one round, bypassing nothing.
  **Stop**: `POST /sync/<rule>/end` to each destination (kept in
  `ended_sent` until it arrives), pending rows deleted, delivered rows
  kept. **Remove one destination**: the same for that one.
  **Include existing files**: set the rule's scope to `all`, ask with
  `scope: all`, and on `allowed`/`all` move the baseline rows to pending
  (`existing = 1`), once.
- **Reconcile** on start, wake, foreground, network change, a device
  heard (`onHeard`, discovery), restored folder access.
- **A send by hand comes first** on the sender too: the manager does not
  start a batch to a device while a manual send to it is open.

### What the sender shows for each destination

| State | When | Shown |
|---|---|---|
| waiting for approval | answer `asking`, reachable | **Waiting for approval**, naming the device |
| offline | not reachable | **Offline** / **Waiting for Wi-Fi**, the pending count, and whether approval is still needed |
| copying | a batch is open | **Copying**, count and real progress |
| up to date | allowed, reachable, last scan ok, nothing pending | **Up to date**, saved and matched counted apart |
| paused | the rule is paused | **Resume** |
| source problem | folder unreadable / gone | **Choose folder again** |
| receiver full / folder unusable | `unavailable` | **Free up space on …** |
| declined | `declined` | the reason, **Ask again** |
| stopped there | `stopped`, or `unapproved`/`stopped` | the reason, **Ask again** |
| needs update | the device does not say `sync` | **Update File Syncer on …** |
| earlier files declined | `wider: declined` | new files go on; **Ask again** for the earlier ones |

### The receiver's app side

A `SyncBook` over `local.db` given to `Receiver.start`; the question
(**Allow auto-sync?**, with the destination and the after-arrival
choice); **Settings → Receiving → Incoming folders**; one notification
or one reveal for a `SyncBatchFinished` that saved something; **Stop
receiving** = `save(record.stoppedHere())`. Overlap check when a
destination is chosen and when a source is added (decision 8).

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
   hardware (`docs/open-items.md` in stage 2).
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
    are stage 2's to update: stage 1 was told to touch no other document.
