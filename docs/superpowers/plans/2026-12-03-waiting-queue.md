# A send that waits for the other device: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** A send that cannot reach its device waits up to 10 minutes and
goes by itself when the device answers; sends made meanwhile queue up.

**Architecture:** `SendRunner.run` stays one try of one send and is not
changed. `SendController` gets a list of sends and one loop that tries
them: a try that ends "not found" or "busy" leaves its send in the list,
and its device is tried again after a pause. The status gets one more
kind of line, "waiting", below a running transfer and above the last
result.

**Tech Stack:** Dart, Flutter (the app's own tests with `flutter_test`).

**Spec:** `docs/superpowers/specs/2026-12-03-waiting-queue-design.md`

> Carried out on 2026-12-03 in one session. Two things came out
> otherwise than written here: a new send to a device that may be there
> is the send in front from the moment it is made (the plan had it wait
> for the loop), and the **Send text** box is empty while a text waits.
> A fresh reviewer then found three defects (Task 6); fixing them made
> the time to wait the device's and added a line under the waiting for
> what failed meanwhile.
> `docs/decisions.md` and `docs/open-items.md` say how it stands.

## Global Constraints

- Nothing new travels between devices: `protocol/` and `receiver/` are
  not touched, `PeerClient` and `SendRunner` neither.
- Every text a user sees is in `app/lib/src/l10n.dart` in English,
  Russian and Serbian (Latin).
- A failing test before the code, each time.
- `flutter analyze` clean; all three test suites pass at every commit.
- Waits 10 minutes (`waitFor`), tries again 3 seconds after a try ended
  (`retryEvery`). The time of a send is told by the controller's `now`;
  the pause between tries by a real timer.
- No personal details in tests, documents or commits (sample names
  "MacBook Pro", "Pixel 8", "iPad").

## Review Focus

- A send dropped with **Cancel** while its quiet try is in flight: it is
  ended once, and nothing of it is sent afterwards (Task 2).
- A quiet try that is made to give way to a new send: its own send stays
  in the queue and still arrives, once (Task 2).
- The clock jumped (the computer slept an hour): each waiting send gets
  one try, then ends; the loop does not spin and the device may sleep
  again (Task 2).
- The controller is disposed with sends waiting: their futures end, no
  timer is left (Task 2).
- The waiting line with two device names, Cancel and a second line on a
  narrow phone in Russian and Serbian: nothing overflows (Task 3).

---

### Task 1: The words

**Files:**
- Modify: `app/lib/src/l10n.dart`
- Test: `app/test/l10n_test.dart`

**Interfaces (produces), on `Strings`:**
- `String sends(int count)`: "1 send", "2 sends"; "1 отправка / 2
  отправки / 5 отправок"; "1 slanje / 2 slanja / 5 slanja".
- `String waitingFor(String targets)`: "Waiting for iPad. Open File
  Syncer there." / "Ждём iPad. Откройте там File Syncer." / "Čeka se
  iPad. Otvorite tamo File Syncer."
- `String waitingVpn(String targets)`: "Waiting for iPad. A VPN is on
  and may be in the way." / "Ждём iPad. Включён VPN: возможно, он
  мешает." / "Čeka se iPad. VPN je uključen i možda smeta."
- `String waitingBusy(String targets)`: "Waiting for iPad: busy right
  now." / "Ждём iPad: сейчас занято." / "Čeka se iPad: trenutno
  zauzeto."
- `String waitingDetail(int count, Duration left)` (not abstract):
  `timeLeft(left)` for one send, `'${sends(count)} · ${timeLeft(left)}'`
  for more.

- [x] Tests: the forms of `sends` in each language (1, 2, 5, 11, 21,
  22); the three lines in English; `waitingDetail(1, 10 min)` is "about
  10 min left", `waitingDetail(2, 9 min 10 s)` is "2 sends · about 10
  min left", under a minute "less than a minute left"; the new phrases
  are in `phrases()` so that "no phrase is left in English" covers them.
- [x] Run, see them fail; write the strings; run, see them pass.
- [x] Commit.

### Task 2: The queue

**Files:**
- Modify: `app/lib/src/send_controller.dart`
- Test: `app/test/send_controller_test.dart`, `app/test/fakes.dart`

**Interfaces (produces):**

```dart
/// What waits to be sent, for the status.
class Waiting {
  const Waiting({required this.targets, required this.count,
      required this.left, this.busy = false, this.vpn = false});
  final List<String> targets; // names, in the order their first send was made
  final int count;            // sends that wait
  final Duration left;        // of the send that runs out first; never negative
  final bool busy;            // every device waited for said "busy"
  final bool vpn;             // a VPN was on when one was not found
  String line(Strings s);     // waitingVpn, else waitingBusy, else waitingFor, of targets.join(', ')
  String detail(Strings s);   // waitingDetail(count, left)
}
```

`SendController`: new constructor parameters `waitFor` (10 minutes) and
`retryEvery` (3 seconds); new `Waiting? get waiting` and
`void cancelWaiting()`. Changed meaning: `running`, `sending`,
`progress`, `canCancel` and `cancel()` are about the send in front (its
first try from "Looking for…" on, or any try from the moment its device
answered); `sendFiles` and `sendText` return when their send is over,
however long it waited, and no longer do nothing while another send
runs.

**How it works (the decisions):**
- A send is `(files, kind, target as chosen then, until = now + waitFor)`.
- Per device: *away* (its last try ended not found or busy; holds that
  result) and *resting* (a real timer of `retryEvery` since that try).
- The loop picks, among the oldest send of each device in queue order:
  first one whose device is not away (a visible try), else one whose
  device is away and not resting (a quiet try); with none it sleeps
  until a timer, a new send, a cancel or dispose wakes it.
- A quiet try shows nothing until the runner reports a status after
  `onReached`; from then on it is the send in front.
- A try that ends not found or busy: the device is away; every send for
  it whose `until` has passed ends with that result (its own counts);
  if any are left the device rests.
- Any other end finishes the send as today; the device is no longer
  away, so its next send is tried at once and visibly.
- A new send whose device is not away and has no other send, arriving
  during a quiet try: that try is stopped and its send stays queued.
- `cancelWaiting()` ends every send that is not in front with
  "cancelled" (the oldest last, so its line is the one shown) and stops
  a quiet try under way.
- `keepAwake(true)` when the first send is added, `keepAwake(false)`
  when the list empties, before the last future completes.

**Tests** (new group "a send waits for its device"; `build()` gets
`waitFor`, default `Duration.zero` so the tests that exist keep today's
behaviour, and `retryEvery: 1 ms`; `FakePeer` gets `away` and `busy`
sets of device ids and answers as the device it is asked for):

- [x] not there → `waiting` (targets, count 1, left 10 min), `running`
  false, `sending` null, awake `[true]`; device back → file arrives,
  "Sent 1 to Mac.", `waiting` null, awake `[true, false]`.
- [x] after the first try no "Looking for…" is shown again; when the
  device is back the lines go on with "Sending 1 of 1…".
- [x] the clock past `until` → "Mac wasn’t found. …", not ok, the
  temporary file deleted, awake off; with a VPN on, the VPN line, and
  `waiting.vpn` before that.
- [x] busy → waits (`waiting.busy`), goes when free; time up → "Mac is
  busy. …".
- [x] two sends to one device → count 2, arrive in the order made.
- [x] a send to another device goes at once while one waits.
- [x] a quiet try held in its search makes way for a new send to
  another device; the first still arrives afterwards, once.
- [x] `cancelWaiting()` with files and a text waiting, one of them in a
  quiet try: both futures end, "Cancelled. Nothing was sent.", the text
  is still in `unsentText`, nothing arrives when the device is back.
- [x] `cancel()` on a travelling send leaves the waiting one.
- [x] a send whose time ran out while another travelled still gets its
  try and arrives.
- [x] two sends made five minutes apart: the first runs out, the second
  still waits with its own time.
- [x] a text waits and leaves the **Send text** box when it arrived.
- [x] dispose with a send waiting: its future ends.
- [x] replace "a second send while one runs does nothing" by "a second
  send while one runs goes after it".
- [x] `Waiting.line` and `.detail` in English for the three reasons.

- [x] Run, see them fail for the right reason; write the code; run the
  whole app suite; analyze; commit.

### Task 3: The status and the screens

**Files:**
- Modify: `app/lib/src/text.dart` (`Tone.waiting`; `Status` gets
  `String? detail`; `status()` gets `waiting` and `waitingDetail`, used
  after `receiving` and before the last results)
- Modify: `app/lib/src/parts.dart` (`StatusView`: the clock and the
  sending colours for `Tone.waiting`)
- Modify: `app/lib/src/widgets.dart` (`statusOf` hands over
  `send.waiting`; `statusView` shows `detail` and gives the waiting
  line `send.cancelWaiting`)
- Test: `app/test/text_test.dart` or `redesign_words_test.dart` (where
  `status()` is tested), `parts_test.dart`, `home_screen_test.dart`,
  `window_test.dart`, `fakes.dart` (`FakeSend.set(waiting: …)`,
  `cancelWaiting` recorded)

- [x] Tests: the order (problem, sending, receiving, waiting, last
  result); phone and computer show the line, the second line and
  Cancel, and Cancel calls `cancelWaiting`; **Send file**, **Send text**
  and **Send to** are usable while sends only wait; a 320-wide phone
  with two device names in Russian and Serbian does not overflow.
- [x] Run, fail, code, pass, whole suite, analyze, commit.

### Task 4: Against the real receiver

**Files:**
- Test: `app/test/end_to_end_test.dart` (`sender()` gets `waitFor`,
  default `Duration.zero`, and `retryEvery`)

- [x] Test: the receiver is closed; a send waits; a receiver is started
  on the same port; the file arrives with its content, once, and the
  line is "Sent 1 to Mac.".
- [x] Run; commit.

### Task 5: The documents

- [x] `README.md` (How it works for you; the status table; What it
  doesn't do), `docs/decisions.md`, `docs/how-it-works.md`,
  `docs/open-items.md` (what nobody saw on real devices),
  `designs/README.md` (a status line that was not in the approved
  design), the test counts in `AGENTS.md`.
- [x] Commit.

### Task 6: The real app, and a second pair of eyes

- [x] Run the app (the Mac copy with a temporary home, or the
  simulator) and see the waiting line, its Cancel, and a send that
  arrives after the receiver comes up. Write down what was seen and
  what was not.
- [x] A fresh reviewer reads the branch; real findings are fixed with a
  failing test first.
