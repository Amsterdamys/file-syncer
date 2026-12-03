# A popup for every send of files: design

Approved by the owner on 2026-12-03 ("Yes, right. Start building it"),
from a description with sketches in the conversation. What the owner said
is marked **owner**; everything else is the builder's call and can be
changed.

## Why

**Owner:** "Currently when we select some files in this app … they
instantly go to the receivers. What I want to see when we select it in
the browser: pop up or some dialogue with the list of the selected files
and with buttons cancel or send, so you actually control them. And …
this popup would have progress bars under each file with its time, and
they could be sending in parallel. … And the same popup would appear on
the receiver with the same files. … never send files without
confirmation from the popup and show all the progress in the popup
itself. If the responder doesn't answer, you can just close the popup
and the same way it will reopen … during 10 minutes when the receiver
comes online."

Answers to the builder's questions, same day:

- **Owner:** the popup is inside the app, shown while the app is open.
  Nothing has to come up from the background.
- **Owner:** three files at once is fine.
- **Owner:** on the receiving device the popup follows the setting that
  exists: with "Save automatically" the files come in at once, with "Ask
  me first" nothing is saved until the user says so.

## What it does

### On the device that sends

1. **Send file** opens the system's file chooser, as today. With the
   files chosen, nothing is sent. A popup lists them:

   ```
   TO IPAD
   Send 3 files?                          48 MB

     photo-1.jpg               4.1 MB       ✕
     photo-2.jpg               3.8 MB       ✕
     holiday.mp4                40 MB       ✕

                         [ Cancel ]  [ Send ]
   ```

   The ✕ takes a file out of the list. Taking out the last one is
   Cancel. **Cancel** sends nothing (copies made for sending are
   deleted).

2. **Send** puts the send into the queue that exists
   (`2026-12-03-waiting-queue-design.md`). The same popup now follows
   that one send:

   ```
   TO IPAD
   Sending 2 of 3…

     photo-1.jpg               4.1 MB       ✓
     photo-2.jpg   ▓▓▓▓▓▓░░░░  2.1 of 3.8 MB · 2 s left
     holiday.mp4   ▓░░░░░░░░░  4 of 40 MB · about 1 min left

                 [ Stop sending ]  [ Close ]
   ```

   - Its heading line is the line the status shows for this send:
     "Looking for iPad…", "Waiting for an answer on iPad…", "Sending 2 of
     3…", the waiting line with its time left, and at the end how it
     went ("Sent 3 to iPad.").
   - Each file is one of: not started (its size), going (a bar, how much
     of it is through and, once it can be told, the time left for that
     file), through (a tick), failed (said in the colour of a problem).
     When the send is over, a file that never went says so.
   - Up to three files go at the same time.
   - **Stop sending** ends this send (the others in the queue stay).
     **Close** hides the popup; the send goes on.

3. **A device that does not answer:** the popup shows the waiting line
   for this send. Closed, the send keeps waiting as the queue has it.
   The popup opens again by itself when the device answers (from "Waiting
   for an answer on X…" or "Sending…" on).

4. **When a send is over:** if everything went, the popup closes by
   itself two seconds later. If anything did not go (a file failed, the
   time ran out, declined, connection lost, stopped) it stays until
   **Close**.

5. **One send popup at a time.** It shows one send: the one the user
   just made, until it is closed or over. What opens it afterwards:

   - **By itself, once:** the moment a send that waited reaches its
     device. Nothing else reopens a popup that was closed: not the next
     file, not the step from "asked" to "sending", not the end of the
     send (that is said by the status line, as today).
   - **By the user:** a tap on the status line of the main screen opens
     it for the send in front, or else for the oldest that waits.

   What it never does by itself is take the place of something the user
   has not dealt with. While the list before sending is open, or a popup
   of a send that did not go is still open, a send whose device answers
   travels without a popup, and gets it as soon as the other is closed
   (if it is still under way then).

   **Send** in the list is never locked. If another send is travelling
   at that moment, the new one goes after it and its popup says so
   ("Starts when the transfer under way is over.").

6. **Send text** is unchanged: its box already has **Send**.

### On the device that receives

When files (not a text) come in and the app's own screen exists, a popup
shows them:

```
FROM PIXEL 8
Receiving file 2 of 3…                    48 MB

  photo-1.jpg               4.1 MB       ✓
  photo-2.jpg   ▓▓▓▓▓▓░░░░  2.1 of 3.8 MB · 2 s left
  holiday.mp4   ▓░░░░░░░░░  4 of 40 MB · about 1 min left

                        [ Stop ]  [ Close ]
```

- **Save automatically:** it opens when the first file starts to come
  in.
- **Ask me first:** the question of today (phone, iPhone, iPad, Windows:
  a panel in the app with **Decline** / **Save**) now lists the files.
  After **Save** it closes, and the popup with the same list and the
  bars opens as the first file starts.
- **Stop** is today's stopping of an arrival. **Close** hides the popup;
  the files keep coming, and a tap on the status line opens it again.
- Over and everything saved: closes by itself after two seconds. Stopped
  here, stopped there, or a file lost: stays until **Close**. A request
  that is declined, or given up before a file came, never has a popup.
- A sender with the old version tells no names: the popup then shows how
  many files and how big in all, and each file's row appears when that
  file starts.
- **One receiving popup.** A new request takes the place of the popup of
  an arrival that is over, also one that stayed because something was
  lost: with "Ask me first" the new one has to ask, and what the old one
  said is in the status line and the notification.

**Outside the app's own screen nothing new happens.** A phone in the
background shows its notification as today (with **Save** / **Decline**
when it asks). Windows brings its window up when it asks, as today. The
Mac shows its own small question window as today, above every app, in
every case: the main window may be closed, behind other windows or on
another desktop, and a question nobody sees ends as "no answer" on the
sender. It does not list the files (it is Swift, and not changed); the
popup in the main window shows them once they come in.

**Popups do not wait for the screen to be looked at.** A popup is put up
when its send or arrival calls for it, also while the app is in the
background, minimised or its window closed, and the two seconds run all
the same. So one that went well is gone before anybody opens the app,
and one that did not go is there, saying so, when the app is opened.

The status line of the main screen, the notifications, "Show in Finder"
and "Last received" stay as they are.

## What travels between devices (changed)

All of it is added so that a device with the published version 1.0.0
goes on working with a new one, in both directions.

- **The request to send** (`POST /offer`) gets one more field: the
  files, in the order they will be sent, each with its name and size.
  Only for files, not for a text.
  - The old receiver ignores fields it does not know, but refuses a
    request longer than 4096 bytes with "400". The new sender then asks
    once more without the list.
  - The new receiver takes requests up to 256 kB. A sender whose request
    would be longer leaves the list out.
  - A list that does not fit the request (another number of entries than
    `count`, sizes that do not add up to `bytes`, something that is not
    a name) is ignored; the request itself is taken.
- **The answer to a request** gets one more field: how many files of one
  request the receiver takes at the same time (3). A sender sends at most
  that many at once, and never more than 3. No such field (an old
  receiver): one at a time, exactly as today.
- **An upload** gets one more header: the file's place in the list. The
  receiver uses it to know which row of its popup the bytes belong to.
  An old receiver ignores it.

Consequences: the sending popup needs the new version only on the device
that sends. Three at once and the receiver's list need it on both. Old
and new still exchange files.

## Rules

- **Never without the popup (owner).** Every way the interface sends
  files goes through the list with **Send**. (There is one way today:
  **Send file**.)
- **Parallel is per send:** up to three files of one send at once. Still
  one send at a time, as the queue has it.
- **A file that fails does not stop the others,** as today. What ends a
  whole send today (stopped here or there, connection lost, the request
  gone) ends all files that are going at that moment.
- **"Sending 2 of 3…"** counts the first file that is not through yet.
  "Receiving file 2 of 3…" likewise.
- **The time under a file** is for that file alone, by the same reckoning
  the status line uses for a whole transfer; it says nothing in the first
  two seconds.
- **Three files share the Wi-Fi.** The sender's patience for the answer
  to a finished file assumes that what is still in its buffers drains at
  50 kB a second or more; with three going, each gets three times as
  long.
- **Popups are in-app panels** like the ones that exist: a sheet from the
  bottom on a phone, a box in the middle of a computer's window. They do
  not close by a tap beside them. Android's back button is **Cancel** on
  the list before sending, **Close** afterwards, and nothing while the
  receiving popup asks.
- **A receiving popup opens over a sending one** if both happen.
- **Many files:** the list scrolls inside the popup; the buttons stay in
  reach.
- **Every word** in English, Russian and Serbian, in `l10n.dart`.

## Non-goals

- A popup that comes up while the app is not showing (owner).
- Adding files to a list that is already shown, or reordering it.
- A confirmation for **Send text**.
- Several sends travelling at the same time.
- Resuming a file, free-space checks, a "verified" mark.
- The file names in the Mac's own question window or in notifications.
- A new published version: the owner has said not to update the
  downloads for now.

## What would make it a failure

- A file sent without **Send** having been pressed.
- A file sent twice, or marked as through when it is not on the other
  device.
- A device with version 1.0.0 that can no longer send to, or receive
  from, a new one.
- A popup that cannot be closed, or that keeps reopening after **Close**
  for the same state.
- A received file hidden, renamed over another, or lost because two
  arrived at once.
- Text that runs over its box in Russian or Serbian on a small phone.

## Approaches

How the names reach the receiver:

1. **Inside the request that exists** (chosen). One exchange, the list
   is there when the question is asked, and an old device ignores it.
   Costs one repeated request to an old receiver when the list is long.
2. **No names ahead; each row appears when its file starts.** Nothing
   new travels. But the receiver never sees the whole list, and with
   "Ask me first" it decides without names.
3. **A second, new request with the list after the first.** Also
   compatible, but the list arrives after the question is already on the
   screen, and there are more states to get wrong.

How the popup is driven:

1. **The popup shows what the controllers know** (chosen).
   `SendController` and `AppController` hold, for one send or one
   arrival, its files with their progress and whether its popup is open;
   the popup is drawn from that and its buttons call them. Everything
   that decides (when it opens, when it closes by itself, what Stop
   does) is Dart with tests, and closing the popup cannot affect the
   transfer.
2. **The popup owns the transfer.** Simpler to start, but then closing it
   has to mean stopping, which is not what the owner asked.

## Where it goes

- `protocol/`: the new field names, the header, the two limits.
- `receiver/`: the list in a request, the new field in the answer, which
  row an upload belongs to, events for one file's progress and end.
- `app/lib/src/peer_client.dart`, `send_runner.dart`: the list in the
  request and asking again without it; up to three uploads at once; one
  file's progress.
- `app/lib/src/send_controller.dart`: the list before sending; the files
  of each send with their progress; which send the popup shows.
- `app/lib/src/controller.dart`: the arrival with its files; asking
  through the popup or through the shell, whichever answers first.
- `app/lib/src/` shells (`shell.dart`, `phone_shell.dart`,
  `ios_shell.dart`, `window_shell.dart`), `in_app.dart`: the in-app
  question goes; what each system does outside the app stays.
- New: the two popups and what puts them on the screen.
- `l10n.dart`, `README.md`, `docs/`, `designs/README.md`.

## After the builder check

A reviewer who had not written this read it before the plan. From their
questions, settled by the builder (all can be changed): the Mac keeps
its own question window in every case; what reopens a closed popup, and
what a popup never replaces; that **Send** in the list is never locked;
that popups are put up whether or not the screen is looked at; the
longer patience with three files at once. Known and left: a long list to
a 1.0.0 receiver that is busy is asked twice at every try of the queue
(two small requests every few seconds).

## Changed while building

**The question stays where it is.** The design first had the receiving
popup ask ("Decline" / "Save") in place of today's in-app question, with
the system's own ways (the phone's notification, the Mac's window)
racing it. Built instead: every way of asking stays exactly as it is,
the in-app question gains the list of files, and the popup opens when
the first file arrives. The question is the part that works on the
owner's devices every day and that can be checked on real devices only;
what the user sees is the same list, then the same list with bars, with
one panel closing and the next opening between them. The popup is made
when the first byte of a file arrives, not when the request does: a
request that is given up before that never leaves a popup behind.

## After the independent review

Changed on 2026-12-03 after a reviewer who had not built it read the
branch (`docs/open-items.md`, "Independent review", has the list):
buttons that have just appeared wait 0.6 seconds; every send that
waited for a device gets its popup, in turn; a list goes to the device
it names; an arrival cut off by leaving the app keeps its popup; the
tap on the status line opens whatever was put away. Where both popups
are open, the one that opened last lies on top; the sections above
still say the arrival's.

## Left to the builder

The exact look within the approved design language (the popups are
checked as pictures on a phone and a computer, in the three languages,
before anything is installed); the names in the code; how often the
bars are redrawn.

## To be checked by running, not only by tests

- A new sender against the receiver code of version 1.0.0, with a short
  and with a long list.
- The popups in the iPhone simulator with the played device, and in a
  second copy of the Mac app.
