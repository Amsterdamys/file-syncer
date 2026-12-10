# Sending to several devices: design

Written on 2026-12-10 from a conversation with the owner, with mockups
they looked at in the browser. **Approved by the owner the same day
("yes, implement it") and built on the branch `send-to-several`.** What
the owner said or chose is marked **owner**; everything else is the
builder's call and can be changed. Where the building went another way
than this text, `docs/decisions.md` ("sending to several devices") says
so: Select all on a phone, and what is said of a single device before
the whole send is over.

## Why

**Owner:** "sending files or text to multiple devices. Let's say I have
five devices in my circle, and I want to send something to them all, or
just a few of them."

Today one device is chosen under **Send to**. To give the same files to
three devices, the user chooses a device, sends, chooses the next, picks
the files again and sends again.

## What it does

### Choosing

- **Several devices can be ticked in the Send to list,** and the choice
  is remembered until it is changed, as the one device is today
  (**owner**: they were offered "several for one send only" instead and
  took this).
- **The list** is today's (a dialog in a computer's window, a sheet on
  a phone) with a tick box in each row, **Select all**, and **Done**.
  Shown to the owner as a mockup; they did not object.
  - Its rows: the devices found right now, and every ticked device that
    is not found, with "not found" beside it, so that it can be
    unticked. (Today the list shows only what is found.)
  - Ticks apply with **Done**. Leaving the list any other way (Cancel,
    the cross, a swipe, Android's back button) leaves the choice as it
    was.
  - **Select all** ticks every row that is listed at that moment. A
    device that shows up later is not ticked by itself.
  - With nothing ticked, **Done** leaves no device chosen: the card
    says "Choose a device", as today before the first choice.
- **A device that is found when none was ever chosen** is still chosen
  by itself when it is the only one, as today.
- **The dark card** with one device chosen is as today. With several it
  shows all the names in smaller letters, with commas (**owner** chose
  this of three: "Pixel 8 + 2", "3 devices", all the names). When the
  names do not fit the card, it shows as many as fit and then how many
  more ("Pixel 8, Windows laptop + 3").
- As today, the card cannot be opened while a send is in front.

### Sending

- **Send file** and **Send text** work as today. The list of files
  before sending, and the box a text is typed into, say where it goes:
  "To Pixel 8, Windows laptop and iPad" (today: "To Pixel 8").
- **Each chosen device gets the files, one device after another**
  (told to the owner); nothing is sent to two devices at the same
  moment. **The devices that the last search found come first,** in
  the order of the list, then the others. Without that, a device that
  is asleep and stands first would hold the others back while it is
  looked for: the queue takes a device for away only after a try for
  it has failed.
- **A chosen device that is off is waited for, as today** (**owner**:
  they were offered "only the devices that are there right now"
  instead). Its send waits its ten minutes and is tried every three
  seconds; the devices that are there get theirs meanwhile.
- **What one device does has no effect on the others.** One that
  declines, is busy, loses the connection or is not found ends its own
  part; the rest go on.
- **On the receiving devices nothing changes.** Each one saves or asks
  by its own settings.

### The popup of a send to several devices

**Owner** chose one popup for the whole send (offered beside: today's
popup once per device, one after another).

```
TO 3 DEVICES
3 files · 4.2 MB

  Pixel 8                              ✓ Sent
  Windows laptop  ▓▓▓▓░░░░░   43% · 1 min left
  iPad                  Waiting for it · 9 min

GOING TO WINDOWS LAPTOP NOW
  Trail notes.pdf        1.2 MB   ✓
  Map.png  ▓▓░░░░░       2.4 MB   25%
  Packing list.txt       0.6 MB

                  [ Stop sending ]  [ Close ]
```

- **A row for each device** with how it stands: not started yet,
  looking for it, asked about there, how far with how long still, sent,
  waiting for it with the time left, or how it ended (declined, not
  found, busy, connection lost, stopped): the words the status line has
  for these today.
- **Under the devices, the files** as today's popup shows them, for the
  device that is being sent to now, with that device named above them.
  While no device is being sent to (all that are left are waited for)
  the files stand there without progress.
- **Stop sending** stops everything of this send that is not over: the
  device that is being sent to and all that wait. What a device already
  has stays there. **Cancel on the status line does the same** for a
  send to several devices: it follows from the owner's choice of one
  popup for the whole send. (Today it stops the send in front; left so,
  the next device would start right after it.)
- **Close** puts the popup away; the send goes on, and a tap on the
  status line brings the popup back, as today.
- **When it is over** the popup says in one line who got it and who did
  not: "Sent to Pixel 8 and Windows laptop. iPad wasn't found." It
  closes by itself after two seconds only when every device got
  everything; otherwise it stays until it is closed, as today.
- **A device that got only some of the files** says so in its row, with
  the reason: "2 of 3 sent. The connection was lost." The files under
  the devices are then a plain list, without marks: which file missed
  which device is not shown, and a device's row cannot be opened. The
  files go in their order, so it is the last ones that are missing.
- A send to **one** device has today's popup, unchanged.

### A text

- The same, without a popup, as today: the status line says how it
  goes and how it ended, naming the devices.
- **A text that did not reach every chosen device is back in the box,**
  as a text that did not arrive is today. Sending it again sends it to
  all the chosen devices again, so a device that had it gets it twice.
  That is the lesser evil: the other way costs the typing.

### The status line

- While a send to several devices goes on, the line names the device
  that is being sent to, and which of how many it is.
- **While some devices have it and the rest are waited for,** the line
  says both: "Sent to Pixel 8 and Windows laptop. Waiting for iPad."
  A text has no popup, so this line is the only place that says who
  already has it.
- Afterwards it says the same one line as the popup.

### Old and new versions

**Nothing new travels between devices.** A send to three devices is,
on the wire, three sends of today. Any published version receives it.
Rule 5 is not touched, and nobody has to update together.

## Not done, on purpose

- **Not all devices at the same moment.** They share one Wi-Fi, so it
  would hardly be faster, and the progress would be harder to read.
- **No standing "all my devices".** A device knows only the devices it
  finds; it keeps no list of everything that belongs to the code.
  **Select all** is a tick on each row.
- **No choice for one send only** (**owner**).
- **No sending again to only the devices that missed it.** They are
  named; the user unticks the others, or sends to all again.

## Approaches

1. **One send of today per chosen device, tied together** for the popup
   and the status line (chosen). The queue already holds sends for
   different devices, tries them one at a time, waits for a device that
   is off and tries it again, and puts devices that are there first.
   All of that is kept as it is and has its tests.
2. **A new kind of send that holds several devices** and walks through
   them itself. The waiting, the trying again and the order would be
   written a second time beside the queue.
3. **All devices at once.** See "Not done".

## How

Left to the builder unless it says otherwise. The names are proposals.

- **Settings:** the one saved device becomes a list (`targets`). A
  settings file from before, with `target`, is read as a list of one.
- **`SendController`:**
  - the chosen devices instead of the chosen device; the search goes on
    keeping each one's name and address fresh, as it does for the one;
  - the list of chosen files (the draft) holds the devices chosen at
    that moment. A send keeps its devices when the choice changes
    later, as a send keeps its device today;
  - **Send** makes one send per device, each with its own rows of
    files, and ties them into one group. They go into the queue with
    the devices the last search found first. The loop that tries sends
    is not changed;
  - what the popup shows (`SendView`) is the group: the devices with
    their states, the files of the send in front, the phase of the
    whole (under way while any of its sends is in front, waiting while
    all that are left wait, over when all are over), and whether all
    went well;
  - stopping what is shown, and Cancel for the send in front, stop
    every send of the group that is not over;
  - the popup that comes back by itself when a device that was waited
    for answers (today's `waited`) comes back for the group;
  - the copies made only for sending, and the file a text travels as,
    are deleted when the last send of the group is over, not the first.
- **The screens:** the device list with ticks (`DeviceList` in
  `widgets.dart`), the card (`TargetPanel`), the popup (`SendPopup` in
  `popups.dart`), the box for a text, the status (`text.dart`).
- **Every new text in `l10n.dart`, in the three languages** (rule 7).
  A list of names needs "and" before the last in English, «и» in
  Russian, "i" in Serbian. Russian and Serbian run longer: the rows of
  devices must hold with a long name and the longest state.
- **Tests first** (rule 9), as the queue has them: several devices in
  each order of being there and being away, one that declines, one that
  is busy, Stop, the choice changed during a send, a settings file from
  before, a text that reaches some.
- **Seen before it is called done:** the screens painted in the three
  languages (`docs/lessons.md`, "Look at a screen without a device");
  a real send from the phone app in the emulator to two receivers on
  the Mac, one of them started late; then the test version on the
  owner's devices before anything is published (their rule).
- **Documents in the same change:** `docs/how-it-works.md` (the queue,
  the popups), `docs/decisions.md`, `docs/open-items.md`, `README.md`,
  `designs/`.

## What a reviewer asked

A reviewer read this as a builder would, on 2026-12-10, and had four
questions. None needed the owner: the order on the first pass, what the
status line says while part of a send waits, what Cancel on the status
line stops, and what the popup shows of a device that got only some
files. The answers are in the text above, each a builder's call but
the third, which follows from the owner's choice.

## What it goes out as

Version 1.6.0, before encryption, which the owner also wants and which
is a separate design: this one needs nobody to update together, that
one needs everybody to (proposed to the owner; they did not object).
