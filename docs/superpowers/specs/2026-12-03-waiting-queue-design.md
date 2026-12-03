# A send that waits for the other device: design

Approved by the owner on 2026-12-03 ("Yes, looks right"), from a
description in the conversation. What the owner said is marked **owner**;
everything else is the builder's call and can be changed.

Changed the same day, after an independent review of the first build:
the time to wait belongs to the device, not to each send; what fails
while sends wait is said under the waiting line; a busy device has a
sentence of its own. `docs/decisions.md` has the reasons.

## Why

**Owner:** "sometimes the phones are sleeping and the apps are in the
background and they can't catch the incoming event … I would like to wait
maybe 5-10 minutes, so it should be queue and it would wait on devices
which are trying to send. Once I open my app on the other devices, it
sends it all automatically without manual resend."

Today a send looks for the device for about ten seconds, says "X wasn't
found" and forgets the files. The owner then opens the app on the other
device and sends again by hand. An iPhone or iPad receives only while its
app is on the screen, so this happens with every send to one.

## What it does

- **A send that cannot reach its device waits** instead of ending with
  "wasn't found". It is tried again every few seconds, for 10 minutes
  from the last send made to that device. It goes as soon as the device
  answers.
- **The same when the device is busy** (it is receiving from another
  device, or its question is open).
- **A queue.** While sends wait, **Send file**, **Send text** and **Send
  to** stay usable. A new send to a device that is there goes at once. A
  new send to a device that already has sends waiting goes after them:
  for one device, the order of sending is the order of arriving.
- **One transfer at a time,** as before. While a send is looking for its
  device for the first time, is being asked about or is travelling, the
  three controls are locked, as before.
- **After 10 minutes** the send ends as it does today: "X wasn't found…"
  (or the line about a VPN, or "X is busy…"), and its files are not sent.
- **Cancel** beside a line acts on what the line is about. Beside a send
  that is looking, asked about or travelling it stops that send; the
  others keep waiting. Beside the waiting line it drops everything that
  waits.

## What the user sees

The status area, on the sending device, while nothing else is going on:

```
Waiting for iPad. Open File Syncer there.              Cancel
2 sends · about 9 min left
```

- One send waiting: the second line is only the time ("about 9 min
  left", then "less than a minute left").
- Sends waiting for two devices: both are named ("Waiting for iPad,
  Pixel 8. …").
- A VPN is on on this device: "Waiting for iPad. A VPN is on and may be
  in the way."
- The device is busy: "iPad is busy. Waiting until it is free." With
  one device busy and another not answering, the line is about the one
  that does not answer.
- Something else did not go meanwhile (a transfer to another device
  broke off, a text was too long, another device's time ran out): its
  line stands under the waiting, in red.
- The sign is the clock, on phones and computers.

What comes first in the status area: a problem, then a send that is
looking, asked about or travelling, then files arriving, then the waiting
line, then how the last send or arrival went.

A new send whose device has nothing waiting starts as today with "Looking
for X…"; if X does not answer the line becomes the waiting line. The
tries after that are silent: the waiting line stays until the device
answers, then the usual lines follow ("Waiting for an answer on X…",
"Sending 1 of 3…").

## Rules

- **Nothing new travels between devices.** Trying again is the sending
  device asking again, exactly as a person would by tapping Send. Only
  the sending device needs the new version; devices need not be updated
  together, and the published 1.0.0 receives from it.
- **Only "not found" and "busy" wait.** Declined, no answer to the
  question, "can't save files", a transfer that broke in the middle and a
  cancelled one end the send as today. A broken transfer is not sent
  again by itself: without resuming it would start a film from zero.
- **The time is counted per device,** from the last send made to it:
  a new send gives everything that waits for that device ten more
  minutes, and all of it ends together. The second line shows the time
  of the device that runs out first.
- **Sends whose time is up still get one try** when their turn comes
  (another transfer may have kept them from being tried), and end only
  when that try fails.
- **A try that has not reached the device makes way for a new send to
  another device,** so that a text to the computer beside you is not
  held up by ten seconds of looking for a sleeping phone.
- **A text waits like files do.** While it is on its way or waits, the
  **Send text** box is empty for the next text. A text that did not
  arrive (time up, cancelled, connection lost) is back in the box, as
  today; of several, the one typed last. One that comes back while the
  box is open is not lost when the text being typed is sent.
- **Copies made for sending** (photos from an iPhone's library, a cloud
  document on Android, a text) are kept until their send is over.
- **The sending device is kept awake while anything waits,** as it is
  during a transfer: the Mac does not sleep by itself, a phone or tablet
  keeps its screen on while the app is on it.
- **The queue lives in memory.** Quitting the app drops it.

## Non-goals

- Keeping the queue across a restart of the app.
- Sending again by itself after a transfer broke in the middle
  (belongs with resuming).
- Several transfers at once.
- The receiving device asking the others whether something waits for it
  (it would change what travels between devices).
- A list of the waiting sends with a Cancel for each.

## What would make it a failure

- A send that is lost without a line saying so.
- A file sent twice.
- Sends to one device arriving in another order than they were made.
- A device that never sleeps again because a queue did not end.
- A waiting line that hides files arriving, or a problem.

## Approaches

1. **The sending device keeps asking** (chosen). Nothing new travels;
   every installed and published receiver works with it; all of it is
   Dart with tests.
2. **The device that wakes asks the others "anything for me?".** A
   second or two faster, but it is a new request on the wire: every
   device updated together, and the published apps left out.
3. **The queue on disk,** to outlive a restart. Files may have moved or
   changed by then, copies would have to be kept, and a send would start
   by itself long after it was made. Too much for a wait of ten minutes.

## Where it goes

- `app/lib/src/send_controller.dart`: the queue and the loop that tries
  its sends. `SendRunner` stays one try of one send and is not changed.
- `app/lib/src/text.dart`, `widgets.dart`, `parts.dart`: the waiting line
  in the status, its second line, its sign and its Cancel.
- `app/lib/src/l10n.dart`: the new words, in the three languages.
- `README.md`, `docs/`: what a user sees, the decision, what was not
  seen on real devices.
