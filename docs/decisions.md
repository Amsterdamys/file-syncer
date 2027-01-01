# Decisions, and why

What was decided while File Syncer was built, with the reason and with what
it costs if the decision turns out wrong. Read this before changing how the
app behaves: most "obvious improvements" were considered already.

Two kinds of entries:

- **Owner's rule**: the owner said so. Do not change without asking them.
- **Builder's call**: made while building, for the reason given. The owner
  was told but did not always confirm. Open to change with a good reason.

The original designs and plans are in `docs/superpowers/`. Where they and
this page disagree, this page is newer.

## What the app is

- **Owner's rule: a personal tool for one's own devices, no internet, no
  accounts, no cloud.** Devices talk directly over the home Wi-Fi.
- **Owner's rule: every device is equal.** Each one sends and receives. The
  phone-to-Mac direction came first; the rest followed on 2026-11-29.
- **Owner's rule: our own app, not an existing one.** LocalSend was offered
  and declined; the owner wants an app shaped to their own use.
- **Owner's rule (2026-12-01): the redesigned interface has two send
  actions, Send file and Send text.** Both start with the user's choice of
  content. The phone's earlier screenshot feature, Sync, was removed the
  same day: see "Sync was removed" below.
- **Owner's rule: Bluetooth is left out for now** (2026-11-29). It would
  need separate code for each system and is 50 to 100 times slower than
  Wi-Fi. The code keeps finding, announcing and sending behind small
  interfaces so another transport could be added.
- **Builder's call: one Flutter project for all systems.** One screen and
  one logic, built once; each system adds only its own small native part.
  Cost: Windows still needs its own native part and a build machine.
- **Owner's rule: the name is "File Syncer"**, and the icon is a phone in
  front of a computer screen in indigo, violet and pink (picked from four
  candidates). Only the visible name changed; identifiers stayed, so
  permissions, settings and Sync memory were kept.

## Sync was removed

- **Owner's rule (2026-12-01): no screenshot Sync.** In the owner's words:
  "we don't need this synchronization of screenshots … Remove it
  completely, complete cut out." Sync was a button on the phone's main
  screen that sent the screenshots the chosen device had not got yet. The
  phone kept a list per device of what it had sent, the request had a kind
  of its own (`sync`), and for that kind alone the receiver replaced a file
  of the same name. All of it is gone: the button, the lists' code, the
  kind, the replacing. A screenshot is now sent like any other file, with
  Send files.
- **What it costs: all devices are updated together.** A phone that was
  not updated still shows its Sync button. An updated device answers that
  request like any other malformed one (`400`), and nothing is sent. Send
  files and Send text did not change on the wire.
- **What follows for receiving: nothing is ever replaced.** A second file
  of the same name becomes `name (2).ext`, with no exception. A screenshot
  sent twice arrives twice.
- **Builder's call: the phone's old Sync lists are left where they are.**
  Nothing reads them and nothing deletes them; see `docs/open-items.md`.

## Sending and receiving

- **Owner's rule: no hidden folders for the user's files.** The first
  folder name is `phone-screenshots` under Documents; the phone saves to
  `Download/File Syncer` at first.
- **Owner's rule (2026-12-01): the folder for received files can be
  chosen on the phone too,** "on the first time or in the settings".
  Builder's calls:
  - **In the settings, not at first launch.** The row "Save files to"
    opens Android's own folder chooser. A new phone starts with
    `Download/File Syncer` and is not asked: one more question before the
    first use, for something most people leave alone. The Mac is the same:
    its folder is changed in the window.
  - **The folder is used by its path,** with the all-files access the app
    already has, exactly like the first folder. So only a folder that has
    a path can be taken: the phone's own storage and its memory card. A
    folder in a cloud is refused, and a sheet says so. *(Since
    2026-12-22 the app has no all-files access: the folder is still used
    by its path, and must be one Android lets the app save into. See "No
    access to all files on Android, and no Recent files there".)*
  - **The folder is said once, by its row.** The notes under the settings
    no longer name it; the question about incoming files and the screen
    that asks for file access name the folder in force.
- **Owner's rule: a received text is shown, not saved and not copied.** A
  window offers Copy, Save as file and Close. Built so: a text travels like
  a file but is kept in memory, at most 1 MB, shown one at a time, and never
  asked about even with "Ask me first" on. *("One at a time" is superseded
  on 2026-12-21: "The newest text is on top, and old ones go".)*
- **Owner's rule: the Mac window can be resized**, and there is a setting
  for what happens after files are saved: just a notification, or Finder
  opening with the files selected. Builder's call: the notification is
  shown in both cases.
- **Builder's call: a device asks before it sends.** The receiver answers
  with a state (accepted, asking, declined, busy…) before any file moves.
  This is what makes "Ask me first", clear error messages and short time
  limits possible. It replaced a first version that just uploaded.
- **Builder's call: one open request per receiver.** A second sender is
  told "busy". Cost: two people cannot send to one device at the same
  moment.
- **Builder's call: a failed Copy shows the text again** instead of closing
  the window, or the text would be lost.
- **Builder's call: a text that could not be sent stays in the Send text
  box** for the next try.
- **Builder's call: the chosen device is remembered with its last
  address,** and that address is tried when the announcement is not seen.
  Every answer names the answering device, so an old address that now
  belongs to something else is noticed.
- **Builder's call: on the phone, received files are handed to Android's
  media index,** or a received photo would not show in the gallery.
- **Builder's call: the phone keeps its screen on while a transfer or a
  question is open,** shared between sending and receiving.
- **Owner's rule (2026-12-02): a transfer shows how far it is and can be
  cancelled.** A progress bar, megabytes of the total, the speed and the
  time left, and a Cancel button; a file that was not finished is removed
  from the receiving device. Asked for with films of 10 to 20 GB in mind.
  Builder's calls:
  - **Both devices show it and both can cancel.** Each counts for itself;
    nothing new travels, so devices need not be updated together.
  - **Only the unfinished file is removed. Files that arrived whole stay,**
    and are said as after any arrival. Removing them would delete
    something the receiver may already have opened.
  - **Cancel on the receiving device ends the whole request,** not only
    the file that is arriving: the sender stops and says "Stopped on X.
    Sent 1 of 3." The receiver says so with the existing `declined`.
  - **Cancel is there from the first moment of a send,** also while the
    other device is being looked for or is asking its user.
  - **Cancel asks nothing.** One tap stops. Cost: a slip of the finger at
    95 % of a film sends it from the start again.
  - **A problem still comes first in the status.** While a problem is
    shown (the port is taken, the folder cannot be written to), a
    transfer that runs shows neither its bar nor Cancel.
  - **Sizes count in thousands** (1 GB = 1000 MB, as phones and macOS
    show them) and switch to gigabytes from 1000 MB on. The speed is that
    of the last five seconds and is not named in the first two; the time
    left is rounded up to whole minutes, "less than a minute" below one.
  - **A big upload that belongs to no accepted request is not read:**
    its connection is closed. Otherwise a sender pushes the whole next
    film after Cancel on the receiver. Cost: the sender gets no "409" for
    it and asks how the request stands instead; an older sender says "The
    connection was lost". A small one (up to 64 KB) is answered as before.
  - **A request that is over on the other device ends the send.** Before,
    every file after it was tried and refused.
  - **The bar is drawn in the status area, not in a window of its own,**
    and was not in the approved design: see `designs/README.md`.
- **Owner's decision (2026-12-07): devices are also found by asking
  them directly, beside the announcements.** A user of the published app
  reported that a Windows PC on a cable and phones on Wi-Fi did not see
  each other, in neither direction, while their addresses reached each
  other. Until then a device came into the list only through its Bonjour
  announcement, which travels as multicast; some routers do not carry
  that between cable and Wi-Fi. The owner: "implement the fix now", and
  asked whether it should be the direct search alone or both. Both:
  - **The announcements stay.** They cost nothing, show a device at
    once, and are the only way to see a device with an older version.
  - **Builder's call: only the home network is asked.** Addresses in
    the three home ranges, the device's own block of 256, network
    interfaces that can be the home network. Never the internet, the
    mobile network or a tunnel. The price: on a home network bigger than
    256 addresses only the device's own block is asked, and a phone
    whose Wi-Fi has an unusual interface name asks nobody; both then
    have the announcements, as before.
  - **Builder's call: the question carries no token and the answer
    holds only what is announced** (id, name, tag). Asking with the
    token would hand it to whatever listens on that port at any of 253
    addresses.
  - **Builder's call: a send asks sparingly.** Only when the
    announcements have not brought the device up after 0.7 seconds, and
    at most every 30 seconds: a send that waits for ten minutes would
    otherwise knock on every address a hundred times. The list asks at
    once, every time.
  - **Builder's call: the address that answered wins over the announced
    one.** A PC with virtual network adapters can be announced with an
    address nobody reaches.
  - **What travels between devices changed, by adding** (rule 5): one
    new request. Devices with older versions go on as before among
    themselves and with updated ones; they are just not found by asking.
    So the cable case works once both devices have the new version.
  - **What it does not cover:** a firewall that keeps the port shut (on
    Windows the rule is made for the kind of network the PC was on when
    it asked; a cable is another network). Only the user can open it.
- **Owner's rule (2026-12-06): the app looks for the chosen device by
  itself when it is opened, and takes its new address without showing
  anything.** In the owner's words, after a send to their phone had
  waited and only choosing the phone again in the **Send to** box let it
  go: "it was selected my phone, but actually it had old IP … It should
  be scanned on each app opening in the background and replaced the
  currently selected device with the updated IP, so users don't see the
  change." Until then the saved address followed only a send that
  reached the device and the search of the box.
  - **Builder's call: "opening" is the start of the app and every time
    it comes to the front**: the phone's app shown again, the computer's
    window made the active one. A Mac's app runs for days without being
    started again.
  - **Builder's call: a send that already waits uses the new address
    too.** It kept the device as it was when the send was made, so even
    after the device was chosen again only a new send went.
  - **Builder's call: not before the device has its code,** as with the
    search of the first start.
  - **What it does not cover:** a phone that sleeps may not answer the
    search (see "The phone in the background", battery first). Then the
    saved address stays what it was. Not built, and not asked for: to
    take a device's address from what it sends to this one, and to
    search now and then while the app runs. Told to the owner.
- **Owner's rule (2026-12-03): a send waits for a device that does not
  answer, and goes by itself when it does.** (Its "without manual
  resend" was replaced on 2026-12-14: what did not arrive can also be
  sent again by hand, "Manual resend" at the end of this file. The
  waiting itself stays.) In the owner's words:
  "sometimes the phones are sleeping and the apps are in the background
  and they can't catch the incoming event … I would like to wait maybe
  5-10 minutes, so it should be queue … Once I open my app on the other
  devices, it sends it all automatically without manual resend." The
  owner approved, as described to them: up to 10 minutes; a queue (more
  can be sent meanwhile, to the same device in order, to another at
  once); a waiting line with **Cancel** that drops everything that
  waits; "wasn't found" as before when the time is up; nothing new on
  the wire; the sending device kept awake; the queue not kept across a
  restart; a transfer that broke in the middle not sent again by itself.
  The design is `docs/superpowers/specs/2026-12-03-waiting-queue-design.md`.
  Builder's calls:
  - **The sending device asks again; the receiving one is not changed.**
    A try is what a tap on Send was: look for the device, then ask it. So
    only the sender needs the new version, and the published 1.0.0
    receives from it. The other way (the waking device asks "anything
    for me?") is a new request on the wire.
  - **Three seconds between tries, ten minutes per device,** counted
    from the last send made to it: a new send gives everything that
    waits for that device ten more minutes, and all of it ends together,
    with one line. (First built per send. Then the older of two sends
    was given up while the newer still waited for the same device, and
    nothing could say so without contradicting the waiting line.) Sends
    whose time is up still get one try when their turn comes, because a
    long transfer to another device may have kept them from being tried
    at all.
  - **"Busy" waits too,** not only "not found". Everything else ends the
    send as before: declined, no answer to the question, "can't save",
    a lost connection, Cancel.
  - **One transfer at a time, as before,** and the three controls are
    locked as before while a send is in front (it looks for its device
    for the first time, is asked about, or travels). They are free while
    sends only wait. A send made in a moment when they could not be
    locked in time is queued, not dropped.
  - **Only the first try of a send says "Looking for X…".** The tries
    after it show nothing until the device answers; the waiting line
    stays. A new send to a device that is being waited for joins the
    waiting ones without a line of its own. *(Since 2026-12-12 no line
    says it: the device's row says "Looking for it…", by the same
    rule.)*
  - **Once a device is back, the sends for it go one right after the
    other,** each with its usual lines, in the order they were made.
  - **A try that shows nothing makes way for a new send to another
    device.** Otherwise a text to the computer on the desk would stand
    behind up to ten seconds of looking for a sleeping phone.
  - **Cancel acts on what the line is about:** the send in front, or
    everything that waits. There is no list with a Cancel for each.
    Cancel on a send that is looking ends it also when the try comes
    back "not found" in that same moment: stopped is stopped.
  - **The waiting line names every device waited for** ("Waiting for
    iPad, Pixel 8."), and says so when a VPN is on on this device. When
    every one of them is busy it says that instead ("iPad is busy.
    Waiting until it is free."); when some are busy and some do not
    answer, it names those that do not answer, because only they need
    the user. Under it: the time of the device that runs out first and,
    with more than one, how many sends.
  - **In the status it stands after a running send and after files that
    arrive, and before the last result.** A file that arrives meanwhile
    is said while it arrives and in its notification; afterwards the
    waiting line is back, because it carries the Cancel.
  - **What did not go while sends wait is said under the waiting line,
    in red:** a transfer to another device that broke off, a text that
    is too long, the sends of one device whose time ran out while
    another is still waited for. Without it such a send ended with no
    line at all (an independent review found this). Only what failed
    since the oldest waiting send was made: an older failure was on the
    screen when it happened. A result that went well meanwhile is not
    repeated there.
  - **While a text waits, the Send text box is empty.** It used to hold
    a text until it had arrived, which nobody could see while the box
    was locked for the ten seconds of a send. A text that did not arrive
    is back in the box as before; of several, the one typed last. A
    text that comes back while the box is open, and so was never seen
    in it, is not thrown away by sending the one being typed: the
    screens tell `sendText` what the box showed.
  - **The queue is in memory.** On disk it would start sends by itself
    long after they were made, with files that may have changed.
- **Owner's rule (2026-12-03): nothing is sent before the user has seen
  the list and tapped Send,** and both devices show every file on its
  way. "Never send files without confirmation from the popup and show
  all the progress in the popup itself"; "progress bars under each file
  with its time"; files "could be sending in parallel" (three at once
  "is fine"); "the same popup would appear on the receiver with the same
  files"; a popup that was closed while its device did not answer "will
  reopen … when the receiver comes online". The popup is inside the
  app, for when the app is open; the receiving side follows **Save
  automatically** / **Ask me first** as before. The design is
  `docs/superpowers/specs/2026-12-03-send-popup-design.md`.
  Builder's calls:
  - **Owner (2026-12-03, on seeing the real screens): each file's line
    has its percentage too,** before the megabytes: "55% · 2.1 MB of
    3.8 MB · about 1 min left". It is worded as the line for the whole
    transfer is, without the speed; never a hundred before the whole
    file is through.
  - **The request may list its files, and three uploads of one request
    may run at once.** Both are additions an older device does not see:
    a 1.0.0 receiver ignores the list and its answer has no `atOnce`,
    so it is sent one file at a time as before; a 1.0.0 sender lists
    nothing, so the new receiver shows each file from the moment it
    starts. A list too long for an old receiver (it refuses a request
    over 4096 bytes) is left out and the request made again. Checked
    against the code of the 1.0.0 tag, not against an installed 1.0.0.
  - **Still one send at a time.** Only the files of one send share the
    wire. Two sends at once would need two questions on the receiver.
  - **The popup shows what the controllers know; it holds nothing
    itself.** `SendController.shown` and `AppController.arrival` say
    what is on it, a host widget puts it up and takes it away, and
    every button calls a controller. So a popup that is closed loses
    nothing, and what a test can ask the controller is what the screen
    shows.
  - **Close puts the popup away; it never stops anything.** Stopping
    has its own button (**Stop sending**, **Stop**). A tap on the status
    line brings the popup back while the line is about that send or
    arrival.
  - **It opens by itself once for each send: when a send that waited
    for a device that did not answer reaches it.** Not when a send that
    only stood behind a travelling one gets its turn, not at each try.
    Every send that waited gets it, one after the other, as it goes.
    It does not push aside a list that is open, or the popup of a send
    that did not go; what wants the popup then gets it in turn when
    that one is closed, if it is still under way. (First built with
    room for one such send: the independent review showed the second
    of two sends to a sleeping device going without a popup.)
  - **All gone well: it closes by itself after two seconds.** Anything
    else stays until **Close**: what did not go must be read.
    (Changed 2026-12-14: nothing closes by itself any more, see "Tide:
    following a transfer".)
  - **Send in the list is never locked.** A list sent while another
    send travels says "Starts when the transfer under way is over."
  - **The cross beside a file only works before Send.** A file cannot
    be taken out of a send that is under way; **Stop sending** ends all
    of it.
  - **A text has no list:** its box with **Send** is that already.
  - **On the receiver the popup is made when the first byte of a file
    comes, not when the request does.** A request that is declined,
    given up or never followed by a file leaves nothing on the screen.
    A file's row counts what is on the disk; the sender's row counts
    what the network took, so on a slow link the sender's bar is ahead.
  - **The question stays where it was, and gains the list.** The first
    design let the new popup ask ("Decline" / "Save") in place of the
    in-app question, racing the phone's notification and the Mac's
    window. Built instead: every way of asking is untouched, the in-app
    question names each file, and the popup with the bars opens after
    **Save**. The asking is what the owner's devices do every day and
    can be checked on real devices only. The Mac's own question window
    (Swift) still says only how many and how big. *(Changed on
    2026-12-11: the Mac's question lists the files and the folder; see
    "Approved transfer design, as built" below.)*
  - **The buttons of the question keep their words, Decline and Save.**
    The sketch shown to the owner said "Accept".
  - **One popup of each kind.** A new arrival takes the place of one
    that stayed on the screen. When both are on the screen, the one
    that opened last lies on top; a tap on the status line opens both
    when both were put away, the arrival's on top.
  - **Buttons that have just appeared wait 0.6 seconds before they
    act** (`kPopupSettle`): **Close** and **Stop sending** after
    **Send**, and every button of a popup that opened by itself. On a
    phone **Stop sending** stands where **Send** stood, and a second
    tap on Send ended the send with "Cancelled. Nothing was sent."
    (found by the independent review). The buttons look as always;
    only the tap is not taken.
  - **The list turns into the send in place.** The controller shows
    the send before it tells anyone that the list is gone, so the
    popup is never taken away and put up again.
  - **A list goes to the device it names,** also if the chosen device
    changed while it was open.
  - **An arrival that is cut off by leaving the app** (an iPhone or
    iPad, a phone with background receiving off) **keeps its popup:**
    over, with how many files were saved, there when the app is opened
    again.
  - **Two files that arrive at once never share a half file.** The
    receiver makes each half file itself and only if the disk has none
    of that name, so the disk decides what "the same name" is
    (`Photo.jpg` and `photo.jpg`, an accent written in two ways). With
    one file at a time the first was in place before the second asked
    for a name; with three at once two such files were written into
    one, and one of them ended with the other's content while being
    reported as sent (found by the independent review, the one defect
    of this feature that could lose data).
- **Owner's rules (2026-12-10): sending to several devices.** "Let's
  say I have five devices in my circle, and I want to send something to
  them all, or just a few of them." The design, with the mockups the
  owner looked at, is
  `docs/superpowers/specs/2026-12-10-send-to-several-devices-design.md`.
  What the owner chose, each time out of two or three that were shown:
  - **Several devices are ticked in the Send to list, and the choice is
    remembered,** as the one device was (not: chosen anew for each
    send).
  - **A ticked device that is off is waited for, as before** (not: only
    the devices that are there right now).
  - **The dark card shows all the names, in smaller letters** *(the card
    is gone since 2026-12-11: the devices are rows with ticks on home)* (not
    "Pixel 8 + 2", not "3 devices"). When they do not fit: as many as
    fit, then "+ N".
  - **One popup for the whole send, and Stop sending stops everything
    that is left** (not: the old popup once for each device).

  Builder's calls:
  - **One device after another, never two at the same moment.** They
    share one Wi-Fi, so it would hardly be faster, and the progress
    would be harder to read.
  - **The devices the last search found go first.** A device that
    sleeps and stood first would hold the others back while it is
    looked for.
  - **Ticks apply with Done.** *(Superseded on 2026-12-11: ticks apply at
    once; there is no Done.)* Leaving the list any other way keeps the
    choice. The price: changing from one device to another is now three
    taps (untick, tick, Done) where it was one.
  - **Who unticks every device is left with none.** The app chooses a
    device by itself (the only one it finds) only before the first
    choice was ever made. *(Superseded on 2026-12-14: the app never
    ticks a device by itself; "Known devices and last seen".)*
  - **Cancel on the status line stops the whole send too,** as Stop
    sending does. Left as it was, the next device would start right
    after the one that was stopped.
  - **Nothing is said of a single device before the whole send is
    over,** except in the popup's rows: while part of it waits the
    status says who has it and who is waited for, and a device that
    declined or was busy meanwhile is named at the end. A text has no
    popup, so there it is heard only then.
  - **A text that did not reach every chosen device is back in the
    box.** Sending it again sends it to all of them, so a device that
    had it gets it twice. The other way costs the typing.
  - **Which file missed which device is not shown.** A device that got
    only some says "2 of 3 sent" with the reason in its row; the files
    go in their order, so it is the last ones that are missing.
  - **No "all my devices" that stands.** A device knows only the
    devices it finds. **Select all** is a tick on each row that is
    listed at that moment.
  - **On a phone, Select all is a button under Done,** where the sheets
    have their second button; the mockup had it as a link beside the
    heading, where the real sheet has its cross.
  - **A device that was ticked or unticked in the open list keeps its
    row while the list is open,** also when the search that runs
    meanwhile no longer finds it; it then says "not found", as a chosen
    one does. Without that, a tick made a moment before the search
    ended went with its row.
  - **"Device 2 of 3" counts the devices dealt with:** those that are
    over and those that were tried and are waited for. A device that
    comes back afterwards is the last.
  - **Nothing new travels.** A send to three devices is three sends of
    before, so every published version receives it and nobody has to
    update together (rule 5 is not touched). The settings file keeps
    the first chosen device under the old name as well, so that an
    older version put back over a newer one still has its device.
- **Owner's rule (2026-12-10): a device that comes back under a new id
  replaces its old self at once.** With the test version on their
  phones, the owner saw one of their phones twice in the other phone's
  list, once found and once "not found": its app had been installed
  afresh a few days before, which gives a device a new id, and the
  other phone still had the old one chosen. "We should really handle
  such situations and clean up such cache instantly." Builder's call:
  after every search, a chosen device that is not found, while exactly
  one found device has the same name, is taken to be that device. The
  found one takes the old one's place among the chosen, or, when it is
  chosen already, the old one is dropped. Not when two found devices
  share the name (which one it was cannot be told), and not for a
  device that is found under its own id. The price: of two devices with
  the same name, one of them off, the tick moves to the one that is on.
  Different names avoid it.
- **Builder's call (2026-12-02): the Mac is kept awake while files
  travel,** with the system's own `caffeinate`, tied to the app so that
  it ends with it. It stops the Mac from sleeping because nobody touches
  it; closing the lid still puts it to sleep.
- **Builder's call (2026-12-01): a file is sent under the last part of its
  path, and both `/` and `\` end a folder's name on every system.** A
  Windows path then gives the file's name wherever the code runs and is
  tested. Cost: a file on a Mac whose own name contains `\` is sent under
  what follows it. Before, no receiver took such a file at all, because a
  name with `\` in it is refused.

## Words on the screen

- **Owner's rule: "not found" explains itself.** The status says what to
  check: same Wi-Fi, app open there. With a VPN interface present it says
  that a VPN may be hiding the device.
- **Owner's rule: English, Russian and Serbian; the system's language by
  default.** Builder's calls: Serbian in Latin script only; a Language
  choice in the settings; all texts in one Dart table (controllers build
  status lines and have no widget context); a sent text file is named in
  the sender's language; macOS's own permission sentences stay English.
- **Builder's call: one status line for both directions,** as tall as its
  sentence needs, with the settings above it scrolling to make room.
- **Builder's call: a hint in red when notifications are off on the Mac.**
  An unanswered permission banner silently counts as "denied", and without
  the hint the user would never learn why nothing is announced.
- **Builder's call: device names are at most 30 characters,** start as the
  system's name, and can be changed in the app.

## The look (redesign of 2026-12-01)

- **Owner's rule (2026-12-01): the approved design in `designs/redesign/`
  is how both apps look.** Its guide says what each screen holds. The
  prototype there is a simulation: where it and the app's logic disagree,
  the logic wins. The departures, all builder's calls:
  - **Sending shows the count on both devices** ("Sending 2 of 5…", "Sent 3
    to Pixel 8."). The Mac prototype's "Sending files to Pixel 8…" drops it.
  - **One "ready" sentence for both:** "Ready to send and receive." The Mac
    prototype says "Ready to receive".
  - **The device list fills as devices answer,** with the searching row
    under it. The prototype shows only the spinner until the search ends.
  - **No status for a decline or a saved text on the receiving Mac.** The
    prototype shows one; the status keeps to sends and arrivals. *(For a
    saved or copied text this was reversed on 2026-12-11: home says it in
    one line.)*
  - **The phone keeps the hint "notifications are off"** in its settings,
    which the prototype does not draw.
  - **A device is shown by the app's own mark, not by a picture of a phone
    or a laptop.** The prototype draws a laptop for the Mac and a phone for
    the phone, but a device announces only its id, name and code tag: the
    app cannot tell a phone from a computer. A wrong picture (a laptop
    beside a second phone) would be worse than a neutral one. The small
    sign before "Send to" is an arrow for the same reason.
  - **Russian says "от" before a device's name** ("3 файла от MacBook
    Pro"), where the prototype says "с": "от" is right before any name. The
    Serbian sentence for a partly failed send ("Poslato: 2 fajla. Slanje
    nije uspelo: 1 fajl.") is built so that no word has to agree with the
    number.
  - **The first screens say the same on both devices.** The Mac prototype
    words "Connect your devices" a little differently from the phone's;
    the app keeps one sentence, and one for typing a code in.
  - **The small arrow of "Send to" follows the name's last word,** also
    on the last of several lines. The prototype shows only short names;
    beside a block of lines the arrow stood on the picture, apart from
    the name.
  - **A select on the Mac shows no hint when pointed at.** The row beside
    it already says what it is; it gets the design's thin frame instead.
- **Builder's call: every pop-up is one part, `Panel`:** a sheet from the
  bottom on a phone, a box in the middle on a computer. `Device` above the
  app says which; the parts draw themselves for one or the other. Colours
  come only from `Palette` (light and dark, following the system).
- **Builder's call: a question about incoming files and a received text
  cannot be dismissed by a tap beside them.** The question also ignores
  Back: only Save, Decline, its notification's buttons or the sender giving
  up close it. For a received text Back counts as Close.
  *(Changed on 2026-12-24: Android's Back declines; see "The audit
  before the stores".)*
- **Builder's call: the status has a tone as well as a sentence** (ready,
  done, sending, receiving, warning, hint), which picks its sign and
  colour. A send counts as "done" only when everything arrived.
- **Builder's call: with no device chosen the two actions are off** and the
  status says "Choose a device to start sending." While a send runs, the
  actions and the destination are off. *(The last sentence is superseded
  since 2026-12-11: only the two actions are off while a send is in front;
  the ticks stay usable.)*
- *(The two calls below are version 1's: since 2.0 there is no code to
  make or type at the first start; "Adding a device, joining, starting
  over" has what replaced them. The six digits of **Add a device** are
  still typed in two groups of three, in one field.)*
- **Builder's call: the code a new device made for itself counts once its
  big-digits screen was left with Continue (Done on the Mac).** Before, it
  counted at the tap on "Create a new code". Leaving the app on that screen
  shows the two ways again at the next start, with the same code.
- **Builder's call: a code is typed and shown in two groups of three,**
  in one field that lets only six digits in.

## The phone in the background

- **Owner's rule (2026-11-29): the phone receives without the app being
  opened.**
- **Builder's call: an Android foreground service keeps one Flutter engine
  alive.** It is the only way the existing Dart receiver keeps running with
  the app swiped away. Cost if wrong: the receiver would have to be
  rewritten in Kotlin.
- **Builder's call: a switch, "Receive when closed", on by
  default,** also after an update. Android then shows a permanent
  notification. With the switch off the phone receives only on screen.
- **Builder's call: it starts by itself** after a restart of the phone and
  after an app update.
- **Builder's call: what arrives while the app is away is a notification.**
  A question carries Decline and Save.
- **Owner's rule (2026-12-07): a text can be copied from its
  notification.** "I'm working in some application and I need this text
  … add this quick button so I can copy the text right from the
  notification pop-up." The notification has **Copy**: it copies the
  whole text and closes the text's box, and File Syncer is not brought
  to the screen. Owner's choice between two ways shown to them: the
  notification shows the beginning of the text (at most 300 characters)
  and not only who sent it. Until then a text's words were kept out of
  its notification (builder's call: a notification can be read by anyone
  holding the phone). `docs/superpowers/specs/2026-12-07-copy-from-notification-design.md`.
  - *Builder's call: not on a locked phone.* While the phone is locked or
    its screen is off, the notification says "Tap to open" in place of
    the words; it gets them when the phone is unlocked and loses them
    again when the screen goes off. Reason: when the owner chose, they
    were told that a locked phone hides the words. Android does not do
    that by itself: its own setting shows everything on the lock screen
    unless the user turned that off (seen on Android 15), so the app
    does it. **Copy** stays on the locked screen: what is copied there
    can be pasted only after unlocking, and nothing of the text is
    shown. Cost: if Android kills the app's process, the notification
    keeps what it showed last.
  - *Builder's call: the tap goes to the app, and the app copies.* The
    notification carries no text. Android's part tells Dart "Copy was
    tapped", Dart answers the open text with Copy, as its box does, and
    copies. So the box, the notification and the status line cannot
    disagree, and a text of 1 MB needs no second place to lie in. Cost:
    after a kill of the process the tap only takes the notification
    away.
  - *Builder's call: on Android every Copy goes through Android's own
    clipboard,* not Flutter's. Flutter's is answered by the screen's
    part of the app; with the app swiped away there is none, and by
    Flutter's Android code the call is then never answered (read, not
    tried). A Copy that hung would hold back every later text.
  - *Only Android.* The owner asked for iPhone and iPad as well. There
    the app runs only while it is on the screen, so a text arrives only
    into the open app, where the box with **Copy** is in front of the
    user, and there is never a notification. They were told before they
    chose.
- **Builder's call: battery first.** No permanent wake lock and no
  multicast lock. Cost: a sleeping phone may not answer a search until its
  address is known; the fix would be a multicast lock in the service.

## Separate people on one Wi-Fi

- **Owner's rule (2026-11-29): people are kept apart.** "They just want
  to see their own devices." From 2026-11-29 to 2.0 a six-digit code did
  it; the calls of that time are in git history (this section before
  2026-12-12).
- **Since 2.0 (owner's rules of 2026-12-10, `docs/superpowers/specs/2026-12-11-encryption-design.md`):
  circles in place of codes.** One circle per person, with one long key
  that its devices share; a device is in exactly one ("No, I don't want
  to send to friends"). A device lists only the devices that announce
  its circle's tag and prove the key, and refuses every request without
  the circle's bearer. There is no sending between circles, and no
  second list of "other people nearby". (One way out since 2026-12-19,
  by the owner's decision: files can be shared by a link, with a browser
  instead of a device. "Sharing by link", below.)
- **The circle is the key's, not the build's.** Since 2.0 the build's
  token is mixed into nothing that travels; it is left for the update
  check and the version 1 hint ("Who may talk to whom" in
  `docs/how-it-works.md`). So a device of another build can be added to
  a circle like any other (follows from the code; not tried).
- **A new device asks at its first start** (**This is my first device**
  / **Join other devices**) and shows nothing else until answered, as the
  code's first start did. It shows again whenever the device has no key
  (builder's call: the spec tied it to `codeChosen`, which is kept only
  for the version 1 hint).
- **No compatibility with version 1, and nothing carried over** (owner,
  2026-12-10): every device is updated and added again by hand, once. A
  device of one's own that still has version 1 is listed as "update File
  Syncer there" and never sent to (builder's call, in the spec).
- **The chosen "Send to" devices are kept when the key changes.** They
  show as not found until the search with the new key finds them.

## Adding a device, joining, starting over (2.0, 2026-12-12)

The screens that replace the code. Not published, not seen on a device
yet (`docs/open-items.md`).

- **Builder's call: the first start has two ways and nothing else:**
  **This is my first device** (it makes the key at once) and **Add to my
  devices** (it asks for the six digits). Nothing else is shown until the
  device has a key: on a phone after file access, on a computer in the
  whole window under its bar, and Settings stays shut.
- **Builder's call: joining gives up after a minute in all**
  (`kJoinGiveUpAfter`, `app/lib/src/joiner.dart`). The minute holds the
  five seconds of looking, the wait for an adding device that is busy
  with another new device (up to 20 s) and a handshake, which takes well
  under a second on a working Wi-Fi. Nobody watches "Looking for your
  other device…" for longer. After it the screen says that no device is
  adding, or that the device could not be added, whichever was last.
- **Builder's call: Cancel really stops joining:** nothing more is sent,
  and a key that comes after is not kept. It stops as soon as the page or
  box is left (its arrow, Cancel, the system's Back, Escape, a click
  beside it), not once it has finished going away: a key that came in
  those 150 ms or more was kept before (found in review, 2026-12-12).
  On a phone the page's back arrow is its Cancel, as on the design's
  enter-code page. One joining runs at a time: a
  second one while one runs is refused at once ("Couldn't add this
  device") and changes nothing. A joining that ends after this device got
  a key of its own (**This is my first device**, **Start over**) keeps
  nothing either. The costs are in `docs/open-items.md`.
- **Builder's call: a key that cannot be saved is not used**
  (2026-12-12). The device goes back to the key in its file, as it would
  after a restart, and the screen says that it could not be added; a new
  try saves the key again. Before, it went on with the new key until the
  next start, and a second try said "Added" on both devices with nothing
  in the file. While it is being saved the new key is already the
  device's own, so that a second tap, or a joining that ends meanwhile,
  sees it. A listen that starts meanwhile (the app back on the screen,
  a busy port tried again) takes it too; when the save fails, the
  device listens again with the key in its file, else its old devices
  would no longer reach it (found in review, 2026-12-12).
- **Builder's call: Add a device closes as soon as its page or box is
  left,** not once it has gone, and closes only the one it opened: its
  digits add no device while it goes away, and one opened again at once
  keeps its own digits.
- **Builder's call: joining from a device that has devices of its own
  warns first:** "This device will leave its N devices and join the new
  ones." N counts the devices of its own that the last search found,
  without those that still have version 1, which are not in its circle.
  With none, the digits are asked for at once.
- **Builder's call: the phone keeps its screen on while Add a device is
  open,** because an iPhone or iPad stops listening when it locks. It
  goes through `wakelock_plus`, which the app already uses while sending
  and receiving; that package does what the plan named:
  `FLAG_KEEP_SCREEN_ON` on Android, `isIdleTimerDisabled` on iPhone and
  iPad. With it go the app's own locks of sending and receiving (`hold`):
  on Android the processor and the Wi-Fi, on iPhone and iPad the short
  while iOS gives an app that has just left the screen. No new native
  code. Computers: nothing. It lets go once a device was added, after
  three wrong tries, after five minutes and when the page is left. Off
  the screen it stays while the phone receives in the background
  (Android's default): Add a device still works there, the locks on the
  processor and the Wi-Fi keep a dark phone reachable for the join it
  still offers, and the five minutes cap what they cost. Receiving in
  the background holds no lock of its own (`ReceiveService.kt`). With
  background receiving off, and on an iPhone or iPad, the app stops
  listening off the screen, so there it lets go; back on the screen it
  is taken again if Add a device is still open. (This corrects an
  earlier call that let go off the screen in every case.)
- **Builder's call: three wrong tries also say that they may not have
  been the user's,** since anybody on the same Wi-Fi can try digits.
- **Builder's call: Start over with a new key asks first** ("Every other
  device will have to be added again.") and its button is red: on a
  phone the page's stop button, on a computer the danger button.
- **Builder's call: the screens take the look of the design's code
  screens** (setup, enter-code, created, change-code, in
  `designs/mobile/settings.js` and `designs/desktop/preferences.js`). The
  differences that were chosen: the phone's Add a device page puts what
  to do above the digits, as the computer's does, because the English
  line ends "and type:"; the six digits are in the system's font with
  figures of one width, as the design's CSS has it, not in a monospaced
  font; the boxes on a computer have no back link, since their Cancel
  does the same; the first start has no back arrow, as there is nothing
  to go back to. In the phone's settings the three new rows hold no
  value and carry the design's chevron; in a computer's, each is a row
  with its name and its button, as the design's rows with a control are.

## Security

What 2.0 protects against, and what not, stated plainly (the spec's
"What it protects, and what not"; version 1's model, plain HTTP with a
token and a code that were not secrets, is in git history):

- **Protected:** nobody on the network can read what is sent (the files,
  the text, the names of the files): every connection is TLS 1.2 or newer
  with the circle's certificate, which the client checks against the key
  and nothing else. Nobody without the key can send to a device, pose as
  one, or join: requests need the bearer made from the key, and adding
  needs the six digits while **Add a device** is open. Listening gives no
  way to the key or the digits (SPAKE2).
- **Not protected:** files once saved, and the key on a stolen, unlocked
  device (a lost device means a new key: **Start over**); that a device
  runs File Syncer, its name, and which devices belong together (they
  announce the same tag); how much is sent and when (each file is a
  connection of its own); one's own devices from each other (they all
  hold the same key). Not goals, by the owner: sending to somebody
  else's devices (a link for a browser is something else: "Sharing by
  link", below), a device in two circles, removing one device while the
  others keep the key.
- **The bearer is compared in constant time** (`sameBytes`), and so is
  the certificate's public key (`holdsCircleKey`).
- **The phone's release build is signed with the build machine's debug
  key,** also the published one (`docs/releasing.md`). Cost: a build from another
  machine cannot update the installed app.
- **`404` is answered before `401`.** Route names are not secret.
- **Three requests need no bearer:** "who is there?" (`GET /who`, since
  2026-12-07) and the two of adding (`/join/start`, `/join/finish`). The
  first answers what the device announces to the whole network anyway:
  its id, its name, the version, the tag, and whether it is adding. The
  question carries no bearer, so nothing secret goes to whoever answers.
  The difference to the announcement: it is answered to whoever reaches
  the port, also from beyond the local network if a router lets them in.
  The two of adding are answered only while **Add a device** is open,
  and what they refuse is only counted.
- **The app talks to the internet for one thing: to look for a newer
  version of itself** (since 2026-12-07, by the owner's decision;
  "Public downloads"). It asks GitHub, over HTTPS, for one small file
  and its signature, and on **Yes** for the new version. What protects
  the user is not GitHub and not HTTPS but the signature: the small file
  counts only when it is signed with the key whose public half is built
  into the app, and the downloaded app only with the size and SHA-256
  that file names. The private half is on the build Mac alone. **Who has
  that file can make every installed app install anything**; it is as
  precious as the key that signs the Android app. Not protected against:
  somebody who can hold back the answer (the app then simply does not
  learn of a new version), and a signed update that is itself bad.
- **Owner's direction (2026-12-06): the app is to have a security
  focus.** "I would like my app to have security focus"; encryption "is
  a good idea"; sending by a link that a browser opens, as LocalSend has
  it, is not wanted (lifted by the owner on 2026-12-19 for links whose
  files are sealed: "Sharing by link", below). For money, at most a donate button. None of it is
  designed or built yet. The owner asked how encryption would work here
  and was told the outline: each device makes a long key of its own, the
  six digits are used once to join a device and no longer admit anyone
  afterwards, every send gets a fresh key, and a version with encryption
  does not talk to one without. Before any of it is built it needs a
  design the owner has agreed to, and it changes what travels between
  devices (rule 5).
- **Owner's rules for encryption (2026-12-10):** one circle per person
  with one long shared key, a device in exactly one circle ("No, I
  don't want to send to friends. So my idea is okay, we have a shared
  key and we have circles."); a new device is added from a device that
  is already in, with six digits that work only while **Add a device**
  is open; on the day the encrypted version arrives every device is
  added again by hand, once (chosen over carrying today's code over by
  itself). Told to the owner and not objected to: TLS between the
  devices, a hard cut to 2.0.0, a lost device means a new key. **The
  design:** `docs/superpowers/specs/2026-12-11-encryption-design.md`,
  written and approved by the owner on 2026-12-11 ("approved"); building
  started the same day on the branch `encryption`, at the owner's word
  ("approved, implement it"), while 1.6.0 was still being tested.
  **Measured on the build Mac (2026-12-10, outside the app):** TLS in
  `dart:io` 145 MB a second with both ends on the Mac (plain HTTP 2510);
  sealing in Dart with the `cryptography` package 13 to 24 MB a second,
  below the owner's Wi-Fi (42 MB a second), hence TLS. **Measured on the
  HONOR (2026-12-11, the plan's gate):** a throwaway release-build app
  with the same `dart:io` server and client, 1 GB a run, two runs each
  way, over the owner's Wi-Fi with the Mac on Wi-Fi. Within the phone
  (both ends in the app) TLS 67 MB a second (plain 1168). Mac → phone
  TLS 44, plain 37: no loss, the Wi-Fi varies more than that. Phone →
  Mac TLS 45, plain 49, the same in both runs: about a tenth slower,
  just within the plan's limit, so building went on. When a phone sends,
  TLS is now close to being the slower part. Not measured: Windows, the
  Xiaomi, the iPad.
- **Builder's call (2026-12-11, after a second security reading): one set
  of digits is proved in three handshakes at most, over all its
  typings.** The design's "three at most" for a stranger posing as an
  adding device held for one typing only: each typing of the same digits
  gave three more guesses, and a stranger answering under the id of the
  user's adding device, found first, hid that device (the new device took
  one device per id). The new device now takes a device as its id at its
  address, counts per set of digits the handshakes in which it sent its
  proof, for as long as digits work (five minutes), and refuses a fourth
  at once: ask the adding device for new digits, that is, close **Add a
  device** there and open it again (`JoinResult.newDigits`; its words
  come with the screens). A typing in which no proof went out costs
  nothing. The price: a device that answers at two addresses (a Mac on
  Wi-Fi and on a cable) is tried at both, and wrong digits then count
  twice there. Two typings of the same digits that run at the same time
  share the three: the count is taken again at the moment of each proof,
  and a handshake that finds them spent ends without one (the adding
  device counts it as dropped); found by the review of this change, where
  two typings at once sent four. Typed digits are kept only while they
  count: those older than five minutes go at the next typing, and all go
  once the device is added.
- **Builder's call (2026-12-11, with the second reading's fixes): a new
  key ends the old key's connections at once.** When this device's key
  changes (Start over, or it is added to other devices), its client
  closes every connection made under the key before, one still being
  made included, and the send under way, stopped by the same change,
  ends at once. Before, a connection still waiting for a device that
  never finished its handshake ended only at the connect limit (3 s), or
  at the next request. A user's Stop does not close them: the client is
  shared by every send, so a connection still being made then ends at
  the connect limit, with nothing sent (`docs/open-items.md`).
- **Builder's call (2026-12-11, after a second security reading, with
  the limits the reading's brief set): a TLS handshake has 10 seconds,
  and a device keeps at most 64 connections open.** Dart's own TLS
  sockets cannot give a handshake up, so a stranger's silent connection
  stayed open for good: 300 of them took a receiver from 18 file
  descriptors to 318, and a Mac app started from Finder may have 256 in
  all, after which it can neither take a connection nor save a file. Both
  sides now make their TLS connections with this project's own sockets
  (`protocol/lib/tls_socket.dart`, adapted from Dart's), chosen over two
  ways that keep Dart's sockets, because only these close a stalled
  handshake on both sides. A 65th connection is closed as it comes, and
  every answer of the receiver has 10 seconds. A connection keeps its
  place until its socket is really closed, so the 64 places bound the
  sockets, not only the connections in use: Dart closes a TLS socket only
  once the other side has read what is still to be sent, so a closed
  connection gets 5 more seconds for that, and then it is ended anyway,
  its TLS socket and the plain socket under it (on both sides), the
  latter with a reset, so that the system too lets go of what it kept
  for the connection (the decision on the reset, below). The
  first build freed the place at the close, and a stranger who asked "who
  is there?" and never read the answers took a receiver from 11
  descriptors to 331 in five waves of 64 while it counted 64 connections
  at most; now the same five waves leave it at 75 at most (11 of its own
  and 64), and back at 11 after them. Each stage of a connection has its
  time: at most 10 s of handshake, 10 s for an answer the other side does
  not read and 5 s more, and 20 to 40 s for one that finished TLS and asks
  nothing (Dart's server had 2 to 4 minutes); the app's clients let an
  unused connection go after 15 s, before that. These times bound a stage,
  not how long a place is held: a stranger who sends a request within
  every 20 s, or reads its answers slowly, keeps its place for good. What
  the cap bounds is how many places, and so how many sockets, there are.
  The price: a stranger on the same network can fill the 64 places by
  connecting again and again, and while it does, the user's own devices
  are turned away as well ("not found"). Without the cap the same stranger
  ran the receiver out of descriptors, which stopped files being saved
  too. Not built, as a later hardening: a cap per address (it stops only a
  script from one address, and IPv6 gives a stranger addresses at will)
  and closing the oldest connection that has made no request with the
  bearer when the places are full (it would raise the rate an attacker
  needs about two-hundred-fold, but needs each request tied to its socket
  on every request's way).
- **Builder's call (2026-12-11, with the second reading's fixes): what
  anyone may make a device refuse is counted, not written down line by
  line.** A request without the bearer (401), one for no such place (404,
  and a path that cannot be read), a connection turned away at the cap, a
  handshake given up, an answer cut off at its deadline and, while **Add a
  device** is open, a refused request to add a device (400, 403, 408, 409,
  410; anyone may send one then) are counted, and one line of counts is
  written a minute after the first of them; a quiet minute writes nothing,
  and nothing is written after the receiver is closed. Before, every 401
  and 404 wrote the stranger's path, and a stranger sending a thousand
  requests in one go wrote a thousand lines, in a log the Mac never
  rotates. The line holds only numbers, so the owner still sees that
  something is being turned away, which "not found" alone does not tell.
- **Builder's call (2026-12-11, with the second reading's fixes, round
  2): a connection closed on a stranger who stops reading ends its TLS
  socket through an error raised on the plain socket under it.** Dart
  frees what its TLS keeps for a socket, outside Dart's memory, only at
  that socket's own end, and a TLS socket closed with what the stranger
  sent still unread in it never reached that end, so every such close
  kept about 100 KB for good (`docs/lessons.md`). Dart's TLS ends a
  socket whatever it holds on one input only, an error from the plain
  socket under it. So both sides hand it a plain socket of this
  project's own, which passes everything through (`_Plain` in
  `protocol/lib/tls_socket.dart`), and raise that error at the end of a
  closed connection's 5 s and when a handshake is given up. Weighed and
  not taken: keeping the read side open and throwing away what comes,
  so that the buffers are empty at the close. Dart looks at the buffers
  as they were at its last pass over them, and against a stranger who
  keeps sending, whether they were empty then is a race.
- **Builder's call (2026-12-11, with the second reading's fixes, round
  3): a connection ended at the end of its 5 s is reset.** Closed
  plainly, its socket kept what it still had to send in the system, in
  FIN_WAIT_1, for as long as the stranger held its end open without
  reading, and the 64 places did not count it, as the socket was closed:
  on the Mac, a stranger who opened 8 waves of 64 and kept every end left
  512 such sockets holding 75 MB while the receiver counted none, and
  could go on at about 0.6 MB a second. An earlier ruling had left it
  "bounded by the cap"; the measurement disproved that. Now, on both
  sides, the plain socket gets `SO_LINGER` on, 0 s, just before that
  close (`resetOnClose` in `protocol/lib/tls_socket.dart`), and the close
  resets the connection: the system throws away what it could not send.
  Only there: a connection that ends by itself, a 408 that the other side
  reads included, closes gracefully, since a reset would throw away its
  last bytes too. If the option cannot be set, the socket is closed
  plainly, and nothing is written down. Its values differ by system
  (`docs/lessons.md`); those of Windows are not seen working yet.
- **Builder's call (2026-12-11, with the second reading's fixes, round
  4): a handshake given up is reset too.** On the receiver's side at its
  deadline and when the receiver closes; on the app's side when it gives
  up its own connection while the handshake still runs (at its 3 s to
  connect, or at a new key; a user's Stop does not close the shared
  client, so a connection still being made then runs to its 3 s, as the
  call above on a new key says). What such a socket has sent is small (the
  receiver's answer to a client hello is 576 bytes), but nothing bounded
  how long a stranger who holds its end shut could make the system keep
  it. Not reset: a handshake that fails, which Dart's TLS closes itself
  before this code hears of it, and a connection the app gives up after
  it was handed over, which is no longer a handshake.
- **Builder's call (2026-12-19, after an independent review): a
  connection that breaks off right after its handshake gives its place
  back, and headers have 64 KB.** Both were holes since 2.0, found by the
  review of sharing by link, which has them in its own server too.
  The first: Dart's HTTP server sets an option on every connection before
  it listens to it, and where the other side has reset it by then, that
  throws, and the server lets go of the connection without closing it.
  Each such connection kept one of the 64 places for good: after 113 of
  them nobody got in any more until the app was started again. No
  attacker is needed for it, only time: a device that gives up a question
  at that moment does just that. Now such a connection ends and is
  counted off (3,000 in a row take no place). The second: that server
  takes a megabyte of headers, and keeps of many short ones many times as
  much: 55 MB from one stranger took 580 MB more memory. Between two
  requests a connection is now cut after 64 KB (`kHeadLimit`), five times
  what the longest folder names need; the body of a request that is being
  answered is not counted. At the worst, 64 such visitors at once now
  take about 130 MB for a few seconds, and each of them is cut.
- **Builder's call (2026-12-11, with the second reading's fixes): a file
  of the user's own device that is refused is read to its end first.**
  When the bearer is right and the file is refused (more bytes or files
  than were asked for, a name that cannot be saved, no length), the
  receiver reads the rest of the body and throws it away, and answers
  only then: the sender counts one failed file and sends the next. Answered
  at once, the connection is closed under the body still coming, the
  sender sees a broken connection and stops the whole send. The body may
  take as long as an upload, with no more than 10 s between two pieces,
  and the request stays open meanwhile. A request without the bearer is
  never read past the 10 s of its answer.
- **Builder's call (2026-12-12, the second reading's sixth finding): an
  announced device is listed only once it has proved that it holds the
  circle's key.** The tag in an announcement is public: anyone on the
  Wi-Fi hears it and can announce it too, with any name and any id.
  Until then such a stranger was listed as one of the user's devices,
  and one that also took the id of a real device could be the address a
  send went to first. The send failed at TLS, so nothing reached the
  stranger, but the list was wrong and the real device could be missed.
  Now `Search` (`app/lib/src/direct_search.dart`) asks an announced
  device who it is (`GET /who`) at the address it announces, through the
  client that checks the certificate, as the direct search asks, and
  passes it on only when the answer comes with the id it announced. A
  send takes the first address of its device that proves itself and
  skips the others. **The cost: one question for each announced device
  at each address, per key.** A device that has proved itself at an
  address is kept so while the key stays, and is asked again once it
  changes. What the direct search finds has proved itself already and is
  not asked again. A device that failed (no answer, a refused
  certificate, another id) is asked again by the next search. Kept out
  for as long as the key stays, a device that was asleep for one search
  would stay off the list until the app is started again, and a
  computer's app runs for weeks. A version 1 device has no TLS and can
  prove nothing: it is listed as outdated, as before, and never sent
  to. Adding a device is unchanged: the new device has no key to check
  with, and sends nothing secret. The price: what is announced for an id
  at an address where it has proved itself is believed while the key
  stays; a stranger who later has that address and announces that id is
  listed, and a send to it fails at TLS, as before. Nothing that travels
  between devices changed (`GET /who` over TLS existed).
- **Controller's ruling (2026-12-12, the review of the above): the checks
  are capped, the name is the device's own, and a send that cannot
  reach a device drops its proof.** A stranger who announced a few
  hundred devices at addresses that take the connection and then keep
  TLS waiting made every search open that many connections at once, on
  top of the direct search's own (64 at a time on Apple's systems, 128
  on Android, 256 on Windows), while an app started by macOS may hold
  256 open files, connections included (`docs/lessons.md`, "Asking many
  addresses at once"). Past that, a file being saved and the real
  devices' own checks fail. Now at most 16 checks are under way at a
  time, in all searches together (`Search.checksAtOnce`). The rest wait:
  first the devices the user has chosen and the device a send looks
  for, so that a flood delays them by one check's time at most (2 s),
  then the others in the order they came. A device that has proved
  itself, and a version 1 device, take no place, and what a search still
  waited for when it ended is not asked. The list shows the name a
  device gives itself in its answer, not the announced one: anyone can
  announce a real device's id at its real address under another name,
  and the real device then answers the check. And a proof is dropped
  when a send cannot reach that id at that address (no answer, another
  device, a request that reached another device): a device whose
  address changed, a rotating private Wi-Fi address for one, leaves no
  proof behind for a stranger who takes the old address over. The cost
  is one more question after a passing hiccup.
- **Builder's call (2026-12-12, the last re-review of the above): a
  device that has proved itself and is announced under another name is
  asked again.** A rename is announced at once, but the list and the
  saved device kept the name of the first check until the key changed,
  the app started again or a send failed there. Now such an
  announcement has the device asked again in one of the same 16 places;
  the name it gives then is kept. A stranger who announces a real device
  under other names costs one question for each such announcement, in
  those places. Fix round 1 of the same review added two things. The
  proof goes only when someone else answers there (a certificate without
  the circle's key, no TLS, or a device of the circle with another id);
  when nobody answers, the proof and its name stand, so that a stranger
  cannot take a sleeping device off the list by announcing its id under
  another name (`askWhoTelling` tells the two apart). And a name that the
  announcement had to cut (`encodeName` keeps at most 200 encoded
  characters, about 22 of the 30 when each takes three bytes) counts as
  the device's own name: such a device was asked again at every search.

- **Calls made during the build of 2.0, gathered on 2026-12-12 (Task
  10), each with its reason:**
  - **SPAKE2 is not constant-time** (`spake2.dart` on pointycastle's
    P-256 and Dart's `BigInt`, against RFC 9382 §7). Kept: a P-256 of our
    own in constant time would be the bigger risk, and what timing could
    leak, from one handshake of at most 20 s on a home network, is
    negligible. Builder's call, accepted by the controller.
  - **The password is the HKDF of the digits** (`joinPassword`), not a
    memory-hard hash: SPAKE2 gives a listener nothing to guess against
    offline, and a guess online costs one of three tries, so slowing a
    guess buys nothing.
  - **Anyone on the Wi-Fi can close Add a device** with three bad tries:
    every failed handshake counts, from whoever it comes. The remedy is
    to open it again, for new digits; the host's line says that wrong
    tries can come from someone else on this Wi-Fi. Kept: counting only
    some failures would give a guesser more than three.
  - **The tries live in memory only:** a restart closes Add a device,
    and opening it again gives new digits and three new tries. New digits
    make the old guesses worthless, so nothing needs to survive.
  - **The five minutes use the wall clock** (`DateTime.now`), not a
    monotonic one: a clock set back during those minutes keeps the
    digits open longer. Builder's call, kept; in `docs/open-items.md`.
  - **Joins run one at a time**, on the host (a second start is refused
    as busy, not counted) and on the new device (one typing at a time):
    one secret state at a time, and the counting stays exact.
  - **Two addresses cost two tries per typing:** the new device takes a
    candidate as an id at an address, so a host with two addresses (a
    Mac on Wi-Fi and on a cable) is tried at both, and Add a device then
    closes after two wrong typings. The price of not letting a stranger
    hide the real host behind its id (the call above, on three
    handshakes).
  - **Keep-awake while Add a device is open:** always while the app is on
    the screen; off it only while the phone receives in the background
    (`on = adding && (on screen || background)`). A device that sleeps
    cannot be found by the new one; a phone off the screen that does not
    receive in the background has nothing to answer with.
  - **A Stop waits for the 3 s connect limit:** a user's Stop does not
    close the shared client, so a connection still being made runs to
    its 3 s, with nothing sent. Only a new key closes the old key's
    connections at once (the call above).
  - **The Mac's traffic lights keep their own title-bar row,** above the
    app's bar, where the approved design puts them inside the bar. A
    known difference from the design; the owner was told.
  - **HKDF and HMAC come from `crypto`, AES-GCM from pointycastle,** not
    from the `cryptography` package the spec named (builder's call):
    pointycastle carries the P-256 curve that SPAKE2 needs anyway.

- **The key stays out of backups.** `settings.json` holds the circle's key, so on Android `allowBackup` is off and the data-extraction rules exclude everything from cloud backup and phone-to-phone transfer, and on iOS the Application Support folder is marked excluded from backup at start (received files are in `Documents` and stay backed up). Otherwise a restored phone would be a second device with the same id and key.

## Public downloads

- **Owner's rule (2026-12-02): the apps are published for anybody to
  download, and it is one app for everyone, the owner included.** Until
  then every build had its own token and was "one circle of trust". The
  owner was told what changes: everybody who downloads has the same token,
  so between them only the six-digit code was left (until 2.0), and someone on the same
  Wi-Fi who has the app and the skill can find a code and send files and
  texts to that device (not take any). Offered instead and not taken: a
  second, private build for the owner's own devices; making the code a
  real lock first; no downloads. The published apps carry the token the
  owner's devices already had, so nothing had to be updated together.
- **Owner's rule (2026-12-02): the Android download is signed with the key
  the owner's phones were installed with** (the build Mac's debug key), so
  that they update in place. Offered and not taken: a new release key and
  one uninstall per phone.
- **Owner's rule (2026-12-02): published right away,** with the redesign
  and the Windows app made `main` on GitHub.
- **Builder's calls, each with its reason:**
  - *The downloads live on the GitHub Releases page and the README links
    to "latest".* That is where people look for them. The file names
    carry no version, so the README's links never go stale.
  - *Windows gets an installer* (Inno Setup, for the current user, no
    administrator rights, the same folder as `tool\install_windows.ps1`):
    it gives a Start menu entry and an entry in Windows' list of apps, and
    it updates a running copy by asking it to quit in its own way. The
    three C++ runtime files travel with the app: a PC without Visual
    Studio may not have them.
  - *The Mac gets a disk image with the app and a shortcut to
    Applications.* It is not signed with an Apple Developer ID: that needs
    a paid account, which the owner has not said they have. macOS
    therefore has to be told once to open it.
  - *A mark of the token is in git* (`tool/release_key_mark.txt`: twelve
    letters of its SHA-256), and the packaging scripts refuse any other
    token. A release built on a computer with another token would look
    fine and reach nobody. The mark says nothing about the token.
  - *The build-it-yourself way stays in the README,* now as the way to a
    closed circle of one's own.
  - *No automatic builds on GitHub yet:* they would need the token and the
    signing key stored there, which is the owner's to decide.
- **Owner's rule (2026-12-04): the second version is published,** with
  the send that waits for its device and the list with the two popups
  ("generate the latest binaries… upload them on GitHub as the latest
  versions. Give the change logs"). It ends the word of 2026-12-03 that
  kept the downloads at 1.0.0. The branch `send-popup` became `main` with
  it: a release is made from a commit that is on GitHub
  (`docs/releasing.md`).
  - *Builder's call: it is 1.1.0, not 2.0.0.* It adds things; nothing
    that 1.0.0 sends or expects was changed, so nobody has to update all
    devices together. The release notes say what an old and a new device
    do with each other.
  - *Builder's call: what changed is written in the release's notes on
    GitHub,* which the README links to. No second list of changes is
    kept in the repository.
- **Owner's rule (2026-12-07): the third version is published,** with
  the search by asking for a computer on a cable, and the search at
  every opening of the app. The owner, after the search by asking was
  built: "commit merge and push", "install on all the phones, macbook,
  windows and iPad", "Also reupload all the builds on GitHub with updated
  version", and for the words: "yes, change the wording in the README".
  - *Builder's call: it is 1.2.0.* It adds one request between devices
    and changes none, so nobody has to update all devices together; but
    a computer on a cable and a phone on Wi-Fi find each other by asking
    only when both have it. The release notes say so.
  - *Builder's call: the README says "network", the app still says
    "Wi-Fi".* The owner named the README. The texts in the app
    ("Searching your Wi-Fi…", "Check that Wi-Fi is on") were left and
    the owner was told: `docs/open-items.md`.
  - *Published before a cable was seen working,* which the owner knew:
    the user who reported it can only try it with a published version.
- **Owner's rule (2026-12-07): the apps update themselves.** "I don't
  want to ask users every time to download new app." Agreed that day:
  the app asks GitHub once a day, and at once when a button in the
  settings is pressed, whether a newer version is published; a pop-up
  asks **Yes** or **No** and comes back the next day after **No**; on
  Windows **Yes** does everything by itself, on Android it ends with
  Android's own question, on a Mac it opens the download page; with no
  internet nothing happens, "as if nothing was checked". The owner
  agreed that the app contacts GitHub for this (it contacted no server
  before) and that every update is signed with a new key kept on the
  build Mac. The design as agreed is in
  `docs/superpowers/specs/2026-12-07-auto-update-design.md`; how it was
  built is in `docs/how-it-works.md`, "Updates". Built that day and
  published that day as version 1.3.0, on the owner's word after their
  own test ("Everything went well … you can publish it and release a new
  version on GitHub"). The builder's calls, where
  the building went beyond or beside the design:
  - *"Once a day" is twenty hours, not twenty-four,* counted from the
    last check that got an answer. Somebody who opens the app at about
    the same time every day would otherwise be asked every other day.
  - *The buttons say **Update** and **Not now**,* not Yes and No: every
    other button of the app names what it does. The owner said "yes no"
    of the behaviour; the words can be changed in `l10n.dart`.
  - *The settings' button starts the update at once* when there is a
    newer version, without the pop-up's question: it is called **Update
    to the latest**, and whoever presses it has said yes.
  - *When that button gets no answer it says "Can't check right now".*
    The owner's "nothing, as if nothing was checked" is kept for the
    check the app makes by itself; a button that does nothing looks
    broken.
  - *The app does not come with its question, and does not install,
    while files are being sent, received or waiting to be sent.*
    Installing ends the app, and what waits for a device is not kept
    when the app ends. The update waits and says so.
  - *Only the published app looks for updates.* An app somebody built
    themselves carries a key of its own (`isPublishedBuild` in
    `version.dart`): on Windows the published installer would replace it
    with an app that cannot talk to its devices, on Android it would be
    refused every day.
  - *The big file is fetched from the release that the signed file
    names* (`releases/download/v1.3.0/…`), not from `latest`: a release
    published in between cannot get mixed in.
  - *A file must have exactly the signed size and SHA-256, and the
    version number must be higher than the app's own.* So nobody who
    takes over the place the files come from, without the key, can make
    an app install anything, and an old signed file cannot push an app
    back to an old version.
  - *The signature is Ed25519, checked in plain Dart* (the package
    `cryptography`): the same code on every system, and the same code
    signs in `app/tool/update_file.dart`. A test holds it to the
    standard's own example.
  - *On Android the app asks to update without Android's question*
    where Android allows that (12 and newer): the owner wanted as little
    to do as possible after **Yes**. In the emulator Android then
    installed without asking once the user had let the app install apps.
    Android checks by itself that the new app is signed like the old.
  - *The four values that let a build be tried without publishing*
    (`FS_UPDATE_FROM`, `FS_UPDATE_KEY`, `FS_VERSION`, `FS_BUILD`) are
    fixed when the app is built and cannot be changed in an app
    somebody has. The packaging scripts never give them.
  - *Nothing is sent to GitHub but the request itself,* with Dart's own
    name as the program asking: no id, no name, no version.
- **Owner's rule (2026-12-07): the owner tests on their devices before
  anything is published.** "I just want to test them before publishing
  on GitHub … I would test them on the devices and then, if everything
  works okay, you would publish it." So a version goes onto the owner's
  Mac, laptop and phones first, and is published only when the owner
  says it works. Builder's call for the first time: because nothing
  newer is published for the apps to find, the test version is numbered
  below the release (1.2.9, build 3, for 1.3.0+4), so that publishing
  the release is also the first real update, seen on these devices
  before anybody else's app looks for one (`docs/releasing.md`, "A test
  version on the owner's devices").
- **Owner's rule (2026-12-09): the update question says what is new.**
  "When users on the mobile phones see the new version, can we show
  what appeared there in all the languages which this application
  supports, like the major features. Not a big list, but just several
  items what was added." So the question lists, under the two versions,
  a few lines of what the newer version brings, in the language the app
  is shown in. The owner approved the short design shown to them ("Yes,
  implement it this way"): at most five lines in English, Russian and
  Serbian, written by the builder at each release and shown to the
  owner before publishing; carried in the signed file; the same on a
  phone, on Windows and on a Mac. They were told the catch first: the
  pop-up is drawn by the app that is installed, so the apps up to 1.4.0
  never show a list, and the first one is seen when an app that has
  this is offered a later version.
  `docs/superpowers/specs/2026-12-09-whats-new-in-update-design.md`.
  - *The lines travel in `update.json`,* as one more field (`news`, by
    language). The app already fetches that file and believes it only
    with the author's signature, so nobody else can put words into the
    pop-up, and nothing more is asked of the internet. The apps people
    have read the fields they know and go on updating (looked up in
    their code: `UpdateInfo.parse` of 1.3.0 and 1.4.0 takes `version`,
    `build` and `files`, and nothing else can make it refuse).
  - *The app reads the lines forgivingly; the tool that signs them is
    strict.* Words that are not as they must be must never stop an
    update: the app leaves out what is no text, cuts a line that is too
    long and drops lines after the fifth. The tool refuses to sign a
    version without lines in every language of the app, with more than
    five, or with a line the app would show otherwise than it is
    written. A line is at most 120 signs: three lines on a phone.
  - *These texts do not stand in `l10n.dart`,* against rule 7 of
    `AGENTS.md` as it was: the app that shows them is the version
    before, which cannot have them built in. They are written by
    version in `tool/whats_new.json`, and a test wants lines there for
    the version in the pubspec.
  - *A language without lines gets the English ones,* under the heading
    in its own language; with no English ones either, there is no list.
  - *Not done:* the list is not shown again after the update, and not
    when the version is taken with **Update to the latest**, which asks
    no question. The owner was told of the first and did not ask for it.
- **Owner's rule (2026-12-10): the app looks every two hours, and "once
  a day" holds for one version only.** "This update notification one
  time per day should only work for the same version. So if … there
  was a new version 1.5 … and users clicked … don't install it, and
  then on the same day we release version 1.6, there should be another
  notification about that right away when application detects that
  this new version appeared, so probably we want to check it once like
  every two hours or something." Until then the app looked once in
  twenty hours, so a version that came out an hour after a look was
  found the next day.
  - *Builder's call: the version is written down when the question
    goes up,* not when it is answered (`updateOffered` in the
    settings). So "once a day for the same version" also holds when
    nobody answers (the app is closed with the question open), when the
    download is cancelled, and when the update did not work: none of
    these brings the question back two hours later. Twenty hours and
    not twenty-four, as before: somebody who opens the app at about the
    same time every day is asked every day.
  - *Builder's call: **Update to the latest** counts as asked too.*
    Who started the update by hand and cancelled it is not asked about
    that version by the app later the same day.
  - *Builder's call: a computer's timer looks every half hour whether a
    check is due* (before: every hour), so that "every two hours" is not
    three.
  - *What it costs:* each running app now asks GitHub for the two small
    files up to twelve times a day in place of once. They are fetched
    like any download, not through GitHub's rate-limited interface.
    The README's words about what the app uses the internet for say
    "every two hours" now.
  - *Published the same day as version 1.5.0,* with the list of what
    is new, at the owner's word ("its on, publish it"). Unlike the
    versions before, the owner could not try the two new things on
    their devices first: a test version finds nothing newer to offer,
    so it has no question to show. They had the test version on three
    devices, pictures of the list, and the account of what the emulator
    showed of the two hours.
- **The check of the built-in key in the release scripts never worked
  until 2026-12-07.** `dart format` had put the key's value on a line
  of its own in `token.dart`; the scripts looked for it on the line of
  its name, found nothing, and compared the mark of nothing with a mark
  file that held the mark of nothing. Every build passed. The three
  versions published until then did carry the right key (their apps
  talk to each other). Found while the updater was built, which makes
  the check matter more: a wrong build would now reach everybody by
  itself. The scripts now read the key whatever lines it stands on and
  refuse a file they can read no key from, and
  `tool/release_key_mark.txt` holds the real mark. Tried on the Mac
  with the real key, with other keys and with files without one, and
  the Windows script on the laptop the same way, there with made-up
  keys in a folder of its own.

## Windows

- **Owner's rule (2026-12-01): the first Windows version is "window
  only".** No tray icon, no running hidden, no Windows notifications;
  files, folders, the question and received texts all inside the window.
  The Mac-like version can come after it. The design is in
  `docs/superpowers/specs/2026-12-01-windows-app-design.md`.
- **Owner's rule (2026-12-02): the Windows window has a Quit button, and
  a second start brings the first window forward.** The close button only
  minimises (closing would stop receiving), so without these there would
  be no way out but Task Manager, and a click on the Start menu entry
  would start a second copy that cannot be used.
- **Owner's rule (2026-12-02): on Windows, what arrives is shown in
  Explorer, unless the user turns that off.** The owner's first real send
  to the PC arrived with no sign of it, and the same photo was sent three
  times: this version has no notifications, and the one line in the window
  is easy to miss. So a new PC starts with "After saving: Show in
  Explorer". The Mac and the phone keep "just notify", they have
  notifications. A choice that was saved stays as it is.
- **Builder's calls for Windows (2026-12-02), each with its reason:**
  - *Arrived files are shown in one Explorer window, on top, and the
    keyboard is left to Windows.* A window that already shows the folder
    is used and the new files are selected in it; a new one is opened only
    when there is none. (Started as a program, Explorer opened one more
    window for every file.) The window is lifted over the others, because
    a window that opens behind them says as little as no window. It gets
    the keyboard only when Windows gives it: not while somebody types in
    another program, where a key meant for a letter would otherwise hit
    the selected files.
  - *What only Windows can do is C++ in the runner, not plugins.* A plugin
    for windows or a tray is linked into the Mac app too and could change
    how that hides and shows its window. The one new package,
    `file_selector_windows`, is named directly instead of through
    `file_selector`, so nothing is added to the Mac and Android builds.
  - *A name Windows cannot store is changed, not refused.* A refusal would
    reach the sender as "failed" with no way to say why, and nothing new
    may travel between devices.
  - *The first folder is `Downloads\File Syncer`*, not Documents: Windows
    can move Documents into OneDrive, and the app's promise is no cloud.
  - *Showing files is C++ in the runner too* (`reveal.cpp`). Only where
    that part does not answer is Explorer started as a program, and then
    the first file of several is selected: it can select one only.
  - *One copy per signed-in user*, not per computer: two people on one PC
    each have their own.
  - *Quit stops announcing before the program ends*, so the other devices
    stop offering a computer that is gone.
  - *Tests are judged on the Mac.* Several of them use Mac paths and Mac
    tools; on Windows the checks are: it builds, it runs, what is seen.

## iPhone and iPad

- **Owner's rule (2026-12-02): the app is also built for the owner's
  iPad, and for iPhone "as the same one".** The first version was put to
  the owner the same day: the phone's screens, receiving while the app is
  open, files into the Files app. The design is in
  `docs/superpowers/specs/2026-12-02-ios-app-design.md`.
- **Owner's fact (2026-12-02): the owner's Apple ID is a free one.** The
  app is therefore installed from this Mac for seven days at a time, and
  nothing can be published for iPhone or iPad.
- **Owner's rule (2026-12-02): no iPhone or iPad file among the
  downloads.** Offered: an unsigned file for sideloading tools, which
  would have been the only way for a stranger's iPhone to join the
  downloaded apps, but needs a computer, a weekly renewal, and could not
  be tried here. Declined. A real install link needs a paid Apple
  developer account.
- **What iOS sets, not a choice:** the app runs only while it is on the
  screen; it has one folder of its own; the first start asks about the
  local network; installing needs Apple's signature, so there is no
  download.
- **Builder's calls:**
  - *The same Flutter app with an iOS part*, not a second app in Swift:
    one set of screens, words and rules.
  - *Bundle id `dev.screensync.ios`,* frozen like the others once a real
    device has the app.
  - ***Send file* asks "Photos and videos" or "Files".** iOS has two
    separate pickers, and its document picker does not show the photo
    library, which is what a phone or tablet sends most. Cost: one more
    tap than on Android.
  - *A photo or video goes as the library has it now:* in its own format
    (HEIC stays HEIC), with the user's edits. Nothing is converted for
    the other device. Cost: a Windows PC without the HEIC add-on cannot
    open such a photo.
  - *Picked files are sent as copies* that the app deletes afterwards. On
    the device's own storage a copy takes no time and no room. Cost: a
    file that is only in iCloud is downloaded first, by iOS.
  - *A picked item that iOS cannot hand over is named, not dropped:* a
    sheet says how many could not be read and that they may be in iCloud.
    A photo that is only in iCloud cannot be fetched on a Wi-Fi without
    internet, which is exactly where this app is used.
  - *"Getting the files ready…" can be given up with Cancel and keeps the
    device awake:* a long video takes longer to come out of the library
    than the screen stays on, and a locked device stops the app.
  - *Only files can be picked in the Files app,* not documents that are
    really folders ("packages", such as `.rtfd`): one of those could not
    be sent as one file.
  - *The folder cannot be changed,* and **Save files to** opens the Files
    app instead of a chooser. Another folder would need iOS's
    security-scoped bookmarks; nobody asked.
  - *No notifications, and no switch for the background:* off the screen
    the app does not run. The settings say so in one sentence.
  - *The app asks iOS for its short extra time* when it leaves the screen
    during a transfer, so that a text or a photo sent just before still
    goes out. A long transfer does not survive leaving the app; the
    screen is kept on while one runs.
  - *On a tablet the pages are 720 wide, in the middle,* on Android
    tablets too. A phone held sideways keeps the full width the design
    has for it.
  - *The signing team is not in the project:* it is read from an
    untracked file, like the Android key, because the repository is
    public.
  - *iOS 15 or newer:* what Flutter's template sets; the pickers need 14.

## Process

- **Tests first** for all Dart code; native code is checked by real runs.
- **Small direct requests from the owner are built straight away,** without
  a design document, when the change can be stated fully in a few lines.
  Larger ones got a design and a plan first (`docs/superpowers/`).
- **Screenshots for `designs/` use sample names and a sample code,** taken
  on the emulator and on a second Mac copy with a temporary home folder.
- **Everything was built on the branch `first-version`** and merged to
  `main` on 2026-11-30.
- **Owner's rule (2026-11-30): the project is public on GitHub under the
  MIT licence,** and commits carry GitHub's private "noreply" address, not
  a personal one. The history was rewritten once, before the first push,
  to make that so. On 2026-12-10 the sample device name in the tests and
  in the first designs, which stood too near a real device's name, was
  replaced by a made-up one ("Jordan's MacBook Pro") at the owner's
  word. The commits before that still hold the old one: the history was
  not rewritten a second time, because the published versions hang on
  their tags.


## Approved mobile and desktop interface · 2026-12-11

The owner approved the [December 11 design handoff](../designs/README.md)
for Android, iPhone, iPad, macOS and Windows. Show nearby devices as checkboxes
on home. Each change applies immediately to the next send. Keep a selected
device visible if discovery misses it. A running batch keeps its captured
recipients. This supersedes the earlier dark destination card and the separate
device picker with **Done** for the next interface implementation.

Desktop home contains the send controls and Activity. Pairing, folders and
preferences live in Settings. Activity sits below the send controls in a
compact window or beside them when space allows. On phones, show the file
progress inside the receiving device’s row. **Hide** keeps the work running
and Activity reopens it. The [feature checklist](../designs/FEATURES.md)
links approved behavior to application owners and acceptance checks.

## Approved transfer design, as built · 2026-12-12

The [December 11 handoff](../designs/README.md) was built on the branch
`transfer-design` in thirteen steps (the colours and icons, the devices on
home, the computer's home and Settings, the pages of a send, Activity, the
pages of an arrival, the Mac's panels, the phone's Settings, the computer's
Settings, the window, the icons and the send buttons). The design is the
spec; where it and what the app did before disagreed, the design won, and
the calls below say where, and why. **No device has seen the result yet**:
`docs/open-items.md`, "The transfer design: built, nothing seen on a device".

### What the owner decided

- **One release, 2.0.** On 2026-12-11 the owner chose to send to several
  devices, this design and encryption out together as version 2.0.
  There is no separate 1.6.0. (Older entries that say 1.6.0 mean this
  release.) The plan's last step, new screens for the six-digit code, is
  **not built**: encryption replaces the code, and its screens take this
  design's look on the encryption branch. Where this branch still shows the
  code, it is the old look on purpose.
- **The Mac's question lists the files and the folder** they go to (the
  first four by name, size and kind, then "and 2 more"), as the design
  shows. This replaces the 2026-12-03 rule that it says only how many and
  how big. The owner answered on 2026-12-11: keep it.
- **The Serbian Quit button says "Izađi iz aplikacije File Syncer"**, to
  match the tray's "Izađi".

### What this supersedes

- **Ticks apply with Done** and **While a send runs, the actions and the
  destination are off** (2026-12-10): ticks apply at once and stay usable
  while a send runs.
- **No status for a saved text:** a text copied or saved is told in one
  line (below).
- **The Mac question says only count and size:** it lists the files.
- **The dark "Send to" card** and the separate list with **Done**:
  devices are rows on home, each with its own box.
- **Popups for sending and receiving:** each is a full page (below).

### Builder's calls

1. **Ticks apply at once and stay usable while a send runs.** A running
   send keeps the devices it was made with; the next send uses the new
   ticks. Reason: the design has no Done, and a batch must not change
   under the hand. **Send file** and **Send text** are off with no device
   ticked and while a send is in front; they are on while sends only wait,
   as waiting is not work in front of the user.
2. **A step is a full page.** On a phone every step is a page; on a
   computer it fills the window (on a Mac, under the native title bar).
   This holds for review, sending, receiving, the text composer, the
   incoming question (phone and Windows), a received text (phone), the
   update offer (phone), the iPhone's file sources and its preparing page.
   Boxes stay for the name (computer), the update offer (computer), a
   received text (Windows) and the code boxes. The Mac keeps its native
   question and text panels. Reason: the design's screens. *(With
   encryption the code is gone: on a computer the boxes of joining and of
   Add a device, with their questions, take the code boxes' place; on a
   phone they are pages.)*
3. **One route carries a send from review to its end,** so the list turns
   into the send in place. The 0.6 s `Steady` guard against a tap that
   lands as the page changes is unchanged. Reason: a second tap at the
   moment Send turns into progress must not stop the send.
4. **Sizes and times keep the app's own rules** (one decimal, GB from 1000
   MB; "about N min left", "less than a minute left"), not the prototype's
   "42 MB" and "~7s left". Reason: they are the words the owner knows.
5. **"Not found" still says what to check:** a page or card about a device
   that was not found carries the VPN or network advice, for one device or
   several. Reason: it is the one thing that helps a user at that moment.
6. **Problems stand above the Activity card** and are never hidden by a
   transfer. On a computer the notifications hint stands there
   too; a phone shows it in its settings only, as before.
7. **A text copied or saved is told in one line** ("Text copied", "Text
   saved to ..."), above the card on a phone and in its place on a
   computer. It shows only while nothing runs, and only while it is the
   newest result: a newer send or arrival hides it. This replaces the
   2026-12-01 call "no status for a saved text". Reason: the user pressed
   a button and should be told it worked.
8. **The Mac's question panel lists the files and the destination.** See
   the owner's answer above.
9. **An approval wait shows no countdown.** The sender does not know when
   the question appeared on the other device. Device waits show their time
   left.
10. **The wait hint names the device** ("Open File Syncer on iPad.") where
    the design says "this device". Reason: with several devices it would
    be ambiguous.
11. **Two listed devices of one name each show "ID ending XXXX"** (the last
    four characters of the id, upper-case), so they can be told apart.
12. **On a wide transfer page the files pane always shows the selected
    device's files.**
13. **The computer's bar is a Flutter bar 44 high** with the mark and
    "File Syncer", on home and Settings only. On a Mac the native title
    text is hidden and the title bar takes the bar's colour, so both read
    as one bar. Windows keeps its native title, and its bar holds only
    **Settings**, on home only.
14. **Android's notifications stay as they are.** The design's extra
    **Open** button only repeats the tap on the notification, so it is not
    added.
15. **Existing words stay where the meaning is the same** ("Ready to send
    and receive.", "Choose a device to start sending.", "Searching your
    Wi-Fi...", "Type or paste text..."). *(Two of them took the design's
    own words on 2026-12-12, after the pass on the emulator and the
    simulator: "Choose a recipient to start sending." and, on the iPhone's
    preparing sheet, "Getting your selection ready…".)*

### What a user sees that changed on the way

- **A problem shows above the card** (Task 7), as in call 6.
- **"No transfers yet"** stands in the computer's Activity when nothing
  has happened.
- **A send in front hides the arrival card.** Activity shows one card, in
  this order: a send on the wire, files arriving, sends that wait, then
  the newest of the last send, the last line without a send, and the last
  arrival. A send and an arrival at the same moment: the card is the
  send's; its **Stop** stops only the send. The arrival's own page, and
  its Stop, come back when the send ends (`docs/open-items.md`).
- **The phone's update row** carries the installed version as its label
  and "Check for updates" as its value, not the older "Update to the
  latest" with the download sign. *Controller's call (Task 10 ruling,
  item 4).* The design's Updates section (`settings.js:31`) has a "Check
  for updates" row and a "Check automatically" switch, and no version
  line. The phone keeps the installed version as the row's label, a
  deliberate difference from the design. Reason: the owner tests builds
  by their version number, and Settings is where a phone shows which
  version is installed.
- **Quit is no longer the last row.** On Windows it is a card in General
  and only there: a Mac has none.
- **The computer's Send file and Send text wrap their words,** with no
  line limit, so the Russian and Serbian words show whole at any size. The
  cards grow taller instead. The design draws them so.

### The computer's window (Task 12)

- **No line under the Mac title bar.** The bar and the title bar read as
  one.
- **The minimum 420 x 540 is the content size,** not the window's: on a Mac
  the title bar (about 28 high) comes on top, on Windows the frame.
  Start is 810 x 620 of content.
- **Command-comma with Settings already open keeps the section** the user
  was in.
- **Nothing opens before the code is chosen,** so the first-start page
  cannot be left by the keyboard. *(With encryption: before the computer
  has its key.)*
- **While a page or box is in front, the menu's Settings... and the
  shortcut do nothing.** Reason: the page may hold a send or an unsent
  text, and it keeps the keyboard. (The Mac menu item is not greyed.)

### Smaller calls

- **The icons come from three masters** by one script,
  `tool/make_icons.sh`. Running it again rewrites the committed icons with
  small differences from resampling (same drawing, crisper small sizes).
  The committed icons stay until the owner has seen both side by side.
- **A hidden arrival cannot be reopened from home while a send is on the
  wire.** This is the design's own order (call 7 above and the list in "What
  a user sees"); nothing else was built to get around it.

## Fixes after the pass on the emulator and the simulator (2026-12-12)

The combined 2.0 build ran on the Android emulator, the iOS simulator and
a hidden copy of the Mac app; these are the calls made in fixing what
that pass found.

- **Builder's call: a phone with a problem does not also say it is
  ready.** Under "Port 8765 is in use…" and the other problems the foot
  of home shows the problem alone; "Choose a recipient to start
  sending." still shows while nothing is ticked, as it is about sending,
  which works. The computer's Activity never had a ready line.
- **Builder's call: the Activity card's heading is its button; the line
  under it is read after it.** Android's bridge reads a node's value
  before its label, so the line can no longer be the value. The heading
  is the one live part (a new state is announced, the minutes left are
  not); the line is a node of its own. The tap of the whole top row
  comes from a layer under its words that screen readers do not see: an
  InkWell around the row makes a focusable node of its own, which
  Android would read, line and all, before the heading.
- **Builder's call: a new key empties the list's found states and looks
  again at once.** On the first key, on joining and on Start over: what
  was found with no key or with the old one is not shown as found, and a
  search with the new key starts (one under way starts again). The
  ticks stay. *(Superseded on 2026-12-14 for a device that had a key:
  joining and Start over untick every device; "Known devices and last
  seen".)* "Not found in last search" shows only once a search with
  this key has ended; until then the row has no note, and the list shows
  that it is searching. The search after the first start is no longer
  made by the first screens only when nothing was chosen. A key that
  changes while a search writes what it found, too late to cut it, has
  another search follow at once (`search()` looks again when it ends
  with another key than the one it searched with). And a key that goes
  back because it could not be saved counts as new too: no row says
  "not found" until a search with it has ended.
- **Builder's call: a device known to have version 1 is never sent to
  nor waited for.** With only such devices ticked, Send file and Send
  text are off and home says "Choose a recipient to start sending."; a
  send to several ends at once for such a device, with "update File
  Syncer there" on its row and on the Activity card, and goes to the
  others. A device that is not found at all is waited for as before. A
  text sent to such a device and another one comes back into the box, as
  any text that did not reach every device it was sent to.
- **Builder's call: Save leads straight to "Receiving files".** With
  Ask me first, Save opens the page of the arrival at once, every file
  waiting, and the question stays under it until that page has come in
  over it: home never shows between them. Stop receiving works on that
  page before the first file has come, and the page then says it was
  stopped. The Activity card on home offers it from Save as well, so the
  page put away with Hide leaves it in reach, and an automatic update
  waits from Save as it waits for files that arrive.
- **Builder's call: a device that cannot receive still says "Choose a
  recipient to start sending."** under its problem when nothing is
  ticked: it can still send. Only "Ready to send and receive." goes
  while there is a problem (a test holds it).
- **Builder's call: Start over says what it did,** "New key made. Add
  your other devices again.", where a look for updates says what it
  found: on a computer a line with the check sign under the card of
  this computer (the same part as the line under Updates); on a phone
  in the row of Start over itself, under its name, as the row of the
  version says it. It is announced, and stays while the settings are
  open. Start over given up says nothing.
- **Builder's call: a word is never cut in two; where it would not fit,
  the layout gives it room, never shorter words.** With very large text
  a line used to end inside a word ("Останови|ть отправку" on a 411 ×
  914 phone in Russian at text ×2). Now the words are measured as they
  are drawn, and where the longest would not fit, what holds them
  changes: the buttons at the foot of the sending and arrival pages
  stand one under the other, each as wide as the page; a device's or a
  file's state goes under its name; the small words at the end of a
  section's heading go under it; Send file and Send text on a phone
  stand one under the other; a phone's settings row puts its switch or
  sign under its words; a problem's sign stands above its words, and
  then its sides narrow from 10 to what the longest word needs
  ("Конфиденциальность" at text ×2 on a 320 wide iPhone); the
  computer's settings put their sections one under the other, and their
  sidebar gives way to the tabs. Names (of devices, files, folders) may
  still break anywhere: they may have no space at all. What the computer
  still cuts is in `docs/open-items.md`.

## The tutorial film, and results that leave (2026-12-13)

- **The film lives inside the app** (the owner: "The video lives inside
  our app"): it plays with no internet, as the app promises. It was
  exported smaller for that (three films, 11.7 MB), and the owner
  agreed to the size "if it will look the same".
- **It never starts by itself and starts with the sound off** (the
  owner's wish; the sound is only music). The sound button's choice
  holds until the app is closed. On a phone the page turns to
  landscape and puts the screen back when it closes.
- **Played with `video_player`** and `video_player_win`: each system's
  own decoder. A player that brings its own decoder would add about
  25 MB to every app.
- **No mention of a film after an update yet.** The owner: later, when
  there are films about single features. The update question is shown
  by the old app, which cannot hold the new film.
- **A result of receiving that went well leaves the main screen after
  3 seconds** (the owner: an old "file saved" still stood there after a
  later text). Results that ended before it do not come back in its
  place. A receiving that failed stays: the builder's call, so that it
  cannot be missed.
- **Pull down to search again on the phone, and Search again always
  under the devices** (the owner's wish).
- **Closing Add a device searches again by itself** (the owner: the
  device just added "is not showing anywhere"). A search that was under
  way is followed by one more, since it may have looked too early.
- **Chapter titles come from the film's manifest**
  (`app/assets/tutorial/manifest.json`), in the three languages: one
  more kind of text outside `l10n.dart`, since they belong to the film.


## Check connection (2026-12-13)

The design is `docs/superpowers/specs/2026-12-13-check-connection-design.md`.
What the building of it decided:

- **A device without a key is no longer silent.** It announces itself
  with `setup=0` in place of the circle's tag, and answers `GET /who`
  with `"setup": false`, so that another device can say "not set up
  yet". It shows a certificate made from a key it throws away, and
  everything but that question is a 404: it takes no request, no file
  and no adding. Devices of 2.0.0 pass it by: their list wants their own
  circle's tag (or a version 1 code tag), their joining list wants
  `join=1`, and their asking refuses the certificate. Nothing else that
  travels between devices changed.
- **The page has its own, read-only hearing** (`census.dart`): every
  File Syncer, whatever its key, by its announcement or by its answer
  when each address is asked. "Yours" there is what the device says of
  itself (the public tag), which is enough to read and never enough to
  send: the list of devices to send to still lists only what proved
  that it holds the key, and nothing of the census feeds it.
- **Heard means announced or answered, either.** So two devices that
  reach each other at all hear each other on a network that drops
  announcements, and both draw the same pictures. Each counts itself by
  its own id without hearing itself. A device of version 1 has no
  answer to give over TLS: it is heard only by its announcement.
- **The pictures**: the ids of everyone heard and one's own, each once,
  sorted, joined by a line break, SHA-256; the first three bytes, each
  modulo 12, pick out of twelve fruits (all of them emoji that Android
  7, Windows 10 and every Apple system have). Only ids go in, which
  anyone on the network hears: nothing of the key.
- **"Still listening"** until nobody new came for 3 seconds
  (`kCheckSettles`), 15 seconds at most (`kCheckWaitsAtMost`); the
  answer buttons wait for that.
- **The VPN is certain only on Android**, where a tunnel interface with
  an address exists only while a VPN is on; no permission and no Kotlin
  was added for it. On iPhone, iPad and Mac (a `utun`, `ipsec` or `ppp`
  interface that carries an IPv4 address) and on Windows (an adapter
  whose name says VPN, WireGuard, OpenVPN, TAP and the like) it is a
  guess, and there "The VPN is off: continue" lets the user go on.
- **The report is in English whatever the app's language**: it is read
  by those who make the app. First a summary of "name: value" lines to
  read in ten seconds, then who was heard and how, the saved devices
  that were not heard ("name — not heard"), then the events of the last
  hour, oldest first, 200 at most ("N older events left out").
- **Nothing secret can reach the report, two ways.** The event log
  (`events.dart`) has one method for each kind of event, which takes
  names, addresses, counts and fixed words: there is no way to hand it
  a file name, a text, the digits or the key. And every line of the
  report goes through `EventLog.scrub`, which strikes out 24 or more
  letters and digits in a row and anything that looks like six digits,
  because a device may be named anything. The price: a device name of
  that shape shows as `[hidden]`.

## One name for joining: "Join other devices" (2026-12-13)

(The names of this section were replaced on 2026-12-14: see "Tide: first
start, pairing and settings" at the end. The button is **Join my
devices** now.)

Up to 2.1.0 the same action had two names: **Add to my devices** on the
first start and **Join other devices** in the settings of a device that
was already set up. The page of **Add a device** told the user to choose
the first, which a device that is set up does not show; the owner met
this and called it a bug. Now both places say **Join other devices**
(`addToMine` and `joinOther` hold the same words), the page with the
digits names that one button and says where it is found, and its
countdown reads "These digits work for 4:52". The tutorial film still
shows the old name on the first start.

## Big files go one by one (2026-12-13)

The owner's rule, after a send of eight videos of about 1.7 GB each
from a phone to a laptop ended with "Connection lost" at about a sixth:
a file over 200 MB goes alone, also to a device that takes three at
once. The files before it finish first and those after it wait; small
files still go three at a time. The sender decides this, so nothing
changes in what travels.

The same day the speed stopped vanishing: a pause between two counts
restarts the reckoning only when it is longer than the five seconds the
speed is taken over (before: two seconds). A shorter pause counts as
slowness. A transfer that came in bursts showed its speed for a second
and took it away again.

## A file that broke off is sent again (2026-12-13)

The owner's call, for the same release as "big files go one by one".
When a file's connection breaks off (nothing moves for ten seconds, or
the connection is cut), the sender asks every second, for up to 40
seconds, how the request stands on the other device. While it is
"accepted" the file goes again from its start, up to three times; when
the request is over there, or the time is up, the send ends with
"connection lost" as before. The receiver keeps an accepted request
open for 30 seconds after a file broke off (ten without that), and
gives the file its row in the list back. A receiver of 2.1.1 or older
keeps it for ten seconds only: a file is sent again to it when the
network is back within that time. Nothing new travels. Not built:
going on where the file stopped.

## Folders are sent as folders (2026-12-13)

The owner's wish: choose a whole folder on the phone, on Windows or on
the Mac, and have it appear "in the same form" on the other device.

- **Only files travel, each with the folder it lies in.** The sender
  lists the folder's files (`filesUnder` in `shell.dart`) and sends them
  as any files; each upload carries the new header `x-folder` with the
  folder from the sent folder's own name down (`Trip/day 1`, written as
  one URL component). A receiver of 2.1.1 or older does not know the
  header and saves the files beside each other: nothing breaks, the
  folders are lost. So all devices should have 2.1.2 for this.
- *(Since 2026-12-14 this holds only for a sender that did not check
  for duplicates: see "Checking for duplicates before sending".)*
  **The folder gets a name nothing has yet, once for the whole
  request.** With a `Trip` already in the receiving folder the new one
  is `Trip (2)`: rule 8, nothing that is there is added to or replaced.
- **A folder that could leave the receiving folder is not taken:** a
  part that is empty, hidden, `.` or `..`, or holds a separator, or more
  than 24 parts. The file is then saved beside the others.
- **Left behind by the sender:** hidden files and folders (no device
  saves hidden files), links, what cannot be read, and folders with no
  file in them.
- **Where it is chosen.** The Mac's chooser takes files and folders at
  once. Windows and Android choose them in different dialogs, so **Send
  file** first asks "What do you want to send?": Files, or A folder. On
  Android the folder must have a path the app can read (not a cloud
  folder). Not from an iPhone or iPad yet.
- **Showing what arrived** shows the folder, not each file in it.

## Windows: an icon next to the clock, and the installer asks (2026-12-13)

The owner's report after installing on another Windows PC: the window
"cannot be closed", it is always on the taskbar; the installer has no
Serbian, no choice of folder, no desktop icon. This ends "window only"
(2026-12-01) in one point:

- **The close button hides the window.** Its taskbar button goes; an
  icon stays in the notification area. A click opens the window, the
  right button gives **Open File Syncer** and **Quit**, in the app's
  language (the Dart side says the words over the channel: `tray`).
  Started at login (`--minimized`) the app shows the icon only. If the
  icon could not be made, closing minimises as before. C++ in the
  runner, no plugin, as the other Windows parts.
- **The installer:** Serbian (Inno Setup ships none; its unofficial
  translation is `tool/windows/SerbianLatin.isl`), the folder page on a
  first install (`DisableDirPage=auto`: over an installed copy it goes
  where the app is), and a ticked **desktop icon** box. The app updating
  itself never adds the desktop icon.

## An update is always to the newest version, with the lines of every skipped one

Asked for by the owner on 2026-12-14: after an update there was at once
another one to wait for, and the lines of a skipped version were never
shown.

- **Yes asks again.** The question can stand there for hours. When the
  user says yes, the app asks once more for the newest version and takes
  that one (`Updater.accept`); with no answer it takes the offered one.
  The button of the settings asked a moment before and does not ask
  twice.
- **The app that starts after an update looks at once.** Before the file
  is handed to the system (and before a Mac opens the download page) the
  time of the last look is forgotten, so the two hours between looks do
  not count for the new app's first start.
- **The file of a release brings the lines of the versions before it**
  (`earlier` in `update.json`, the newest first, at most ten; the tool
  takes them from `tool/whats_new.json`). The app shows those later than
  its own version, each under its number, by the version's name and not
  its inner number: a test build named like a release has that
  release's lines already. An older app does not read `earlier` and
  shows the newest version's lines only, as before.
- Not changed: by itself the app looks at most every two hours, and a
  phone only when it is opened. A version that comes out right after an
  update is found at the next look.

## Tide: the look (2026-12-14)

*The colours, the dark theme and the action cards of this section were
replaced the same day by "V03 Soft Colors: colours, themes and the four
cards", at the end of this file. The shapes, the buttons and the bars
stand.*

The owner approved the design "Tide" on 2026-12-14 (`designs/latest/`:
`FEATURES.md`, `styles.json`, the prototype's CSS and the pictures in
`boards/`). The app is rebuilt to it in steps. The first step is the
shared look only; the screens keep their structure until their own step.

- **The colours come from the design.** `Palette.light` in
  `app/lib/src/design.dart` holds the values of `styles.json` and the
  prototype's CSS: the page `#F6FAFD`, ink `#142C46`, the blue accent
  `#1166BD`, the card for files `#DAEAFF` with `#1454B6`, the card for
  text `#E8EBFF` with `#4D55AE`, what is received `#5159AF` (what is sent
  is the accent), the green, amber and red, and the soft fills of the
  tiles and buttons. One value differs: `goodSoft` is `#E9F9F2`, a little
  lighter than the design's green tile (`#DFF7EC`, kept as `goodTile`
  with its own darker words), because the design's green `#008060` on
  that tile has a contrast of 4.4 and the tests ask 4.5 of every text.
- **A phone and a computer have the same colours.** The four old names
  (`mobileLight`, `desktopDark`, ...) stay as names for the two palettes.
- **The dark theme is derived, not designed.** The design has no dark
  theme, and the owner decided that the app keeps following the system's
  dark setting. `Palette.dark` was made by the builder in the same blue:
  a deep navy page, lighter navy cards, light ink, a lighter blue accent
  with dark words on it, dark tinted cards for files and text. Every pair
  of text and ground passes the same contrast tests as the light one
  (`app/test/design_test.dart`). The owner has not seen it
  (`docs/open-items.md`).
- **Shapes have names.** `Tide` in `design.dart`: a card 20, a device's
  tile 18, an action card 24 (19 in a computer's narrow window), a button
  14, the square button of a top bar 15 (12 on a computer), and the
  card's shadow. The shared parts use the names and not numbers.
- **Buttons have no frames.** The main one is solid blue with white
  words; another one is ink on soft grey (`base` and `quiet` look the
  same); one that stops something is red on soft pink (`stop` and
  `danger` look the same); a link is blue words alone. A transfer page's
  `quiet` button stays a link.
- **The app's icon stands next to the name in every top bar, on Windows
  too.** Until now the bar of a Windows window held the buttons alone,
  because Windows shows the name in its title. The design draws the same
  bar on every system. Where a Windows window has no bar (the first
  start, Settings) it still has none: that is for the steps that rebuild
  those screens. The icon is painted in code from
  `designs/latest/assets/app-icon.svg` (`AppIcon`), without the faint
  lines in its background; the one-colour line mark (`BrandMark`) stays
  for a device in a row.
- **The buttons of a top bar are white rounded squares** with a hairline
  and the card's shadow (`BarButton`): help, the gear, the way back. On a
  computer the gear has the word "Settings" beside it. The line under a
  phone's top bar is gone; a computer's bar keeps it and is 53 high.
- **A computer's buttons keep their old size for now.** The design's are
  42 high in 15. With the design's sizes for the buttons, the bar and the
  cards all at once, the old screens failed the tests of text ×2 in
  Russian and Serbian in a 420 × 540 window. The bar's part of that was
  found and mended; the buttons were put back (32 high in 12.5, rounded
  10, since 14 would make a pill) and the design's size was not tried
  again alone. The screens' own steps set it. A phone's buttons are the
  design's: 48 high, rounded 14, in 15.
- **The two action cards have a picture above the words and no arrow**
  (`SendArt` in `art.dart`, from the prototype's `art.js`). Their words
  and their sizes are still the old ones: the step that rebuilds home
  makes them the design's squares and renames them.
- **Two symbols are not from the design's sheet**: the keypad (ten dots)
  and the arrows up and down (the design's side arrows, turned). The
  sheet has none.

## The local database (2026-12-14)

The owner decided on 2026-12-14 that the app gets a local SQLite
database now. Home in the design "Tide" shows every device of the user's,
also the ones that are not around, with when each was last seen; that
needs a place for a time per device. A later step adds a history of what
was sent and received, which is too much for the settings file (written
whole at every save). One database for both, started with the smaller
need.

- **Plain SQLite**, through the packages `sqlite3` and
  `sqlite3_flutter_libs`: SQL written by hand in one class
  (`LocalStore`), no generated code, no ORM. The package versions are
  the last line that brings its own library for every system the usual
  way (`sqlite3` 2.x); the line after it builds the library with a
  newer mechanism of Dart and was not tried.
- **One file, `local.db`, beside the settings file** on every system.
  On an iPhone or iPad that is the app's `Library/Application Support`,
  not `Documents`: the Files app does not show it among the received
  files.
- **What goes in:** what the app has learned and could learn again.
  Today the known devices: the circle's public tag, a device's id and
  name, when it was last seen and first written down.
- **What never goes in:** the key, the six digits, a version 1 code,
  the token, anything of a file's or a text's contents. The settings
  file stays the one place of the key, with its own protection. The
  database is an ordinary file of the user's and is not made readable
  by the user alone.
- **The circle is named by its tag** (`CircleKey.tag`), which every
  device of the circle announces on the Wi-Fi anyway and which is made
  from the key one way (HKDF). The key cannot be had from it.
- **The schema has a number** (`PRAGMA user_version`) and one step
  function per number. A step is not changed after it was published.
- **A database that cannot be used never stops the app.** A file that
  is damaged, is no database, or was written by a later version is
  renamed to `local.db.damaged-<time>` beside it, never deleted, and a
  new one is started; the log gets one line, without a path. When no
  database can be made at all, or one stops working while the app
  runs, the app goes on with what it holds in memory: the known
  devices then last until it is closed. Sending and receiving do not
  wait for the database and do not depend on it.
- **Builder's call: a file of a later version is moved aside like a
  damaged one.** Somebody who installs an older app over a newer one
  starts with an empty database; the newer file stays in the folder
  under its new name, and nothing brings it back by itself.
- **Builder's call: the damaged files are never cleaned up.** Each is a
  few kilobytes today. When the history is added this needs another
  look.

## Known devices and last seen (2026-12-14)

- **A device is written down only on verified contact**: a search found
  it and it proved the key; a send reached it; its files were saved
  here or its text arrived. Each of these sets its "last seen" to that
  moment and takes the name it has now.
- **Not finding a device changes nothing.** The time does not move and
  the device is not removed: it is listed as offline.
- **Devices of version 1, devices that are not set up and devices of
  other people are never written down.** The first cannot prove
  anything; the others never get as far as the list.
- **Builder's call: a request that was declined, or that saved
  nothing, does not count** as an arrival. The device will be seen by
  the next search anyway.
- **The app never ticks a device by itself.** Until now a device that
  was found alone, before any choice was made, was ticked. The design's
  rule is that a new discovery starts unticked. `targetsChosen` is gone
  from the settings; the file always holds the list `targets`, which an
  older version reads as before.
- **An offline device can be ticked.** What is sent then waits for it
  for up to ten minutes, as it always did for a ticked device that was
  not found.
- **Online first, then offline**, each in the order the rows were first
  listed in. A row therefore moves when its device comes or goes.
- **Changing the circle clears what belonged to the old one**: joining
  other devices or Start over on a device that had a key unticks every
  device and drops the known devices. The chosen devices are cleared in
  the same save as the new key, so a key that cannot be saved leaves
  both as they were. A first key (also on a device that came from
  version 1 with ticks) keeps the ticks. Saved files are not touched.
- **Builder's call: a ticked device that comes back under a new id**
  (the old rule: the same name, found alone, while the ticked one is
  not) has its old id forgotten, so that it does not stay in the list
  as an offline twin. An unticked device that was installed again does
  leave such a twin: nothing tells the app that the two are one
  (`docs/open-items.md`).
- **Builder's call: the time kept is this device's own clock**, in UTC.
  A clock that was set back makes a time in the future; that is worded
  as "just now" (`seenAgo`).
- **Builder's call: "last seen" in buckets**: under a minute is just
  now; then whole minutes up to an hour, whole hours up to a day, whole
  days up to a week, then the date. The words are the next step's.

## Tide: Home (2026-12-14)

Home is rebuilt to the design "Tide" on a phone and on a computer
(`designs/latest/`). What the design fixes is built as drawn; these are
the owner's decisions and the builder's calls where it says nothing.

### What the owner decided

- **Activity is gone from home.** No card at the foot of a phone, no
  column on a computer, no line about a received text. What runs or
  needs a look is a panel above the devices; what went well leaves
  nothing.
- **A problem of the device is an amber strip above everything** (owner
  agreed 2026-12-14), one at a time: `AppController.problem`, or on a
  computer the notifications hint when there is no problem.
- **Four cards replace the design's two cards and its chooser sheet**
  (the owner's word of 2026-12-14; a design for them is to follow):
  **Files**, **Folder**, **Media** and **Text** under the heading "What
  to send". The design "Tide" draws two, "Files & folders" and "Text",
  and a sheet that asks what to pick; the app's own question "What do
  you want to send? Files / A folder" (Windows, Android) and an
  iPhone's "Photos and videos / Files" are gone with it. Each card
  opens its chooser at once. Which a system has: Android all four; an
  iPhone and iPad Files, Media, Text; Windows and a Mac Files, Folder,
  Text. The sentences that quoted "Send text" say "Text" now. The
  button inside the text box still reads "Send text".
- **An offline device can be ticked**, and the note "Wait up to 10 min
  for offline devices." says what that means.

### Builder's calls

- **How the cards are laid out, until the design comes**: four stand
  two by two, each lower than it is wide (86 high on a phone) so that
  the devices keep their room, with a smaller picture; three stand in
  one row as squares, on a phone, in a computer's pane and in its small
  window. Where a word would not fit at the text size in use, fewer
  stand in a row: two (three cards then stand two and one, the third as
  wide as both), then one. Files and Folder have the colours of the
  design's file card, Media and Text those of its text card: two of
  each, and Media stands with Text as what is looked at rather than
  filed. The picture of Media, a photo with a play mark, is the
  builder's drawing in the style of the other three. The labels are a
  size smaller than the design's two cards had (16 for 17 on a phone,
  18 for 20 in a wide window).
- **A Mac's Folder card uses the chooser of the receiving folder**, with
  the words of a send, opening where the system last was. The Mac's
  file chooser keeps taking folders as well.
- **Google Play services are not asked to install their photo picker.**
  The documented manifest entry that makes them fetch it was left out:
  the app asks the internet for nothing but its own updates. A phone
  before Android 11 uses that picker only when it is already there.
- **Which panels, and in what order**: a line with no send behind it;
  the send on the wire; files arriving; a send with something unsent;
  an arrival that broke off; the sends that wait; files that were saved
  (for the three seconds a result stays). Two are drawn, **View all N
  transfers** opens the third: with a send, an arrival and a wait at
  once nothing else would say that the third exists.
- **"Unsent" stays until it was looked at**: until the page of that send
  was opened and closed. A newer send with something unsent takes the
  place of an older one that was never opened. For a text, which has no
  page, the panel reads "Text not sent · Open draft", opens the box with
  the text, and is gone with that.
- **An arrival that broke off stays the same way**, until its page was
  opened and closed. The design draws nothing for it; before, the card
  stayed until something newer happened.
- **A line with no send behind it** ("Choose a recipient to start
  sending.", "Text is too long…", "Something went wrong…") is an amber
  panel that a tap puts away, and the next send too. The design has no
  place for such a line.
- **A text that waits has no page.** A tap on its waiting panel asks
  "Stop waiting?" and gives the wait up on a yes. Files that wait open
  their page, where Stop is.
- **Stop is no longer on home.** The design's panels have no button;
  Stop sending, Stop receiving and stopping what waits are on the page a
  panel opens.
- **No longer said on home**: the VPN note under a waiting card (the
  page of the send and **Check connection** say it), "Delivered — X"
  while a send to several goes on (the meta says "1 more device"), the
  files of the last send on a wide computer window, "Text copied" and
  "Text saved to …". Their strings are removed. `AppController` still
  keeps what was done with the last text (`textReceipt`); nothing reads
  it.
- **The phone does not show the notifications hint** (as before: it is
  in its settings); a computer does, in the strip, when there is no
  problem. Before, a computer showed both at once.
- **The strip has no button.** The old red note had none either; what to
  do is in its words.
- **With no devices, Check connection stands beside Search again.** The
  design's empty card has only **Add a device**; the task asked to keep
  Check connection reachable where there is room.
- **Select all is hidden with one device**, and the pill "N selected"
  with none ticked.
- **Columns give way to words.** Three columns on a phone (two on a
  computer) become fewer when a name or a label would be cut at the
  text size in use; the tiles grow as high as their words need. Names
  wrap to two lines before they end in "…".
- **The grid does not snap.** It scrolls freely inside its own area;
  "1–9 of 12" names the rows that are whole in view and jumps a set at a
  time, then back to the top.
- **The dots of "Searching" stand still with reduced motion**, and only
  a search the user asked for shows them.
- **A computer's widths**: under 760 one column with the cards at the
  foot and no "What to send" heading; from 760 two panes with the
  hairline; from 1100 the roomier sizes; the page is at most 1100 wide
  (before: 1300). The design draws 420, 810 and 1190; the thresholds
  between them are the builder's.
- **A phone held sideways** (at least 620 wide and under 520 high) puts
  the cards beside the devices. An iPad keeps the phone's column, 720
  wide in the middle. The design draws neither.
- **Colours the design does not give**: an offline device's dot and an
  empty tick are the muted colour mixed with the card's; the dark
  theme's tiles and panels follow `Palette.dark`, which the builder
  derived.

## Tide: review, text, question, received text (2026-12-14)

The four pages around a transfer are rebuilt to the design "Tide"
(`designs/latest/`, sections `files`, `text`, `receive-files`,
`receive-text`): one frame for all of them (`TidePage`: the white button
that goes back and "File Syncer", a large title, a column at most 610
wide, a foot that stays with the buttons).

### What the owner decided

- **On the Mac the question and a received text are inside the window**
  (2026-12-14). The Mac no longer has floating panels of its own for
  them: it shows the same pages as Windows, and brings its window
  forward when one arrives. One look on every system, and one piece of
  code in place of a second one in Swift.
- **Paste reads the clipboard only when it is pressed.** The app never
  looks at the clipboard at any other moment: not when the page opens,
  not while typing. What it reads is plain text; it goes in at the caret
  or over what is selected, and Send stays a press of its own.
- **Copy and Save as file leave a received text open.** They act only
  when pressed, a line says what happened ("Copied", "Saved as" and the
  file's real name) or what went wrong, and the text is still there.
- **With the last file left out the review stays.** It says "Nothing
  selected", Send is off, and **Choose more files** opens the chooser
  the files came from (files, a folder, or photos and videos).
- **No chooser of our own between Files and Folder.** Home's cards open
  the system's choosers directly; the design's sheet "Files / A folder"
  and its sample file browser are not built.

### Builder's calls

- **"Send" for one device, "Send to N devices" for several**, as the
  design's own script writes it (`views.js`); the name of the one device
  stands in the **To** bar right above.
- **One folder gets a head, several get none.** When every file that
  lies in a folder comes from the same chosen folder, that folder stands
  over the list ("Trip", "Folder", or "Folder and separate files" when
  files from outside it go too) and each file says only what comes after
  it ("Day 1 · 18.0 MB"). With several folders chosen at once (a Mac
  can) there is no head and each file says its whole folder.
- **The names in the To bar are cut after two lines**; pointing at the
  bar shows all of them and a screen reader hears all of them. The
  design lets the bar scroll instead.
- **The pictures of files are drawn, never read from the file**: the
  design's coast for an image, the same at dusk with a play sign for a
  video, a pink page that says PDF, a grey page for the rest.
- **The question lists six files on a phone**, and in a computer's
  window as many as its height has room for (four to twelve), then "and
  N more". The count covers files the sender did not list at all.
- **Buttons side by side only while their words fit.** On a phone Cancel
  is narrower than Send (0.65 to 1, as drawn); where a word of either
  would be cut, they stand one under the other, the main one on top.
  The same for Copy and Save as file.
- **The main button that is off is grey**, not faded, as drawn; the
  grey is the palette's soft fill, not a slot of its own.
- **Copy on Android's notification still closes the text's page**: the
  user is in another app and nobody is looking at it. When that copy
  fails the page stays.
- **Closing a text after Copy or Save keeps what home says of it**; a
  text closed with neither clears it, as before.
- **A text over the size limit says so on the page** in its own words
  ("Shorten it to send"); the sentence that named the **Text** card is
  kept for a send that fails later.
- **On the Mac the question now takes the keyboard's window.** The old
  panel never took it, so that a key typed into another app could not
  answer; the page has no button that Escape or Back presses, its two
  buttons wait 0.6 s before they act, and nothing on it has the focus
  when it opens. Whether Space or Return can still reach a button there
  was not tried on a Mac (`docs/open-items.md`).

### Left for a later step

- The note that an older receiver loses the folders, and the folder
  tree in the question: both need an addition to what travels.
- The line "We'll wait up to 10 minutes for offline devices" on the
  review and the composer.
- The progress and result of a send and of an arrival, which keep the
  earlier look until their own step.

## Tide: first start, pairing and settings (2026-12-14)

The fifth step of the design "Tide" (`designs/latest/`): the first
screen, the pages that add and join devices, the settings, and Check
connection.

### One name for each action

Every action has one name, in every language, wherever it stands: on a
button, as a page's title, in a sentence that sends the user to it. The
names of 2.1.x are gone, and a test fails when a text says one again
(`l10n_test.dart`, "no text in any language still says an old name").

| Before | Now |
|---|---|
| This is my first device | **Set up my first device** |
| Join other devices (button: Join) | **Join my devices** (button: **Join devices**) |
| Add a device | **Add another device** |
| Start over with a new key, Start over, the row "Key" | **Reset encryption** |
| Device name with Change | **Rename** |
| "This Mac", "This PC", "This phone" as a section | **Setup** (the line of the device still says "This Mac") |
| General (computer); Preferences and Updates (phone) | **App** |
| Do nothing (Windows, after saving) | **Just notify me**, as on a Mac |

In Russian and Serbian the three sections are «Устройства», «Приём»,
«Приложение» and „Uređaji", „Prijem", „Aplikacija": a word for word
"Setup" reads as "installing" in both. This is the implementer's choice
and was not shown to the owner.

### What stayed against the design, and why

- **A name is at most 30 letters.** The design's field has no limit; the
  limit is what every device and the announcement agree on.
- **The folder that is chosen is the receiving folder itself.** The
  design draws "a folder File Syncer inside the one you choose"; rule 8
  and the owner's files as they lie today come first, and a change would
  move where an installed app saves.
- **No "Set up later"** on Android's page that asks for file access.
  Without the access the app cannot save what it receives; a way past
  the page would make a device that takes files and loses them.
- **Set up my first device makes the key and lands on Home**, as before.
  The design goes on to a page of digits; there is no second device to
  type them into yet, and **Add another device** is one tap away on
  Home's empty card.
- **The rules of adding are untouched:** five minutes, three wrong
  tries, leaving the page ends the digits, the screen stays awake, and
  a search starts when the page closes. `AppController.startOver` does
  what it did.

### Decided while building

- **Pairing, the name, the languages and Encryption & recovery are
  pages on a computer too**, in the frame of the other pages, no longer
  boxes and menus over the window. One layout to keep whole in three
  languages, and Escape leaves each.
- **A page opened from the settings does not show the three sections.**
  The design keeps them visible over a subpage; here the page lies over
  the settings and its bar says "Settings". The section that was open
  is the one the user returns to; settings opened again start on Setup.
- **The warning before leaving one's devices is on the join page**,
  above the button, not a question of its own before it. It shows when
  this device has a key and its last search found a device of its own
  (version 1 devices do not count), as the old question did. It no
  longer says how many devices: the design's sentence has no number.
- **Join devices can always be pressed.** With fewer than six digits it
  says "Enter all six digits." under the field instead of being grey:
  a grey button does not say what is missing. A code that starts with
  zeros is taken as typed.
- **Too many wrong tries on the joining side stays a line under the
  field** ("…needs a new code"); only the device that shows the digits
  has the page "Too many attempts", with **Show a new code**.
- **Rename has Cancel beside Save, and Save can always be pressed**; a
  blank name is refused in words ("Enter a name first.").
- **The folder is shown by its parts** ("Documents / File Syncer"); the
  whole path is the tooltip and what a screen reader says.
- **Start at login tells the truth.** `setStartAtLogin` first asks the
  system and saves "on" only when the system took it; when it refuses,
  the switch goes back and a line says so. For that a Windows login
  item that `reg` refuses now throws (`LoginItemFailure`) instead of
  only writing to the log.
- **The film's row left the settings.** It is reached from the "?" on
  Home and from the first start. The link no longer says "· 1 min".
- **Check connection:** readiness is one line that opens ("This device
  is ready"), and opens by itself when something needs a look; hearing
  no other device counts as that. **Copy report** asks first and says
  what the report holds; Cancel leaves the clipboard as it was. What is
  checked and what is left out of the report did not change.
- **The lines of the log of events** say "Add another device: opened",
  as the button is named.
- **A title or a row's name is never cut inside a word**: where the
  longest word has no room at the system's text size, that one text is
  drawn as large as lets the word stay whole (`wholeWordScaler`).

## Tide: following a transfer (2026-12-14)

The sixth step of the design "Tide" (`designs/latest/`, sections
progress, waiting, results, receive-files, text, window): the pages
that follow what travels, in both directions, and how it ended.

### What the owner decided

- **Stop asks first.** **Stop sending** and **Stop receiving** open a
  question ("Stop sending?", **Keep sending** / **Stop sending**).
  Back, Escape and a tap beside it keep the transfer. Before, one tap
  stopped at once.
- **A finished transfer stays until Done.** The page of a send that
  went well no longer closes after two seconds: the user closes it.
  This replaces "All gone well: it closes by itself after two seconds"
  further up.
- **Both directions on one page.** A send and an arrival that run
  together are two tabs on a phone and in a small window, and stand
  side by side in a larger one, each with its own buttons; each is
  hidden on its own.
- **Looking at another device changes nothing.** A tap on a device's
  tile shows its files; the queue is not touched. **Follow current
  transfer** goes back.

### Builder's calls

- **An arrival's page stays until Done as well**, for the same reason
  as a send's, and so that **Show in Finder** has a place.
- **A text has the same page**, opened at **Send**, without percent
  and without files, with the text itself. One that did not reach every
  device says who has it; the unsent panel on Home opens this page (it
  opened the composer before), and a line says the text is kept.
- **The page shows the directions the controllers say are shown**, not
  everything that runs: hiding one direction leaves the other alone on
  the page, and Home's panel brings the hidden one back.
- **Side by side from 780 points of width** (`kTransfersSplit`), on a
  computer only. A phone always has tabs. The direction that came last,
  or was touched last, is the one Back and Escape hide.
- **Wording.** The tile says "Needs approval" (the prototype's word),
  the headings of the ends are "Sending stopped", "Receiving stopped",
  "Receiving interrupted" and "Files saved", the words Home's panels
  already use, where the design's pictures say "Stopped" and "Saved".
  "Timed out" is the heading only when a device was not found; a
  device that did not answer its question is "Delivery incomplete".
- **Under the heading**: the folder, or the one file's name, then the
  count of files and of devices. Several loose files have no name.
- **Groups.** On a phone and in a wide window a long group shows its
  first files with **Show all**; in a small window, and side by side
  in a standard one, the groups that do not move are headings with a
  chevron. The note about large files stands when one file larger than
  200 MB (`SendRunner.kAloneOver`, the size itself is not "larger") is
  on its way and others wait.
- **The page has no Help and no Settings button in its bar**: both are
  one tap away after **Hide**, and Settings under a running transfer
  was closed to the menu before as well.
- **What a screen reader is told**: a device that has everything, a
  file that did not go ("X: Not sent: name"), and the end. Not every
  step of a bar. Where the system asks for less motion, bars and fills
  jump (`barMotion`).

### Left for a later step

- **Resend** (per file, and "Resend all unsent") was left out of this
  step and built in the next: "Manual resend" below.
- **"No space" and "lost access to the folder" as reasons on the
  receiving page**: the receiver does not report them while a transfer
  runs, so the page knows only stopped and interrupted.
- **Strings the old pages used** were taken out of `l10n.dart` with
  their test lines in the last step (2026-12-14). `progressOf` stayed:
  no screen shows it, but tests compare other texts with it.

## Manual resend (2026-12-14)

The last step of the design "Tide" (`designs/latest/`, section
`resend`). **It replaces the owner's rule of 2026-12-03 "no manual
resend"**: the owner approved this design on 2026-12-14. A send still
waits for its device and still sends a file whose connection broke off
again by itself (up to three times); what is new is that the user can
send again what did not arrive after all that.

### What the owner approved, with the design

- When a send has ended with files missing, **Resend** stands beside
  each file that is not on the device that is looked at, and **Resend
  all unsent** beside **Done**.
- **Both ask first**, and the question lists exactly what will go, by
  device. Cancel, Back, Escape and a tap beside it change nothing.
- **Only what is missing goes.** A file a device confirmed is never
  sent to it again.
- What comes of it belongs to the same send: a file that arrives now
  moves to "Sent", one that fails again can be sent again, the tiles
  and Home's panel count what is still missing.

### Builder's calls

- **Uncertain is unsent.** A file whose connection broke after its
  bytes went out may be on the other device or not. Nothing new is
  asked on the wire to find out: it counts as not sent, and is sent
  again. If the device had it after all, it then has it twice (the
  second as `name (2).ext`: nothing is replaced).
- **In memory, for the session.** What each device has of each file is
  kept as long as the result exists: on the page, or behind Home's
  amber panel. After **Done**, or after the app was quit, there is
  nothing to send again from: choose the files and send them.
- **The copies are kept that long.** Files that were copied only for
  sending (an iPhone's photos, an Android document without a path) were
  deleted when the send ended. Now they are deleted at once only when
  everything arrived; else when the result goes (Done, dismissed,
  replaced by a later failed send, the app closes). The design offered
  "choose again or keep a bounded cache": this is the cache, bounded by
  the one result that is kept.
- **A source that is gone is named and left out.** Before the question
  and again before sending, each file is opened once. One that cannot
  be read is named in the question ("Can't be read on this device any
  more: …"), is not sent, and its line says "Needs attention" with no
  button. The rest goes. Such a file has to be chosen again.
- **It goes through the queue as any send**: after what is under way,
  waiting ten minutes for a device that does not answer, kept awake,
  stopped by **Stop sending**. On the wire it is an ordinary new request
  for those files with their folders; every published version takes it.
- **While it runs** the heading is "Resending", the device's tile
  "Resending · 40%", Home's panel "Resending to X". The big panel counts
  the bytes of what goes again and the files the device has of all.
  Other devices' Resend buttons are away until it has ended.
- **A text is not sent again this way**: it is kept in the box of
  **Text**, as before.
- **Also after Stop and after "Timed out"**: whatever is missing can be
  sent again, as in the design's prototype.

## The offer carries folders; a device says it keeps folders (2026-12-14)

Two additions to what travels, for the design "Tide" (sections
`receive-files` and `files`). The owner was told before (rule 5). Both
are additions that a device from before passes by, in both directions;
there is still no version negotiation, and the protocol version stays
`2`.

- **Each file of a request's list may say its folder**: `"folder":
  "Trip/Day 1"` beside `name` and `bytes`. With it the question
  ("Save incoming files?") shows each folder as a row with its files
  under it, further in, in the order they come in; the same cap, with
  "and N more"; a folder's row counts all its files, shown or not.
  - *A receiver from before* reads `name` and `bytes` of each entry and
    nothing else (the code of `v2.1.1` and `v2.1.2` was read for this,
    and a test holds it for today's): it shows plain names.
  - *A sender from before* lists no folders: today's receiver shows
    plain names, as before.
  - The folder in the list is only shown. Where a file is saved is
    still decided by its upload's `x-folder`, checked as before.
  - A folder that could not be a folder on the receiving device is
    dropped from what is shown; its file is listed by name.
  - The folder is shown as the sender says it. If the receiving folder
    already has a "Trip", the files go to "Trip (2)": the question does
    not know that yet, the page after it says where they went.
- **A device says that it keeps folders**: `folders=1` in its
  announcement, `"folders": true` in its answer to "who is there?".
  - *Why there, and not in the answer to a request:* the sender needs
    it on the review, before **Send**; the answer to a request comes
    after. The announcement and the "who" answer are what a search
    reads anyway, every few seconds, of every device, and a device from
    before ignores keys it does not know in both (`foundFrom`, `_who`
    and **Check connection** each read named keys only).
  - *2.1.2 keeps folders and does not say so; 2.1.1 and older do not
    keep them.* Nothing tells these apart. So a device that says
    nothing is "not known", and the review says "NAME may save these
    files without their folders. Update File Syncer there to keep
    them.", only when a file of the list lies in a folder, and never
    for a device that said it keeps them.
  - *Remembered while the app runs*, by device id, and forgotten with a
    new key. A device that has not been found since the app started is
    "not known" again, and gets the note. Not written to the database:
    the note is a hint, and a wrong "may" costs a line of text.
  - The announcement is not proof (anyone on the network can announce a
    device's id with any attribute). That is enough for a hint; nothing
    is decided by it but whether a line is shown.

## Tide: the update offer and help (2026-12-14)

The last pages of the design "Tide" (`designs/latest/`, sections
`updates` and `help`).

### The update offer

- **A page in the frame, on a computer too.** "Update available", under
  it "File Syncer 2.1.0 → 2.1.2", a cross at the right; a card "What's
  new in 2.1.2" with the newest version's lines; under them one closed
  row for each skipped version, "Also included in 2.1.1", which opens
  that version's lines, the newest first; **Update now** (Windows,
  Android) or **Open download page** (Mac) with the sentence about
  replacing the app in Applications; **Later**. Before, the skipped
  versions' lines stood open under their numbers, and a computer had a
  box.
- **The design shows the offer inside Settings › App.** It is built as a
  page of its own over whatever is on the screen, with the bar's arrow
  back, because the offer also comes by itself while the user is
  elsewhere. The settings' rows stay as they were: **Check for
  updates**, **Check automatically**, and the line with the result.
- **The updater's rules are unchanged**: it asks again for the newest
  version at **Update now**, forgets the last look before installing,
  takes skipped versions by their names; **Check for updates** in the
  settings still starts the update at once when there is one, without
  showing the offer first (the design's preview shows the offer there).
- **The stages after yes keep their words**, in the same frame:
  "Updating File Syncer" with the bar and **Cancel**, the wait for a
  transfer, "Ready to install" with what the system does next (the
  existing sentence for Windows and for Android), and the failure with
  **Close**.
- **"You're up to date" is said only when it is so.** The design's
  preview shows it after a pretended install. The app says it once, at
  its first start as the version an update was begun to from inside it
  (the number is written down just before the file is handed over, or
  the Mac's download page is opened, and compared at the next start).
  A start as the old version says nothing. It does not bring a hidden
  window forward. On a Mac the user replaces the app by hand: if the
  old app is started once more before that, the number is forgotten and
  nothing is said later.
- **The first button says "Update now"** where it said "Update"; "Not
  now" became **Later**, "Download" **Open download page**.

### Help

- **The question mark opens a short guide first**, not the film: "How
  to use File Syncer", four numbered steps, **Watch how it works**,
  which opens the film, and **Set up another device**, which opens
  **Add another device** (not on a device that has no key yet). The
  first start's **Watch how it works** still opens the film directly.
- **The steps are the design's, with the app's own names.** The design
  says "Choose Files, Text, Media or Folders"; the third step names the
  cards the device has, in their order: a computer "Files, Folder and
  Text", an Android phone "Files, Folder, Media and Text", an iPhone or
  iPad "Files, Media and Text"; "Media opens photos and videos" only
  where there is such a card. A computer is "clicked", a phone
  "tapped". The names of buttons inside the sentences are taken from
  the buttons' own texts, in each language.
- **The film is unchanged**: it never starts by itself, is silent at
  first, has its chapters, and turns the phone back when it is left. It
  still shows the interface of 2.1.0.

## V03 Soft Colors: colours, themes and the four cards (2026-12-14)

The design "V03 Soft Colors" (`designs/latest/` in the main checkout:
`CHANGES.md`, `styles.json`, `styles-dark.json`, the prototype's
`tones.css`, the pictures in `screens/`) replaces the colours of "Tide",
adds a designed dark theme and a choice between the two, and draws four
cards on Home. This step builds those three things. The device
illustrations, the grid of recipients, the device type, the media gallery
and the sorting of a review are later steps.

### What the design decides

- **The colours.** `Palette.light` and `Palette.dark` hold the values of
  the two style files: the violet accent `#5B3BB3` (dark `#C2ABFF`), ink
  `#2A224F` (`#F7F5FF`), the page `#FAF9FD` (`#151421`), cards white
  (`#222131`), the tint `#F3EFFF` (`#382D55`), lines `#E8E4F4`
  (`#413D55`), green `#007A58` (`#68E1B4`), red `#BE363D` (`#FF989F`),
  amber `#A35409` (`#FFCA87`). **The hand-made dark palette of "Tide" is
  gone**: the dark one is the design's now.
- **Home stands on a wash, the other pages on the plain page.** Light:
  lilac `#CAB7FF` from the lower left corner through `#F3EFFF` into
  white, at 36 degrees; dark: `#3C2A62` through `#201B33` into `#151421`.
  The prototype gives it to the frame that shows Home and to no other
  (`tones.css`: `:has(.v-home)`), and every picture agrees: Settings,
  the review, a transfer, the first start are flat. One widget draws it,
  `PageGround`; in a computer's window it lies under the bar too, which
  is clear over Home.
- **Sending and receiving.** In lists: the accent, and the deep violet
  `#392977` (dark: `#B5C1FF`). The big panels are another pair on a dark
  screen, with white words: `#6947BB` and `#494D91`; a transfer that
  waits `#875012` (`#7D4A1D`). So the palette has `outgoingPanel`,
  `incomingPanel`, `heldPanel`, `onPanel` beside `outgoing` / `incoming`.
- **The look is this device's choice**: System (the default, follows the
  system at once), Light, Dark. It is stored in this device's settings
  (`appearance`) and travels nowhere; joining other devices or resetting
  the encryption does not touch it.
- **Settings → App starts with Appearance**: three tiles, the chosen one
  with a tick, also where System and Light look the same, and a line
  under them that says what the chosen one does.
- **A moon or a sun stands before Help** on Home's bar, on a phone and
  in a computer's window: it shows what a tap does and sets that look as
  a fixed choice, also from System. System comes back in the settings.
- **Four cards: Files, Text, Media, Folders**, read across and then
  down; two by two, in one row in a computer's small window. (Since
  later the same day a computer has three, without Media: "No Media
  card on computers", below.) Each has its
  picture in soft colours (blue pages, lilac bubbles, a landscape with a
  play badge, a butter-yellow folder) on one quiet surface with a thin
  violet rim. The card is called "Folders", in the plural.

### Builder's calls

- **The pictures are drawn in code** (`ActionArt` in `art.dart`) from the
  design's eight SVG files, shape for shape and colour for colour: they
  are a handful of paths each, the app already draws its symbols that
  way, and no package had to be added. Nothing is shipped as an asset.
- **A card that is off** is at 67 % with most of its colour taken out,
  as the prototype's (`opacity:.67`, `saturate(.62)`).
- **A phone's cards under Home's panels are lower** (103 under one, 88
  under two), as the prototype's; with one card under the other (very
  large letters) they are the low rows of before.
- **A computer's small window has the gear alone**, without the word
  "Settings", as the design's picture of it: with the third button the
  word would not fit in Serbian at large text. From 760 wide on the word
  is there. The gear says "Settings" to a screen reader and when pointed
  at.
- **The app's name beside three buttons** on a 320-wide phone with very
  large letters is drawn a little smaller, whole, where it nearly fits
  (down to 70 %); below that it is cut short as before.
- **Under the name of a folder in the review stands "Folder"**, in the
  singular: a text of its own now (`folderKind`), since the card became
  "Folders".
- **The short guide names the cards in the new order.**
- **Russian calls System "Авто"** on its tile: "Системное" would not
  stand beside the other two. The line under the tiles says what it
  means.
- **The symbol of a top bar's button is violet** (`glyph`), the word
  "Settings" beside the gear too.
- **On a dark screen the control with segments is a card** and its
  chosen segment is raised, as `tones.css` has it.
- **The Mac's title bar follows the chosen look**: the app tells macOS
  (`NSApp.appearance`), so the menus and the system's dialogs follow as
  well. The title bar has the colour of the page of each look
  (`Tint.bar`), which is not quite the top of Home's wash under it. On
  Windows the title bar is the system's and follows the system only.
- **Two colours outside the style files**: white words on the button
  that resets the encryption stand on `#982C44` on a dark screen
  (`tones.css`, `.ps-danger`; the palette's red there is a pale one for
  words), and the small PDF badge is dark red with pale letters there.
- **The veil over a window under a box or a sheet** is the design's in
  each look (`#18213C` at 32 %, `#080615` at 65 %).
- **The class of shapes keeps its name `Tide`.** Its numbers are still
  that design's, but for the cards (21, 17 in a small window, 24 in a
  broad one); renaming it would touch every screen for nothing.
- **The tiles of the devices are untouched**: they wear the new palette
  and wait for the step that draws them with their pictures. The
  design's `selection` colour (`#B89AFF` on a dark screen) is in the
  palette and used by the Appearance tiles; the devices' tiles still use
  the accent.

### Checked how

Palette tests ask 4.5 : 1 of every pair of text and ground in both
looks, the cards' words at both ends of their surface, a chosen tile at
both ends of its fill, and Home's wash: ink at its darkest corner, the
quieter words and the links from two fifths of the way to its middle
colour (nothing but a card stands in the corner itself). Green words on
the wash are not tested: there are none until the count of devices
online is built, and the design has a darker green for it (`#006747`).

## V03: device pictures and the device type (2026-12-14)

The second step of the design "V03 Soft Colors" (`designs/latest/`).

### What the design decides, and the owner approved

- **Every device says what it is**: `phone`, `tablet` or `pc`. A Mac and
  a Windows computer start as `pc`, an Android phone, an iPhone and an
  iPad as `phone`; nothing is guessed from a name or a model, so an iPad
  is "Phone" until its owner says "Tablet" in **Settings → Setup →
  Device type**. Only the device itself can change it. The choice is
  saved at once and announced again without a restart.
- **It travels beside the folders flag**: the TXT attribute `type` and
  the string `"type"` in the answer to `GET /who`, only from a device
  that has its key. The owner approved this addition to what travels. A
  device from before passes the key by; a device that says nothing, or a
  word this version does not know, gets the picture of a monitor with a
  phone before it. Nothing else reads the type.
- **The last type a device said, and whether it keeps folders, are kept
  with the known device** (`local.db`, schema 2), so that a device that
  is away has its own picture, and the note "may save these files
  without their folders" no longer shows for an up-to-date device that
  was not seen since the app started. A contact that says nothing keeps
  what was known.
- **Home's devices are tiles with pictures.** A phone: the picture over
  the name, a dot at the upper left (green there, red away) and the
  violet tick at the upper right of a chosen one; one or two devices
  share the row, from three on three to a row; two rows show, the rest
  scrolls inside the grid a row at a time, with a thin mark of where it
  stands and "1–6 of 12", which goes to the next ones when tapped. A
  computer: up to two to a row, the picture at the left, "Online" or
  "Offline" with its dot, three rows. Under the grid "4 online · 2
  offline" and **Search again**.
- **What to send and its four cards stand at the foot and do not
  scroll away.** Where the screen is too low, the grid shows fewer
  rows, down to one, before anything else gives way.

### Builder's calls

- **The pictures are drawn in code** (`device_art.dart`, on the design's
  96 × 64 grid, light and dark), like the four cards' pictures: no
  image files, no package. A device that is away has its picture a
  little paler.
- **A device of version 1** keeps its place among the tiles with an
  amber dot, "update File Syncer there" under its name and the neutral
  picture, and cannot be ticked, as before.
- **With nobody there the line says only "2 offline"**, not "0 online"
  in green.
- **A low phone** (under 640 points of room, an iPhone SE) has the
  cards and the air around them as they are under a panel, so that a row
  of devices and all four cards are in view without scrolling. Only
  where even one row has no room (a split screen, the largest text on a
  small phone) does the page scroll as a whole.
- **A tick does not change a tile's height**: the name of a computer's
  tile is measured with the tick's room beside it, ticked or not.
- **The grid stands on whole rows** (`RowSnapPhysics`). On a computer
  the system's scroll bar stays; a phone has the design's thin mark. *(Since
  2026-12-21 beside the tiles, not over them: "A scroll bar stands beside
  what it scrolls".)*
- **2026-12-15: Setup begins with "Connect your devices".** The owner
  asked for the part that is used most to come first. The order, on
  phone and computer alike: **Connect your devices** (the two cards
  and **Missing a device?**), this device's name with **Rename**,
  **Device type**, **Auto-sync folders**, and last the quiet row
  **Encryption & recovery**. Nothing was renamed or taken away.
- **Device type is a page inside Setup**, not a route: the three
  sections stay above it, another section closes it, and **Done** goes
  back to Setup. The words under the tiles are "Phone", "Tablet", "PC"
  ("Телефон", "Планшет", "ПК"; "Telefon", "Tablet", "Računar").
- **"This phone" / "This Mac" over the name stay**; the design's sample
  says "This device".
- **No device pictures on the pages of a transfer, the review or the
  question**: the design's pictures of those pages show none.

## No Media card on computers (2026-12-14)

The owner's decision, after trying it on the Mac the same day: the card
**Media** is on phones and tablets only (Android, iPhone, iPad), where
the system has a picker of photos and videos of its own. A Mac and
Windows have three cards: **Files**, **Text**, **Folders**.

- **Why.** On a computer Media opened the same dialog of files as
  **Files**, only limited to pictures and videos. It added nothing: the
  dialog of Files shows photos and videos as well. A second card for the
  same dialog made the user wonder what the difference was.
- **This replaces "Media on computers is the file dialog"**, decided and
  built earlier the same day (the Mac's `chooseMedia` with the system's
  kinds, Windows' dialog limited by the endings of names). That code is
  taken out again: `MacShell` and `WindowShell` say `sendsMedia` is
  false, `DeskHome` has no Media at all.
- **Three in one row**, at every size of the window: under the devices
  in a small window (as the four were), and beside the devices in a
  standard and a wide one, under **What to send**, each card as wide as
  a third of the pane and as high as wide (to 136, to 160 from 1100).
  No place is left empty. Where a word would not fit a third (large
  text), there are two and the third fills the row under them, then one
  under the other: the rule every device's cards already follow.
- **The guide's third step** names the cards the device has, so a
  computer reads "Choose Files, Text and Folders." with no sentence
  about Media.
- No gallery of the app's own anywhere: each phone's own picker, which
  needs no access to the whole library.

## Folders on iPhone and iPad (2026-12-14)

The card **Folders** is on the iPhone and the iPad too: the Files app's
picker for one folder. iOS lets an app read a picked folder only while
it holds the folder's security-scoped access, and a send may start
minutes later or wait for its device. So the folder is **copied at
once**, with all that lies in it, to where picked files already go
(`Caches/picked`, emptied at every start), and the copy is walked like a
folder on any other system (`filesUnder`), its files marked as copies to
clear away after the send. While it is copied the page "Preparing files"
is up, with **Cancel**.

- What is hidden is not copied, links neither: no device saves them.
- **A folder with a part missing is not sent.** If a file could not be
  copied (iOS keeps it in iCloud and not on the device, or there is no
  room), the app says "Couldn't read the folder" and sends nothing: a
  folder that arrives without some of its files looks whole and is not.
- One folder at a time. The design's "add more folders" is not built;
  the review already names each folder a file lies in.

## V03: sorting the review, and lists that scroll alone (2026-12-14)

The last step of "V03 Soft Colors" (`designs/latest/`, `CHANGES.md`:
"Sort without reordering the send", "Scroll the list and keep the
controls in place", "Keep active files in view").

**Sorting is a view.** In **Review files** the row **Sort by** shows the
rows as they were picked (**Original**), by **Size** (largest first; a
second tap, smallest first) or by **Date** (newest first; a second tap,
oldest first). Another choice starts in its own first direction. Files
that are equal keep the order they were picked in, both ways; a file
without a date is last, both ways; **Date** is not offered when no file
has one, and the row is not there for fewer than two files.

- Nothing of it reaches what sends. The order is kept by the page
  (`ReviewOrder` in `review_sort.dart`, held by `SendPage`); the
  controller's list, the queue, `FileView.index` and the pages of the
  transfer keep the order of the picking. A row's cross calls
  `SendController.leaveOut` with the file's place in *that* list, so the
  right one of two files with one name goes.
- The order stays while files are left out, and files that are chosen
  anew start as picked (`SendView.draft` tells one list from the next).
  Sorted by date, when the last file with a date is left out, the rest
  is shown as picked.
- A new order shows the list from its top.

**Where a file's date comes from, and why never from a copy.** The row
says "18 MB · Dec 12, 2026": the day the *file that was picked* was last
changed. A file that is sent as a copy made for sending
(`PickedFile.temporary`) was "changed" when the copy was made, minutes
ago: that says nothing about the photo, and sorted by it every copy
would look new. So a copy has a date only when the chooser said the date
of what it was copied from (`PickedFile.modified`); else it has none,
the row shows the size alone, and the file sorts last. The date is for
the review only: it does not travel.

| System | A file's date |
|---|---|
| Mac, Windows | The file system's, for every picked file and every file of a folder: they are sent from where they lie. |
| Android | The file system's for a file that is sent from its own path (most documents, photos and every file of a folder). For one that is sent as a copy (a cloud document, a photo the picker gives no path for): what its provider says, `last_modified`, else `datetaken`, else the media store's `date_modified` (`changedAt` in `MainActivity.kt`); none when the provider says nothing. |
| iPhone, iPad | None. Every pick there is a copy (the Files picker hands over a copy, a photo is exported, a folder is copied whole), and the original's date would need more than is cheap: the photo library's permission for a photo, another way of picking for a file. **Date** is not offered there, and **Size** is. |

**A picked picture is drawn small from its own file** in the review
(`FileThumb` with `FileView.source`): decoded 44 points wide
(`ResizeImage`), never whole, with the drawn picture in its place until
it is ready and where it cannot be decoded. A film keeps the drawn
picture with the play sign: nothing in the app makes a picture of a
film. The question about incoming files and the pages of a transfer keep
the drawn pictures (there is no file to read yet, or no need).

**Folders in the review.** One folder has its head (name, "Folder") as
before. Several folders have "2 folders" with "Includes subfolders", or
"Folders and separate files" when files from outside them go too. Each
row says its folder on a line of its own, over the size and the date, in
every order: the rows were never grouped in the review, and are not now.

**Only the rows scroll.** In the review and in the question about
incoming files the rows of the files scroll inside their card, with a
thin bar; the title, **To** or **From**, the folder, the count, the
sorting, where files are saved and the buttons stay (`TidePage` with a
`list`, `FileList`). Rows are made as they come into view
(`ListView.builder`): two thousand files cost no more than twenty.

- The review has no "and N more" any more, and the question lists
  **every file the sender names**; "and N more" there is only what the
  sender sends without a name. (`offerCap` is gone.)
- A list of up to forty rows is as high as its rows; a longer one takes
  the room it gets.
- **Where what stays would leave the rows less than about three** (a
  short phone, large text), the list keeps that much, never more than
  the page shows at once, and the whole page scrolls over the buttons.
  This is decided while laying out, with no second pass: the list is the
  last part of a scrolling page and is asked to be at least that high
  (`SliverFillRemaining` over `LeastHeight`).

**The pages of a transfer keep the files that move in sight.** The
heading, the tiles of the devices, the big panel, the files that move
now ("Sending now · 3", at most three) and the buttons stay where they
are. Under them **one list** scrolls: what is next ("Up next"), then
what did not get there ("Not sent" / "Not received"), then what is there
("Sent" / "Saved"), each as it was picked (`fileGroupsOf` gives a
`QueueView`; `ActiveFiles`, `FileQueue` in `transfer_detail.dart`).

- A file that gets there is at once among those that are there, and the
  next one among those that move. Only where a file is *shown* changes:
  nothing is sent in another order, and the places of the files
  (`FileView.index`), by which a file is sent again, are as they were.
- **"Show all" and "Show fewer" are gone**, and so are the headings
  with a chevron of the small window: the list has every file.
- Over the list stand its groups with how many ("Up next · 8", "Sent ·
  7"). With several groups and more rows than fit, they are buttons: one
  leads to its group, the first one back to the front, and an arrow
  says that there is somewhere to go.
- **What is read stays in its place.** While the list is scrolled away
  from its front and files change their group, the first row in sight
  is held where it is (`FileQueue._hold`): the list is moved by as many
  rows as that row moved, before it is drawn, and set right after the
  frame where rows were of another height. At its front the list
  follows what comes next.
- Another device's tile shows that device's files **from their start**,
  and so does the send when it goes on to the next device by itself.
- Each direction has its own list: side by side in a wide window, and
  under the two tabs, where each keeps how far it was read.
- When it is over the frame is the same, with nothing that moves: what
  did not get there, with its **Resend** buttons, over what did.
- A text's page has no files and scrolls as a whole, as before.

Decided here, where the design left room:

- **Where all the files that move would leave the list less than a
  row**, only the first of them is shown, with "and 2 more" beside the
  heading. Which of the two it is, is found while laying out, exactly:
  both forms are laid out and the one that fits is drawn
  (`RoomyOrTight`). Where even that is too much, the list keeps a row
  and the page scrolls as a whole. **A computer's small window (420 x
  540) shows one file that moves and "and 2 more"**, where the design
  draws three in much lower rows: the app's rows keep a height that can
  be clicked, and its panel keeps its words.
- **Lower rows where room is short**: the rows of the list on a phone,
  in a low window (under 600 high) and side by side have the name and
  the size on one line where they fit it.
- **No row moves with an animation** when it changes its group; the
  list is simply drawn anew. The jump to a group glides for a moment,
  and not at all where the system asks for less motion.
- The headings of the groups are plain headings, not buttons, while all
  rows are in sight or the list has one group: there is nowhere to go.
- The design's own gallery of photos (with All, Photos, Videos) is
  **not built**: the app uses each system's own picker, which needs no
  permission for the whole library ("No Media card on computers",
  above).

## A running app looks for the devices again by itself (2026-12-14)

What the list of devices shows is what the last search found, and
nothing else brings news of the other devices: no connection is held,
and the announcements are listened to only while a search runs. A search
ran at the start, when the app came to the front, on **Search again**,
and that was all (a send finds its own device and does not touch the
list). So an app that stayed open showed a device as it had been at that
moment: seen on the Windows laptop, whose tiles kept the neutral picture
after the other devices had been replaced by builds that say their type.
The same held for a new name, for a type changed in Settings, and for a
device that came or went.

- **While the app is on the screen it searches again every 60 seconds**
  (`SendController.onScreen`, `searchEvery`), told by the phone's Home
  and the computer's window from the app's lifecycle: a phone's app
  open; a computer's window shown, also behind another program's. Not
  while the window is hidden or the phone's app is put away. (Since
  2026-12-22 only on a phone: "Nothing searches in the background".)
- **Without a word.** Such a search does not show "Searching": an empty
  Home keeps its card. A search the user asks for while one runs is
  shown at once.
- **Not while something is sent or waits to be sent**: a send finds its
  own device, and a sweep of the network beside a large file is not
  wanted. Not before the device has its key.
- **Why 60 seconds:** one search asks every address of the network once
  (`docs/lessons.md`, "Asking many addresses at once"); a minute is soon
  enough for a picture or a name and rare enough to cost nothing.
- **Why not listen all the time:** that would be a second way of finding
  beside the search, with its own rules of proof (an announcement alone
  proves nothing), and on Windows nobody has seen whether the system
  tells a running browse of a changed announcement at all. A whole
  search every minute uses only what is already built and tested, and
  its direct question (`GET /who`) brings the type, the name and the
  folders flag from the device itself, whatever the announcement says.


## A device that cannot be reached is shown offline at once (2026-12-14)

The owner closed the lid of a laptop. On the phone its tile stayed green
"Online". A text sent to it could not be delivered; they cancelled, and
on Home the tile was still green. About a minute later it turned red.
The cause: a computer that sleeps sends no goodbye, the list is what the
last search found, and a search runs at the start, on coming to the
front, on **Search again** and every 60 seconds, not during a send.

The owner decided two things, and that **the 60 seconds stay**:

- **A failed connection makes the device offline at once**
  (`SendController._unreachable`). When a send, a text or a resend ends
  a try without any connection to its device (`SendEnd.notFound`, the
  moment "Waiting for …" begins), the device is taken out of what the
  last search found: its tile is offline, "last seen" stays the last
  real contact, and it stays ticked (the line "Wait up to 10 min for
  offline devices." then appears by itself). A search is started at
  once, without a word, so that the device is online again as soon as
  it answers. This happens once each time a device falls silent, not at
  every try of a send that waits: the network is swept once, and the
  tries of the send itself find the device when it wakes.
- **The ticked devices are asked the moment the user chooses what to
  send** (`SendController.checkChosen`): on **Files**, **Text**,
  **Media** and **Folders** of Home, when another app shares into File
  Syncer, and on **Review** of what is held. Each ticked device that
  is listed as online gets one direct "who is there?" (`Search.isThere`,
  the existing `GET /who`, about 2 seconds), all at the same time, in
  the background: the chooser or the page opens at once. No answer is
  offline as above; an answer is a contact (`sawDevice`), with the name
  and type the device has now. A device that something is being sent to
  or that is waited for is not asked: its send says how it is.

What counts as "cannot be reached", and why:

- **Counts:** no connection at all: refused, timed out, no route, or
  TLS that nobody answered, which is how a send ends as "not found".
- **Does not count:** a device that answered. Declined, busy, asking
  its user, "can't save", a file it refused: the device is there, and
  showing it offline would be a lie that also makes the next send wait.
- **Needs one question first:** a connection that breaks in the middle
  of a file (`SendEnd.connectionLost`), and a check for duplicates that
  gets no answer. One broken connection says little (the Wi-Fi may have
  stood still, the device may have answered with an error), so the
  device is asked once with `Search.isThere` and is offline only when
  that fails too (`_askWhetherThere`).
- **The mark does not fight the search.** There is no flag that could
  go stale: the device is simply not among the found any more
  (`_lost` remembers what it was). A search that began after it fell
  silent and finds it lists it again; so does any contact (a send that
  reaches it, its answer to the question, its files arriving here). A
  search that was already under way heard the device before it fell
  silent: what it says of that device is not taken, and one more search
  follows it, also without a word.
- **Known limit:** a device that is there but answers the request to
  send with an HTTP error is "not found" for the runner today, as it
  was before, and is therefore offline until the search that follows
  finds it, about three seconds. Telling the two apart needs the runner
  to learn why a request got no answer; left out as too large for the
  release this went into.

In the review this changes one thing. A device that stops answering
while it is checked (or when its unchecked files are asked about again)
used to leave its files as "Couldn't check …", which keeps the list from
being sent until the user takes those files out. It is now the whole
device that is offline ("… is offline. We'll check it when it
connects"): the list can be sent, and the device is checked when its
send starts. A file that one device cannot tell about for a reason of
its own (no access, a folder in the way) is still "Couldn't check".

Nothing that travels between devices changed.

### A device that talks to us is online (2026-12-14, 2.2.1)

Seen on other people's devices with 2.2.0: an Android phone was sending
files to a Windows laptop, and on the laptop the phone's tile was red
"Offline, last seen just now", with the neutral picture. **Search again**
left it red; about half a minute later it was green.

The cause on our side: the list showed a device as online only when this
device's own search had found it. What arrived from a device wrote "last
seen" and nothing else, and where it came from was thrown away. Why the
laptop's search did not find the phone for half a minute is **not
explained** (`docs/open-items.md`).

Decided:

- **Being spoken to is proof.** When a device of the circle speaks to
  this one as itself, it is there: it asks to send (also when the answer
  is "busy" or the user is still being asked), a file or a text of it
  arrives, or it was just added (it proved the digits and was handed the
  key). Its row is online at once, whatever the last search said, and
  "last seen" is this moment.
- **Where it spoke from is where it is asked.** The receiver hands up
  the address of the connection (`Receiver.start(onHeard:)`); the port
  is the fixed one, never the connection's. The device is listed at that
  address, and when it is ticked the address is saved with the tick, as
  a search does, so a send started at that moment goes there first when
  nothing announces the device. For a device that is not ticked the
  address is kept in memory only (the known devices have no address in
  `local.db`, and none was added).
- **Then it is asked once who it is**, in silence (`GET /who` at that
  address): its name, its picture, what it can do. No answer changes
  nothing: the device stays online, because it is speaking.
- **A search cannot overrule it while it speaks.** A search that was
  under way when the device spoke, and any search that ends while the
  user is asked about its request or its files arrive, keeps the device
  when it did not find it. After that the usual rule holds: the next
  search decides, and the 60 seconds stay.
- **Not counted, because the request does not say who asks:** "who is
  there?" (`GET /who`) and the check for duplicates (`POST /check`).
  Saying it would be a change to what travels (rule 5). A send follows a
  check within moments, and that one counts.
- A device that only asked and was declined is now written down as seen
  (before, only one whose files or text arrived was).
- Every file of a transfer speaks, so "last seen" is written at most
  every 5 seconds for a device that keeps speaking
  (`AppController.heardEvery`).

Nothing that travels between devices changed.

## The numbers of a transfer's panel stand still (2026-12-14, 2.2.1)

On a phone in Serbian the line "539,6 MB od 5,1 GB · 11,8 MB/s" of the
big panel was one line or two as its numbers changed, so the panel
jumped while a transfer ran. The owner wants it steady, and on one line
where that is possible.

- **The room and the language decide, never the numbers of the
  moment.** The panel measures the line as wide as it can get: every
  digit the widest of the font, the largest numbers ("999,9 MB od
  999,9 GB · 999,9 MB/s"), made from the real words, once for each set
  of units (megabytes are not as wide as gigabytes), and always with
  the speed.
- **Where that fits on one line, it is always one line. Where it does
  not, it is always two:** the amount on the first, the speed on the
  second, with no dot between. The second line is there, empty, before
  the speed is known. Where even the widest amount is wider than the
  panel (text twice as large on a phone), the amount is cut after the
  same word every time, never between a number and its unit.
- **The percentage keeps the width of "100%"**, so the title beside it
  does not move as it grows; it stands under the words where the widest
  amount needs its place.
- **Under the bar the same:** "0 of 5 sent" and "About 7 min left"
  share a line where both fit at their widest, else each has its own,
  and the room of the time is kept before it is known.
- **Figures of one width** for these lines, the percentage and each
  file's percentage, so nothing shifts sideways.
- The cost, accepted: on a phone at the usual text size the widest line
  does not fit beside the percentage, so it is two lines there always,
  also for numbers that would have fitted on one.

## Checking for duplicates before sending (2026-12-14)

The design is `designs/latest/duplicate-check/` (GUIDE.md). Built: what
travels, the receiving side, the sending controller's model, and the
pages ("The pages", below). The owner was told that what travels changes
(rule 5): every device must have the new version for the check to work.

### What the owner decided

- **A match is exact.** A file is "already there" only when a file lies
  at the same path and name inside the place it would be saved, with
  exactly the same number of bytes **and** the same SHA-256 of all its
  contents. Same name and other size, or same size and other contents,
  is another version: it is sent, and saved beside the one that is there
  under a numbered name, as ever.
- **Matches are skipped unless the user says otherwise**, once for each
  device: "save as copies anyway".
- **Copies are sent, not made on the receiving device.** The design
  handoff says the receiver makes a local copy of its own file. The
  owner chose on 2026-12-14 to send the file instead: "users expect the
  files to be transferred; it is their choice". A copy is an ordinary
  upload, marked as a copy in the request, and the receiver saves it
  under the next free number beside the original (`Trip/Coast (2).mov`).
  So there is no copy operation on the receiver, no operation id, and a
  failed copy is a failed upload that **Resend** sends again, still as
  a copy.
- **A checked folder goes into the folder of that name.** New files
  are added inside `Trip/…`, a different version becomes
  `Trip/Day 1/Beach (2).jpg`, nothing that is there is replaced or
  renamed. **This replaces the rule of 2026-12-13** ("the folder gets a
  name nothing has yet"), which now holds only for a sender that did
  not check: a version from before, or a send without a plan, still
  gets `Trip (2)`.
- **The check asks nobody on the receiving device**, also with **Ask me
  first**. Only a device with the circle's key gets an answer (the
  bearer of every request), and it learns one of four words about each
  path it named itself: not there, another size, the same, cannot tell.
  Never a list of what is in the folder, and never a digest. Writing
  still follows **Ask me first**: the question is handed how many files
  are new, how many are copies and how many were skipped, with sizes,
  and "no" changes nothing.
- **A device that is not there at the review** cannot be asked then.
  The list can be confirmed all the same; the check for that device
  runs by itself when the send to it starts, with copies off: what it
  verifiably has is skipped, the rest is sent, and the result says what
  was skipped.
- **A device that cannot check** (a version from before) is sent to
  exactly as before, and the model says "cannot check", which is not
  the same as "could not check just now".
- **What could not be verified is never skipped silently.** At the
  review such a file keeps **Send** off until it is checked again or
  taken out. In the check at the start of a send to a device that was
  away, where nobody can be asked, it is sent.

### Builder's calls

- **Two steps, so that only candidates are read.** First the sender
  names the files (place, name, folder, exact size) and the receiver
  answers from the file system alone: not there, another size, the same
  size, cannot tell. Only for "the same size" are contents compared.
  Most files of a first send are settled without reading a byte.
- **The sender sends its digest; the receiver answers yes or no.** The
  other way round (the receiver hands out the digests of its files)
  would let any device of the circle collect digests of whatever lies
  under a path it can guess. This way the receiver gives away one bit,
  and only about contents the asker already has.
- **Start, then ask again.** `POST /check/same` holds its answer for up
  to 3 seconds; a file that is still being read is answered "wait", and
  the sender asks again with the same request. So no request is silent
  for longer than the time limits allow, however big the file. The
  receiver reads at most 2 files at once, keeps at most 16 reading or
  waiting (more are answered "busy" and asked again), and gives up a
  file nobody asked about for 15 seconds, or whose check the sender
  ended (`POST /check/<id>/done`, sent when the review closes or the
  list changes).
- **A digest is kept while its file stays as it is** (path, size, time
  of change), on both sides, for the life of the process: the sender's
  is used for every device, the receiver's for every later check.
- **Reading is done in pieces on the app's own thread**, not in an
  isolate: between two pieces everything else gets its turn. Simpler to
  stop and to test; how fast it is on a phone is not measured
  (`docs/open-items.md`).
- **Links are never followed**, wherever they lead: a link on the way
  to a file, or in the file's place, is "cannot tell", and an upload of
  a checked request is refused rather than written through one. Telling
  a link that stays inside the receiving folder from one that leaves it
  would need the real paths of both, for a case nobody needs.
- **Capitals count as the disk says.** The receiver looks the path up
  on its disk and takes the disk's answer; it compares no names itself.
- **"Not there" is only said when the folder's own list agrees.** Dart
  reports a path it may not look at as not found; a name that is in the
  folder's list but cannot be looked at is "cannot tell", and so is
  everything in a folder that cannot be listed.
- **The receiving folder has a token** (`place`), made from its path
  and a secret of the running app. Every answer of the check carries
  it, and the plan of a request carries it back. A request whose plan
  names another token than the folder has now is answered `stale` and
  nothing is done: the files were checked against another folder. The
  send ends with "The receiving folder on X changed. Check the files
  again." (The token is also another after the app there was started
  again: then, too, the files are chosen and checked again.)
- **An edited list is checked from the start**, with every choice of
  copies off. The design allows keeping what is still valid; with the
  digests kept on both sides a fresh check costs one request, and it
  cannot get anything wrong.
- **A file that changed between its check and Send** (another size or
  time of change than when it was read): nothing is sent, the list is
  checked again, and `confirmChecked` says `changed`, for the page to
  ask for **Send** once more.
- **A device with nothing to do is asked nothing** and is part of the
  result as "nothing to send". When no device has anything to do,
  **Send** makes no send at all and closes the list.
- **Skipped counts as there.** A skipped file is never in a resend and
  never counts as missing. `SendResult.skipped` says how many.
- **The name a file was saved under comes back with `200 saved`**, in
  the header `x-saved-as`, so the result can show `Trip/Coast (2).mov`.
- **A resend of a checked send carries the plan again** (the place and
  which files are copies), so that it still goes into the folder that
  is there. It is not checked anew.
- **A lost acknowledgment is as before**: a file whose answer was lost
  counts as not sent, and a resend sends it again (the device then has
  it twice, the second under a numbered name). The check is not run
  again to find out.
- **`sendPrepared` still sends without the check**: everything goes,
  with no plan, so a folder gets `Trip (2)`. No page calls it any more;
  the review calls `confirmChecked`, which falls back to it only where
  nothing checks.

### The pages

"Review before sending" (`review_page.dart`) replaces "Review files"
for Files, Media and Folders. The words are the design's, with the
owner's change applied: copies are sent, so nothing says "in copies on
MacBook Pro" or "Save 8 copies".

- **Copies count as sent.** The sum under the cards is "12.0 MB to send
  · 1.2 GB to skip", and with the checkbox on "1.2 GB to send · 5 as
  copies"; where one device skips and another gets copies, all three
  parts stand. The button is "Send 3 new files", "Send 3 files + 5
  copies", "Send 8 copies" or "Done"; for several devices "Send to 2
  devices", or the name of the one that gets something (also when what
  it gets is only copies: the design's "Save copies on …" is gone with
  the local copy).
- **Sizes are written as everywhere in the app** ("12.0 MB", "1.2 GB"),
  not as the design's pictures round them ("12 MB", "1.21 GB").
- **Who it is for** is a small chip under the title, with the picture
  of a computer or a phone; the design has it in the top bar, where the
  app has its way back.
- **Sorting and taking files out moved.** The review has cards, not
  rows. **Sort by** is in the list of the new files and in **Edit
  selection**. The round cross is gone: a file is taken out in **Edit
  selection**, with its checkbox. That page lists the files that are in
  the list now (a file that was taken out is not offered again; choose
  again for that), **Cancel** changes nothing, and **Review N files**
  keeps what is selected (`SendController.keepOnly`) and starts one
  fresh check with every choice of copies off.
- **Where a file already is**, in Edit selection with several devices,
  is said with the names: "Already on MacBook Pro, iPad". Only for
  devices whose check is over.
- **A file with the same name and other contents** is one of the "new
  files" (it is sent). Under that card a quiet line says so: "2 of them
  have the same name as files on MacBook Pro but different contents.
  They’ll be saved with a number, like Beach (2).jpg." The words are
  the builder's; the design asks for the explanation and has no picture
  of it.
- **A device that is offline at the review** has a quiet note in its
  panel: "MacBook Pro is offline. We’ll check it when it connects and
  skip files it already has." No checkbox, and Send stays possible. Its
  card says "8 files", not "8 new files": nothing is known to be new.
- **A device that cannot check** has an amber note: "iPad can’t check
  for duplicates yet. Update File Syncer there. Files it already has
  will be saved as numbered copies." Where it has not said that it
  keeps folders either, the same sentence says both ("… yet and may
  save these files without their folders. …"): a device never has two
  warnings that overlap. The older line about folders stands alone only
  for a device that was asked or is offline.
- **While a device is asked** the button is off and reads "Checking…";
  **Edit files** and **Cancel** stay. (The design's picture has Edit
  files in the foot there.) A screen reader hears the sum and the
  button's words when they change, never each file of the check.
- **A file that changed between the check and Send**: "A file changed.
  We checked again — review and send."
- **Several devices** stand side by side from 760 points of width in a
  computer's window, two in a row; one under the other on phones and in
  a small window.
- **After Send.** What was skipped has its own group under the others,
  "Skipped · 5 — already on MacBook Pro"; a copy says "Copy" beside its
  size and, once it is there, "Saved as Coast (2).mov" (so does a new
  file that was saved under another name). The panel counts what
  travels ("0 of 3 sent"), and ends with "3 sent · 5 skipped", "3 sent
  · 5 copies saved" or "8 copies saved". A device that had everything
  has a green tile, "Nothing to send". The last line of a send to
  several devices says for each what was sent and what was already
  there. When every device said no the heading is "Transfer declined",
  with "Nothing was sent or copied."; the design's button "Edit
  selection" there is not built (the list is gone by then; **Resend**
  is there as ever).
- **A device that was away and came back before Send** says "Checking
  for duplicates…" while it is asked at the start of its send. One that
  is still waited for keeps its waiting words until it answers.
- **The question under Ask me first**, for a checked send: "Save 3 new
  files and 5 copies?" (or one of the two alone), the lines "New files
  12.0 MB", "Numbered copies 1.2 GB", "Already here · skipped 2", the
  files with "Copy" beside each copy, "Your original files will stay
  unchanged." (when something is copied or skipped), **Decline** and
  **Accept**. A sender that did not check is asked exactly as before
  ("Save incoming files?", **Save**).
- **The arrival's result**, for a checked send: "3 saved · 5 copies
  saved" and "5 already here — skipped"; each copy stands under the
  name it was saved with.

## Sharing into File Syncer on Android (2026-12-14)

The owner: "When I share a file on the phone, there are apps where I can
share it and I would like our app to be on the list and when we click on
it, it would be selected as if we selected it through the file browser
and then we just pick up the devices where we send and we send it. So
everything that can be shared should be shared."

### What was decided

- **File Syncer is in Android's share sheet for anything**: one thing or
  many, of any kind, and text (a link is text). It has the app's name
  and icon.
- **Shared files are picked files.** They take the road of the Files
  card: sent from where they are when the phone can read them there,
  else copied into the app's cache at once and cleared away like every
  copy made for sending. The review, the check for duplicates, the
  queue and the wait are the same.
- **Nothing is sent without Send.** A share only brings the user to the
  review (files) or to the box for texts (a text, already in it).
- **No device ticked: Home holds the share.** In place of the cards a
  panel says what is held ("3 files ready to send", or the name of the
  one file, with the size; "Text ready to send" with the text's first
  line), says to choose the devices, and has **Review** (on once a
  device that can be sent to is ticked) and **Cancel** (lets go of it
  and deletes the copies). With a device ticked already, the review or
  the box for texts opens at once.
- **No Direct Share** (a target per device in the share sheet): an idea
  for later, in `docs/open-items.md`.

### The activity arrangement, and why

A second activity, `ShareActivity`, is what the share sheet starts. It
has no screen (`Theme.NoDisplay`), reads what was shared, starts
`MainActivity` in the app's own task with it, and ends in the same
moment.

- **Why not the filters on `MainActivity`.** It is `singleTop`: the
  share sheet would start a second `MainActivity` inside the sharing
  app's task. The app has one Flutter engine for the whole process
  (`Engine.kt`), and an engine has one screen: the first screen would
  lose it, and Back would walk through File Syncer inside another app.
  `singleTask` on `MainActivity` would cure that, but changes how the
  app's one screen is started for everybody, the pickers and the
  notifications included, for the sake of one new way in.
- **What the arrangement gives.** A share while the app is closed starts
  it; a share while it is open brings its task forward as it is (the
  same process, the same pages, a transfer goes on) and tells it
  (`onNewIntent`). Back from Home goes to the app that shared. The
  recent apps show the app once.
- **The share travels in the launcher's own intent.** `ShareActivity`
  starts `MainActivity` with `MAIN` and `LAUNCHER`, as the launcher
  does, and puts the share into extras. A task made by any other intent
  is another entry in the recent apps for Android than the one the
  launcher made (seen on the emulator: two entries for File Syncer in
  `dumpsys activity recents`, with a first build that used an action of
  its own).
- **The leave to read goes along.** What the sharing app lets the app
  read, it lets `ShareActivity` read, for as long as that lives. The
  intent to `MainActivity` names the same addresses in its `ClipData`
  with `FLAG_GRANT_READ_URI_PERMISSION`, so the leave lasts as long as
  the app's screen; the copies are made at once all the same.
- **Not shared twice.** `MainActivity` takes a share from the intent it
  was made with only when it is made anew (no saved state) and not from
  the recent apps; the phone's part hands it to Dart once
  (`takeShare`).

### Builder's calls

- **A share is taken only when the app has started.** Android may tell
  Dart of a share before the settings are read; taken then, it found no
  key and no ticked device (seen on the emulator). The app asks for
  what waits once it has started, and listens from then on
  (`SendController.listenForShared`).
- **Before the device is set up, a share is held.** Copies are made at
  once; the panel is on Home when the setup is done. Nothing is said
  on the setup pages about it.
- **A share while a list is reviewed does not touch the list.** It is
  held on Home, and can be reviewed when the list was sent or given
  up. No question is asked. The same while a send is under way (the
  cards are off then too): the panel says "Another send is under way.
  You can review when it is over."
- **A second share takes the place of what is held**; the first one's
  copies are deleted. Adding to it would need a way to take single
  things out again on Home.
- **A text beside files is dropped**: apps that send both mean the text
  as a caption. A text alone is a text. The subject line an app adds
  (`EXTRA_SUBJECT`, a page's title) is not used: a link stays a link.
- **A shared text opens the box for texts with it and is then let go.**
  Leaving the box gives it up, as for a typed text. A text that was not
  sent before and waits in the box stays where it is. A text shared
  while the box is open with other words is held on Home.
- **What cannot be read is said**: "Couldn't read 2 files", with what
  to do; the rest goes on. With nothing readable, nothing is held.
- **Copying shows "Preparing files" only when it takes longer than 400
  ms**, with **Cancel**, which gives the whole share up and deletes
  what was copied. The page is the one of iPhone and iPad
  (`preparingRoute`).
- **What another app names is not trusted.** A path counts only under
  `/storage/` (the phone's shared storage); anything else is read
  through the app that shared it. Addresses of the app's own providers
  and files outside the shared storage are refused: an app could
  otherwise have the user send the app's own settings, with the key.
  A copy's name is made harmless (no way out of its folder, not hidden,
  not too long).
- **Held things do not outlive the app.** They are gone when the phone
  ends the app's process; the copies are cleared at the next start, as
  for a review.
- **The words** of the panel and of the note are the builder's, in
  three languages; a designer has not drawn the panel.

## The order of the devices on Home (2026-12-15)

The design "Device order" (the handoff `designs/latest/device-order/`
with its `GUIDE.md`, which is on the main branch and not on `tutorial`
yet) was built whole. **The owner was away and said to decide without asking:
everything under "What was decided for the owner" and "Builder's calls"
waits for their check.**

### What was decided for the owner

- **Everything in the guide is built**: hold and drag on touch (650 ms,
  then the tile lifts; a move before that scrolls), drag with a mouse (a
  plain click still ticks), the rim on the tile under the pointer and
  "Swap with …", the line "Order saved on … ." with **Undo** for six
  seconds, scrolling while a lifted tile is held near an edge, the hint
  before the first move, choosing two devices by tapping with **Done**,
  Help → **Reorder devices**, Alt with an arrow, Escape, a screen
  reader's actions and announcements, the line for an order that could
  not be saved with **Retry** and **Dismiss**, and less motion.
- **The order is kept in `local.db`**, in a table of its own (schema 4),
  by the circle's tag and the device's id: ids and places only. It goes
  with what is known of a circle (Reset encryption, joining) and a
  forgotten device leaves it. Whether the hint was already answered is
  not kept apart: an order that is saved for the circle means it was.
- **Until the first move the list is exactly as before** (online first).
  After it: the saved order, new devices at the end, nobody put first
  for being online or ticked. (Since 2026-12-22 the ticked ones stand
  first when Home opens: "Two devices to a row, and the ticked ones
  first".)
- **Nothing travels over the Wi-Fi.** `protocol/` and `receiver/` are
  untouched, and every device has its own order.
- **A move never touches the ticks**, the devices a draft or a send was
  made for, or a transfer under way.

### Builder's calls

- **A finger that rests on a tile no longer brings up the tile's whole
  name and when it was last seen.** The same rest now lifts the tile.
  The words still come up under a mouse, and a screen reader says them.
- **A device whose app was installed again joins at the end**, as the
  guide says, though its tick still passes to the new id as before. Its
  old place in the order is not handed on.
- **A device that is written down after the order was given is added
  to the saved order at once**, at the end. A device of version 1,
  which is never written down, stands last while it is found.
- **Undo is offered for 6 seconds, and for 30 where the system says the
  user needs more time** (a screen reader or switch control is on:
  Flutter's `accessibleNavigation`). The line about an order that could
  not be saved stays until it is answered.
- **After Undo nothing more is said on the line**; the order of before
  is saved, and the hint does not come back, because an order exists.
  If every device is forgotten the order is empty, and the list is as
  at the start, with its hint.
- **A failed write does not switch the database off for the order**,
  so that **Retry** really tries again. (The known devices go on in
  memory alone after a failure; that was not changed.) Without a
  database at all, the order is kept for this run and the line says
  "saved".
- **While two devices are chosen by tapping, no tile lifts**: a finger
  that rests and lets go has tapped. A device of version 1, which
  cannot be ticked, can be chosen there like any other.
- **Alt with an arrow works at any time**, not only while two devices
  are chosen. At the end of a row and where the row below has no tile,
  nothing happens.
- **A lifted tile is given up** by Escape, by the system taking the
  pointer, by a change of the window's or the screen's size, by the app
  leaving the front, and by another page coming over Home.
- **2026-12-15, after the owner tried it on real devices: the swap is
  shown before the tile is let go of.** The owner: the tile under the
  lifted one "does not react anyhow; it should be moving towards the
  place it is going to take". It did react (the violet rim, "Swap
  with …"), but the lifted tile, drawn as large as a tile right over
  it, covered the rim, and the words stand under the grid, where the
  hand is. Now the tile the lifted one is over travels (200 ms, eased)
  to the place the lifted one left; its own place, under the finger,
  is free and marked with a dashed violet rim drawn 3 outside it; the
  lifted tile's pale copy is not drawn meanwhile. Over another tile
  the first goes home and that one comes; over none, or given up, it
  goes home. Let go, the lifted tile comes down from where it was held
  and the other one does not move again. Only these two ever move.
  Less motion: nothing travels, the rim and the words stay.
- **The tile "under" the lifted one is the one whose place holds the
  middle of the lifted tile as drawn**, not the one under the pointer:
  the eye follows the tile, and a finger may hold it by a corner. The
  places are those of the grid as it stood when the tile lifted,
  wherever the tiles are drawn. A tile stays the one until the middle
  is half the gap beyond its place, so that a hand resting on an edge
  does not send it back and forth. The scrolling at the grid's edge
  still goes by the pointer.
- **The hint says "Hold and drag" on a phone or tablet and "Drag" on a
  computer**, by the kind of app, not by the pointer in use. Both
  gestures work everywhere all the same.
- **The line's height is not kept free when it is empty.** On a low
  screen the grid may show a row less while the line is there (the
  hint before the first move, the line after a move).
- **Help has the part at its end**, under what was there: "Arrange
  devices", two sentences, and **Reorder devices**. The design shows it
  as a sheet of its own; the guide asks to keep the steps, the film and
  the setup button, so it joined the page. It is there only when Help
  is opened from Home with two devices or more.
- **A screen reader's words** (the place "2 of 6", "… and … swapped
  places. …", "Move cancelled.", the two actions "Swap with the device
  before/after") and the two sentences in Help are the builder's, in
  three languages; the rest is the guide's.

## Auto-sync folders (2026-12-15)

**Taken while the owner was away; awaiting their check.** The owner
said to decide without asking. The design is
`designs/latest/auto-sync/GUIDE.md`; what the engine does is in
`docs/superpowers/specs/2026-12-15-auto-sync-design.md`.

### What was decided for the owner

- **Only a Mac, a Windows PC and an Android phone can be a source.**
  They have real paths the app can come back to. An iPhone or iPad
  only receives: the app cannot return to a picked folder there.
- **It works only while the app runs** (the Mac's menu bar, the
  Windows tray, Android while the receiving service keeps the app
  alive). No new background mechanism was built. It catches up at
  the start, when a device appears and when the app returns.
- **One way, adding only.** Nothing is deleted, edited or replaced on
  the other device; a second file of a name becomes `name (2).ext`
  (rule 8).
- **Who is asking is the sender's device id inside the circle's
  encrypted connection.** There are no keys for each device, so any
  device of the circle could name another's id. A permission guards
  against mistakes and surprises among one person's own devices, not
  against one of them turned hostile.
- **The change to what travels is added, not a cut**: devices from
  before keep sending and receiving by hand, and are never sent an
  auto-sync file (they do not say `sync`). All the same every device
  needs the new version for auto-sync, and they should get it
  together (rule 5).
- **After files arrive, each system offers what it can really do**:
  Mac: Notify me, Open folder, Save quietly. Windows: Show in app,
  Open folder, Save quietly (it has no notification, and does not
  pretend to). Android: Notify me, Save quietly. iPhone and iPad:
  Show in app, Save quietly.
- **The three tabs of the settings and Home's four cards stay.**
  Auto-sync is a row on Setup and a row on Receiving.
- **Starting auto-sync from the review of a send never sends the
  list**, and Back returns to it.

### Builder's calls

- **The pages find the engine through `AutoSyncScope`** above the
  app, not through constructors: eight pages and the settings, the
  review and home all need it.
- **"Needs an update" in Copy to**: a device of version 1, or one
  that is there now and does not say `sync`. A device that is away
  can be chosen; what it says is known when it is back, and the
  folder's details then say "Needs an update".
- **Another folder in the editor starts over**: New files only, no
  devices, a fresh count. A chooser that was closed changes nothing.
  A folder that has a rule already opens that rule: one rule for one
  folder.
- **The review counts the folder again** when it opens, so its number
  is the folder's now.
- **The question opens by itself as a page, one at a time, oldest
  first**, with buttons that wait a moment (as other pages that
  appear by themselves). It waits while the question about files
  sent by hand is open. **It does not bring a computer's window to
  the front and posts no notification**: a device whose app is not
  looked at shows the request on Home and in Incoming folders.
  Left without an answer, it does not come back by itself.
- **Home says "1 request waiting"**, not "Allow auto-sync?": the
  Russian for the latter does not fit a panel on a small phone with
  large letters.
- **The line in the app** ("3 files saved · From Pixel 8 ·
  Screenshots") stays until **Show**, the cross, or the next batch.
  It is a panel on Home and a line on the folder's details. On
  Android, which cannot show a folder, its tap opens the folder's
  details instead, and there is no **Show files**.
- **The Mac's notification** reads "3 files saved" / "From Pixel 8 ·
  Screenshots"; its click shows the folder, with no file selected.
- **A device's own actions** (Ask again, Stop copying to this device)
  are on a page that a tap on the device's row opens; taking a device
  out asks first.
- **"Open File Syncer to catch up"** is shown on an Android phone's
  folder details when "receive in the background" is off: then the
  app copies only while it is open.
- **Pages opened from the settings say "Settings" in their bar** and
  their own name as the page's title, as the other settings pages
  do; the design draws the name in the bar.
- **On the narrowest phone with the largest letters** a row's picture
  goes over its words, and a word wider than the whole row is drawn
  a little smaller, so that no word is cut.
- **A Mac that quits** stops auto-sync first and waits at most two
  seconds for it. **The app coming to the front** makes it look
  again, on computers too.
- **Words.** The guide's English is used as written; Russian
  ("автокопирование") and Serbian ("automatsko kopiranje") are the
  builder's. Everything says "files", not "screenshots".

### The owner's wishes after trying it (2026-12-15)

- **A small "i" says how auto-sync works**: on **Auto-sync folders**
  (Setup) and **Incoming folders** (Receiving), and at the end of the
  bar of the list, the editor, a folder's details, Incoming folders,
  an incoming folder's details and **Allow auto-sync?**. The owner
  missed an explanation on both sides. It opens a sheet on a phone
  and a box in a computer's window, with one text for the device that
  has the folder and one for the device that receives; an iPhone or
  iPad, which only receives, gets the receiving text on both rows.
  The receiving text says only what that system can do (no folder
  that opens on a phone, no other place on an iPhone or iPad, a
  message in the app where there is no notification).
- **The "i" is the app's own drawing** (`Symbol.info`, a circled i),
  as every other icon of the app, not Material's `info_outline`. It
  answers a tap on 48 × 48.

## Activity: the history of what was sent and received (2026-12-15)

**Taken while the owner was away; awaiting the owner's check.** The
design is `designs/latest/activity/GUIDE.md`; what is kept and where it
is written from is in
`docs/superpowers/specs/2026-12-15-activity-design.md`. Built: the
records and their writing, the pages ("The pages"), and sending again
from a record ("Sending again", at the end of this section).

### What was decided for the owner

- **Nothing new travels between devices, and the history never leaves
  the device.** It is made of what this device saw itself. What it
  cannot know without a change to the protocol it does not record and
  does not show (rule 5 stays untouched).
- **No end by age; the newest 2,000 transfers are kept.** An older one
  goes when a new one is written. 2,000 is years of ordinary use and
  keeps the database small; a limit by age would drop the one old
  receipt somebody looks for.
- **The history belongs to the circle**, like the order of the devices.
  **Reset encryption**, or joining other devices, removes the history of
  the circle that was left: an old record must not offer a retry to a
  device of another circle. Forgetting one device keeps its records,
  under the name it had; a retry to it is not offered.
- **No Pause and Resume, no "Waiting for Wi-Fi", no going on from the
  middle of a file.** The engine cannot do them, and the design's own
  note says to ship only what the engine can honour. A retry sends a
  file from its start.
- **Thumbnails are made from the file when it is shown.** Nothing is
  cached and the database holds no picture: no second copy of anyone's
  photos.
- **The history stays out of the Copy report, the log, notifications
  and every request to another device.** The log still names no file
  and no path.
- **A text is recorded as a fact**: when, which way, which device, how
  it went. Never its words, a piece of them, or the name of the file it
  travels as.
- **Received files are never hidden and never replaced** (rule 8): the
  history only says where they are, and under which name when a second
  one became `name (2).ext`.

### Builder's calls

- **One record for one thing the user did**: one **Send** to two
  devices is one record with an outcome for each file and device; two
  sends of the same files a minute apart are two. The result page's own
  **Resend** brings the same record up to date; a retry started from
  the history is a new record that names the one before.
- **A record appears when the thing is over**, never while it runs, and
  a send that still waits when the app closes leaves none.
- **A stopped transfer says "stopped" also when part of it got there**;
  "partial" is for the rest (one device has the file, another does
  not).
- **Everything was there already and nothing was sent: no record**, as
  the design says. A send to a device that was away at the review and
  then proved to have everything is recorded as "already there": the
  user pressed **Send**.
- **A decline is recorded when the user says no**, never when the
  sender gives up or the app closes the question.
- **Auto-sync shows what was copied, not what was tried.** A batch is
  recorded on the sending device when a device confirmed a file of it,
  and on the receiving one when it wrote a file. A batch that did not
  get through is tried again by itself and stands on the auto-sync
  pages; the history would fill with attempts otherwise.
- **Clearing the history clears only the history.** The ledger that
  keeps auto-sync from copying twice is another table and is not
  touched.
- **Whether a file is still there is looked at when the page shows
  it**, not stored: a receipt stays a receipt when its file was moved.
- **Search is over small letters kept beside the names**, so that it
  finds Russian and Serbian names whatever the case; SQLite's own
  comparison only knows Latin letters.

### The pages (2026-12-15, part A)

**Awaiting the owner's check**, with the rest of this section. Built:
the clock on Send, the list with its search and filters, the records,
the privacy page, Help's move. The retries came after it ("Sending
again", below).

- **Activity is a page over Home, on a phone and in a computer's
  window.** Home stays as it is under it (the devices, their ticks and
  order, where its list stands), and coming back puts the focus on the
  clock. In a wide window the word "Activity" stands beside the clock
  while the bar has room for it; it gives way before the word of
  Settings.
- **Help is in Settings now**, at the top right, on every section; the
  guide is a page over them, so the section stays. **Reorder devices**
  in the guide goes all the way back to Home. The guide has **View
  activity** where it was opened with a list of devices.
- **What is written while older rows are read waits until the list is
  back at its top.** The design asks that nothing on the screen moves;
  holding the new rows back is the way that cannot go wrong. A clearing
  shows at once.
- **A group opens by itself under a search, a device or a kind, not
  under Sent / Received alone**: the direction narrows the list without
  being a search for something.
- **"1 failed" counts files and devices together** (one file that did
  not reach one of two devices is 1), as the records count them.
- **Sizes are written as everywhere in the app** (megabytes with one
  decimal: "0.4 MB", not the design's "420 KB").
- **Serbian says "fajl"**, as the rest of the app, not the guide's
  "datoteka".
- **Opening a file: `open` on a Mac, Explorer on Windows; neither on a
  phone.** (Android got both the same day: "Sending again", below.) An Android phone and an iPhone or iPad have no **View
  file**; Android has no **Show in folder** either (an iPhone or iPad
  opens the folder in Files). Where a button would do nothing it is not
  there, and the place is written in the record instead. No Kotlin or
  Swift was added for it.
- **A record's picture is shown from the file when the record is
  opened**, also with **Show photo thumbnails** off: the setting is
  about the lists. Only what Flutter draws itself (JPEG, PNG, GIF,
  WebP, BMP) has a picture; a HEIC photo and a video have the sign of
  their kind.
- **After Clear history the empty Activity opens in place of the
  privacy page**; Back from it is Settings.
- **The filter is a page**, as the design draws it, with **Reset** in
  its bar; Back and Escape give the choices up.
- **What runs stands above the results as Home's own panels**
  (`HomePanels`), a problem of this device with them.

### Sending again, and a file opened on Android (2026-12-15, part B)

**Awaiting the owner's check**, with the rest of this section.

- **A retry opens the review, and is a new record.** No button of
  Activity sends. **Cancel** and Back come back to the record that was
  read, with the list, its filters and Home's ticks as they were. What
  is confirmed is a send like any other, written as a new transfer that
  names the old one (`retry_of`); the old one is never changed.
- **The button says who it is for.** "Retry for iPad only" (or "for 2
  devices only") when another device has the file; "Send again" when no
  device has it; "Retry N unfinished files" on a transfer, counting
  files, not files and devices.
- **A retry does not go to a device that is away.** The design asks
  that the final send stays off until the device is back. An ordinary
  send may be confirmed for an absent device and waits ten minutes for
  it; a retry from the history may not: the review says "iPad is
  offline. You can send when it is back.", looks for the device every
  five seconds, and turns ready when it is found. It sends nothing by
  itself then.
- **Where devices miss different files, one review lists every
  unfinished file for every such device, and the check for duplicates
  leaves out what a device has.** Exact pairs in one send would need
  the engine to carry a list of files for each device through the
  check, the plan it sends and the resend: too much to change in what
  moves files for a case that needs a stopped send to several devices.
  A file to one device, and a transfer in which every device misses the
  same files (the usual stopped transfer), are exact. A device that
  cannot check, or that has since lost the file, gets the file again,
  as a numbered copy at worst: nothing is replaced (rule 8).
- **A device that was forgotten gets no retry**, and the record says
  that it is no longer one of the user's devices. The history of
  another circle is not there at all.
- **Original unavailable.** A sent file whose original is gone, or was
  a copy made only for sending and did not get there, has **Choose
  original again**: the system's chooser, then the review. What is
  chosen goes under its own name; nothing is looked for by the old
  name. For a file that got everywhere it sends a new copy to the
  devices it was sent to. In the retry of a whole transfer such files
  are left out, and it says how many.
- **No retry for a text, for auto-sync, or for what did not arrive
  here.** Nothing of a text is kept; auto-sync tries again by itself;
  and what this device did not get only the sender can send: the record
  says "Ask the sender to send it again."
- **The old record keeps its button after a retry went well.** It says
  what happened then. Pressing it again opens a review in which the
  check finds the file there ("Up to date").
- **A declined send names the device that said no**; a device that did
  not answer has not declined.
- **Android: View file and Show in folder.** A file is handed to the
  app the phone has for it through the media store's address of it,
  with leave to read that one file; the folder opens in the phone's own
  file manager where it takes a folder so. No `FileProvider` and no new
  permission: the app already reads the shared storage. Files that
  arrive still open nothing by themselves on Android. An iPhone and
  iPad are as before.

## After 2.4.0: the clock's focus, and shared files that keep (2026-12-16)

The owner, after 2.4.0: the Activity button stays drawn as focused on
the Mac after a click; and files shared from another Android app open
the review with the devices that happened to be ticked, which cannot be
changed there, and Back loses the files.

- **The focus returns to the clock only when it was on it.** Opening
  Activity remembers whether the clock had the focus (it was reached
  with the keyboard); only then does coming back put it there. A click
  or a tap never puts the focus on a button, so nothing is drawn as
  focused afterwards. Settings on the computer still puts the focus on
  its button every time: not asked for, left as it is
  (`docs/open-items.md`).
- **Leaving the review of shared files keeps them.** Back, the system's
  Back, Escape and the review's **Cancel** put them back on Home as
  "ready to send" (`SendController.closeShown`, for a list whose
  `PickSource` is `shared`), with the copies made for sending. There
  other devices are ticked and **Review** opens the list anew. They are
  let go, and their copies deleted, by **Cancel** on Home, by a newer
  share, by sending, by "nothing to send" and when the app closes. A
  file taken out with **Edit files** is gone for good.
- **Change devices** stands on that review beside who the files are
  for, and does what Back does. Only for shared files.
- **Builder's calls.** A share that arrived while the older shared list
  was reviewed already waits on Home: leaving the older review then
  lets the older files go, as before, and the newer ones stay (Home
  holds one share). Files chosen inside the app are given up with
  their review, as before: the chooser is one tap away, and holding
  them would put a panel on Home that the user did not ask for. A
  shared text is as it was: its box closes with the text (`docs/open-items.md`).


## After 2.4.0: a Windows computer only asks; results go when the phone's app is left (2026-12-18)

The owner, with a photo of a Windows laptop: sending three pictures to
a phone that was not there at first, the window stood on "Searching…",
then Windows called it "not responding" and it had to be closed. "Fix
this the safest and the most reliable way." And: the results of what
was received stay on the phone for too long; seen, the app left, opened
the next day, they are still there. "When we close the app and reopen
it, we begin from the starting screen, and we can see anything in the
Activity if we need to."

- **Builder's call, on the owner's "safest": a Windows computer does
  not listen to announcements any more; it only asks**
  (`Search.onSystem`). This takes back, for Windows alone, half of the
  decision of 2026-12-07 ("Both"). Why: "not responding" means the
  thread of the window stands still. Every search, and every try of a
  send that waits (one every three seconds), started and stopped the
  system's listener through the plugin `bonsoir_windows`, whose stop
  runs on that thread and can stand still for ever
  (`docs/lessons.md`, "Windows: the announcement listener"). What asks
  is Dart alone and cannot hold the window. **The cause is the best
  explanation found by reading, not something that was caught in the
  act** (`docs/open-items.md`). The price: on Windows a device is found
  only in the computer's own block of 256 home addresses, a version 1
  device is not listed as "update there", and a send that waits looks
  for a device at a new address at most every 30 seconds (at the
  address it had, every 3 seconds, as before). Windows still announces
  itself, so the other devices find it as before. **Check connection**
  on Windows still listens once when it is run: it is rare and asked
  for, and its report would say less without.
- **Owner's rule: a result is for the time the app is open.** When the
  phone's app leaves the screen, what is over is put away as if it had
  been closed: the page of an arrival that ended and what Home says of
  it (also of one that did not all come), what was done with the last
  text, the page of a send that ended, "delivery incomplete", the line
  of the last auto-sync batch, and a notice with no send behind it
  (`AppController.leftScreen`, `SendController.leftScreen`,
  `SyncNews.dismiss`, from `phone_main.dart`). Activity keeps what was,
  with **Send again**.
- **Builder's calls there.** "Left" is the moment the app is off the
  screen, with no time to wait: a rule with a number of minutes in it
  cannot be seen by anybody. So a look at another app and back also
  starts on Home. What is still going stays: files that arrive, a send
  that runs or waits, a list of chosen files, what another app handed
  over, a question. What ends while the app is away is there to see on
  the way back, once, and goes with the next leaving. A received text
  that was not answered stays: nothing else keeps it. Only on phones
  and the iPad; a computer's window is as it was (not asked for).
  These pages earlier "stay until closed", and an arrival that did not
  all come stayed "until something newer ends": on a phone that is over.

## Logs that can be copied (2026-12-18)

The owner, before the test of the Windows fix: "let's have the logs
somewhere which would log everything we might need to debug the problem:
scans, announcements, devices, sends. The only thing which should be
there is a copy button for a selected period: last hour, last 24 hours,
last week. Users would just copy it and send it through some private
messenger."

- **Settings → App → Logs** opens a page with what the log holds and
  three buttons: **Copy the last hour**, **the last 24 hours**, **the
  last week** (`logs_page.dart`). Each copies at once and says how many
  lines. Nothing else: no list on the screen, no sharing, no clearing.
- **Kept in files, a line at a time** (`Journal` in `journal.dart`):
  one file for each day beside the settings, deleted after eight days,
  at most 2 MB a day. Each line is written the moment it happens, not
  gathered first: after a freeze the last lines are the ones wanted.
- **What is in it:** everything the report of **Check connection** had
  (`EventLog`), and lines only the log gets: the app's start with its
  version and system, leaving and coming back to the screen, each
  direct asking (how many addresses, how many answered), announcing
  (starting, came back, findable or not, stopping, stopped: a plugin
  call that never returns leaves the first line without the second),
  each send as it is queued and each try of it with its steps (what
  the search gave, each address asked and its answer, the check at the
  start, how the files went, how it ended), a device taken for offline,
  reached again, or speaking to this one, each request that comes in
  and its answer, a text that arrives, errors nobody caught with the
  first frames, what the app's parts report (`log`), and **"The app
  stood still for N s"** when its clock was more than three seconds
  late (`StallWatch`).
- **Builder's calls.** The same privacy as the report: device names and
  local addresses; no file name, no text, no key, no digits, and every
  line goes through `EventLog.scrub` again. One gap, said on the page
  only as "no texts, keys or codes": a line of an error or of `log` may
  hold a path. Tries of a waiting send that go the same way are counted,
  not written (one every three seconds for ten minutes would be 200
  lines). A copy is at most 200 000 characters, the newest lines, with
  the number of older ones left out: a phone's clipboard takes about a
  megabyte and no more. The report of **Check connection** is as it
  was: the new lines do not go into it. Auto-sync and the updater write
  only what they report through `log`.

## A device that wakes up between the check and the request (2026-12-18)

Found through a test that failed now and then. A send to a device that
was not there at the review checks for duplicates when the send starts.
When the device was silent to that check and a moment later took the
request (a phone whose app is just being opened), everything was sent,
also what it had, and saved as `name (2)`.

- **Builder's call:** such a request is taken back, and the device is
  checked once more; what the check finds then is what goes
  (`SendRunner.run`, the loop around the check and the request). When
  it is silent to the check again though it takes requests, everything
  goes, as before: a device that can never be checked must still get
  its files. With **Ask me first** on the other device its question may
  open and close once.

## A received file shows itself and opens; ticking looks again (2026-12-18)

The owner, after the test version 2.4.1 worked on the laptop, the Mac
and the HONOR. On the page of an arrival a picture is "just a
placeholder; I wanted a real picture there, because it's already
downloaded, and it should be clickable as in the Activity" (or the
arrival could lead to its Activity record). And: "I turn off the Wi-Fi
on my phone and still the laptop displays it as active, so I need to
click rescan. When we select or deselect devices, we would silently
rescan with a debounce of 5 seconds."

- **A file that is saved shows itself small on the page of its
  arrival, and a tap or a click opens it** with what the system opens
  it with (`_Row.path` in `controller.dart` → `FileView.source` →
  `FileLineView.source` and `.onOpen`; `ArrivalDetail._open`). On
  phones and computers: the page is the same. A film, a PDF and the
  rest keep the drawn picture, as everywhere, and open as well. Where
  the system cannot open it, the file is shown where it was saved.
- **Builder's calls.** The page stays, and is not replaced by the
  Activity record: it is where the files are while they come in, and
  the record is written only when all is over. **Show photo
  thumbnails** (Settings → App → Privacy) also decides here: off, the
  picture is the drawn one. A file is shown from the folder that is
  set when it is saved; the end of the arrival puts that right where
  the receiver saved it elsewhere. The page of a send still draws its
  pictures: not asked for.
- **Ticking and unticking look for the devices again, without a
  word, five seconds after the last tap** (`SendController
  ._searchAfterTouch`, `touchSearchAfter`): five taps make one search.
  After the taps, not at once: a search that ends sorts the rows anew,
  and they must not move under the finger.
- **Builder's call: a device that is ticked is also asked at once,
  alone, whether it is there** (`checkChosen(only:)`, the question the
  app already asks when the user is about to send): it answers or is
  offline within about two seconds, long before the search. Only this
  is certain on a Mac and a phone, where a search may still list a
  device by an announcement the system kept.

## Results also go when a computer's window is closed (2026-12-18)

The owner, with the test version on the Mac: "I still see a lot of
notification messages when I reopen the application on the MacBook; my
request was: if I saw it once, then after reopening I should be on the
homepage." The rule of "Results go when the phone's app is left" was
built for phones alone, as "not asked for" on computers. It is asked
for.

- **A window that is hidden** (closed: the app goes on in the menu bar
  or beside the clock) puts away what is over, as a phone's app that is
  left does (`_DesktopWindowState._visible` in `window.dart`:
  `SendController.leftScreen`, `AppController.putAwayResults`,
  `SyncNews.dismiss`). Who opens the window again is on home.
- **Builder's call: not when another program is only in front of it.**
  A window that is still on the screen has not been left: a result in
  it can still be read beside the other program. What is still going
  stays, and what ends while the window is closed is there when it
  opens, once, as on a phone.

## Pictures on the page of a send, and in Activity's list (2026-12-18)

The owner, with the second test version on the phone: the page of a
send "still displays placeholders instead of the real pictures"; and in
Activity's list "we could show the mini pictures below as the last
line, small thumbs, not clickable, so you can see what exactly you sent
without going in. Same with receiving."

- **The page of a send draws each picture from the file that is
  sent**, from the first moment, and a tap opens the file
  (`_Row.path` in `send_controller.dart`, `fileGroupsOf`).
- **A copy made only for sending is drawn and not opened**
  (`FileView.opens`). Pictures chosen with Android's media picker are
  such copies: they lie in the app's own folder, where no viewer reads.
  Seen on the test phone on 2026-12-18: the tap did nothing. A file
  chosen where it lies (a computer, Android's **Files**) opens.
- **A copy made only for sending is kept while the page of its send
  is on the screen**, also when all of it went; it is deleted when the
  page is closed or left (`SendController._release`). Before, it was
  deleted the moment everything had arrived, and the page would have
  had nothing to draw. The page goes when the app is left, so no copy
  stays for long.
- **A closed transfer in Activity's list shows what it held** under
  its words: the first five files, each as Activity draws a file (a
  photo that is still here as itself, anything else as the sign of its
  kind), and "+N" for the rest (`ActivityThumbStrip`). Only to look
  at: a tap anywhere opens the transfer, as before. An open transfer
  lists its files and shows no strip; a text has none. **Show photo
  thumbnails** decides here too.

## Activity: a tap opens, the arrow lists, the same for every transfer (2026-12-18)

The owner: "why is there a different logic in the activity: when I have
more than one photo, I can expand it right in the list, and when it's
just one, it always goes inside the separate view. If you click on the
arrow it expands in the same list. If you click on the item itself, you
go inside to the detail page."

- **A tap on a transfer opens what is written of it**: the record of
  its one file or of its text, **Transfer details** for several files
  (`_tap` in `activity_page.dart`).
- **The arrow at its end is a button of its own** (44 wide, as high as
  the card): it lists the files under the transfer, in the list, and
  puts them away again (`_toggle`). A transfer of one file has it too.
  A text has nothing to list and keeps the arrow that points forward.
- **Expand all** of a day now counts every transfer that holds files.
- A search still opens groups of several files by itself; a transfer of
  one file stays closed until its arrow is tapped (its one name is in
  its words already).
- This leaves the Activity handoff (`designs/latest/activity/GUIDE.md`),
  where a tap on a group's header opened it: the owner's word is later.
  The pictures there show the old behaviour.

## Files dragged onto a computer's window (2026-12-19)

The owner: "I can drag and drop files into the area of the application
on desktops, and they would be considered selected. The whole area, if
we are on the main screen, only on the main screen."

- **The whole of Home takes dropped files and folders**, bar included,
  and lists them on **Review before sending**, as the card **Files**
  does: a folder as its files (`dropToSend` in `widgets.dart`). With no
  device ticked it says to choose one.
- **Nothing else takes them**: not Settings, not a page over the window
  (a send, Activity, a question), not the first start without a key,
  not while a send runs (the cards are off then too). The system is
  told (`accept`), so the pointer shows "not here" instead of taking
  files that go nowhere (`DropZone` in `file_drops.dart`).
- **While files are held over Home a hint lies over it**: "Drop the
  files here to send them".
- **Home says that it takes them**: a frame of dashes with the arrow
  into a tray and "Or drag files and folders into this window"
  (`DropInvite` in `recipients.dart`) fills the room Home leaves free:
  beside the devices (two columns) it stands under the cards down to
  the window's foot, in one column between the devices and the cards.
  First it was one line under the cards; the owner: "not just one line
  beneath the icons … if it's one column then in the whole free area".
  It lies over the page and takes no room of its own
  (`_findZone` in `desk_home.dart` measures the free room after each
  frame in which something changed its size); with less than 44 of
  room it is not shown, and the hint while files are held over the
  window is all there is. The owner: "make
  sure that there is this generally known icon shown in the main area,
  so it's instantly clear that you can drag and drop there." Only where
  the system can hand over dropped files; never on a phone.
- **Written in the app's own native parts**, on the channel
  `screensync/drops`: the Mac's window registers for files itself
  (`Drops.swift`, `MainFlutterWindow`), Windows gets an `IDropTarget`
  on the window (`drops.cpp`). The plugin for this (`desktop_drop`)
  could not be used: its version 0.9 needs Flutter 3.47.7 (the Mac has
  3.47.6), and 0.8 wants an older `dbus` than `wakelock_plus` does.
- **A dropped path is not checked for being there**, as a chosen one
  is not: the send says that it is gone.

## Change devices on the review itself (2026-12-19)

The owner, about files shared into the phone's app from another app:
"the devices where you send it are pre-selected, you cannot change
them … when we are on this screen it should be possible to add or
remove the devices, but at least one should be there, on this screen
Review before sending probably that's the best option."

- **Change devices** stands on every review now, whatever the files
  were chosen with (it was there only for shared files, and it left the
  review: the files then waited on Home until devices were ticked and
  **Review** pressed again; the owner did not take that for a way to
  change them).
- **It opens the devices inside the review**: every device of the
  user, the ones that are away too, with a tick on those the list is
  for. **Done** is off with none ticked. It makes the same files a list
  for the ticked devices, checked anew
  (`SendController.changeDraftTargets`); copies made for sending are
  kept. **Cancel** and the way back leave the list as it was.
- **The ticks on Home follow**: what is chosen is the same everywhere.
- The way back from a review of shared files still leaves them waiting
  on Home, as before.

## Sharing by link (2026-12-19)

The owner: "one single file I want to share with another person on the
same Wi-Fi network, but those devices weren't added to my circle … send
this link and this link would be opened through the app or directly in
the browser … also with the pin code." The design:
`docs/superpowers/specs/2026-12-19-share-by-link-design.md`.

**It was put to the owner first**, because it goes against two of their
rules: a link for a browser "is not wanted" (2026-12-06, for security)
and "No, I don't want to send to friends" (2026-12-10). They lifted both
for this one feature: "Yes, let's implement it the way you recommend it.
So, 1 hour max, 5 attempts, 1 time code. I'm not sure about QR code
though, I think just the code is enough, so in that case users would
share the link and share the code in some messenger."

### What was decided with the owner

- **A browser, not another copy of the app**, opens the link: the other
  person installs nothing. Opening it in the app may come later.
- **The files are sealed although the page is plain HTTP.** A browser
  shows a whole page of warning for a certificate that is not from a
  known authority, and a device in a home has no other. So the link
  carries a key after the `#`, which browsers never send, and the page
  unlocks the files itself. Who listens on the Wi-Fi reads
  neither the files nor their names nor the code. Who can *change* what
  travels could hand out another page: said in the README, not hidden.
- **One hour, five wrong codes, a new code each time**, and always a
  code. No QR code.
- **Only what was chosen.** The owner's first thought was a folder that
  is open to everybody; what lies in one is still open long after it was
  forgotten.
- **Nothing between one's own devices changes** (rule 5): another port,
  another key, and devices of older versions are not touched by it.

### Builder's calls

- **By link** stands beside **What to send** on Home, not among the
  cards: it needs no ticked device, and works while the cards are off.
  It is also a row on **Review before sending** and a button under files
  that another app shared, so that nothing has to be chosen twice.
- **An "i" beside By link says in short how it works** (the owner, the same
  day: "this by link should have an information icon … a pop-up on the same
  page, which shortly but clearly and simply explains you how it works.
  Mentioning the limitations and requirements such as it has to be on the
  same Wi-Fi network. And how does it differ from the usual files?"). Five
  points in a box over the page: what to do, how it differs from sending
  to one's own devices, the same Wi-Fi, this device stays on, one hour and
  five tries. The same sign is in the bar while files are chosen for a link
  and while one is open. It looks and opens as the "i" of Auto-sync does.
- **The code works until the link closes**, also a second time. People
  open a link in the messenger's small browser first, where a download
  often does not work, and then again in their real one. "One time"
  means that no other link ever has it.
- **One link at a time.** A second one asks before it closes the first.
- **A wrong code counts only from somebody who has the link.** Who only
  finds the port cannot use up the five tries, and is told nothing.
- **The page says until when it works** ("Works until 13:05"), not how
  many minutes are left: a clock that counts down redraws the page every
  second for an hour.
- **What is on its way when the link ends by itself may finish,** at the
  hour and at the fifth wrong code alike: else somebody who only has the
  link could cut off the one who has the code too. **Stop sharing** cuts
  everything off.
- **A link that gave everything and then ends while its page is closed
  goes by itself.** One that nobody used stays, and says why it is over.
- **On Android the app's service keeps it going** with the screen off
  and the app closed, also when **Receive when closed** is off: the
  notification then says "Files are shared by link" and goes with the
  link. A Mac is kept from falling asleep. Windows is not, and an iPhone
  or iPad shares only while the app is on the screen: the page says so.
- **An update of the app waits** while a link is open.
- **The phone's share sheet leaves File Syncer itself out:** a link sent
  to the app that shares it helps nobody.
- **Activity has one record for a link**, "Sent by link", with the files
  somebody took; nobody's name, since none is known, and no **Send
  again**. A link that nobody used leaves none.
- **The log says that a link opened, was used and ended**, with the
  numbers of files and bytes. Never the link, the code or a name.
- **The link holds half a key, not a whole one** (2026-12-19, after an
  independent review). At first it held the key that sealed everything.
  Then somebody who got hold of the link, and listened on the Wi-Fi while
  another person typed the code, could read the code and the file: just
  the one whom the code is there to stop. Now it holds the public half of
  a pair made for the link, and each visit brings a half of its own
  (X25519; the rest as libsodium's `crypto_box` has it). It also means
  that what somebody recorded stays shut when they get the link and the
  code later: the secret half is gone with the link. The link is as long
  as before. The price is 8 KB more in the page and a few milliseconds a
  question.
- **A question says what it asks** (2026-12-19, after a second review).
  Each is sealed for the path it goes to. Before, somebody without the
  link who kept a page's questions for files from arriving, and recorded
  them, could bring five of them to the device as codes: five wrong ones,
  and the link was closed for good.
- **Four files come at once, the others wait and say so** ("Waiting for the
  others to finish…"). A browser opens six connections to one device and
  keeps the rest waiting without a word: with eight videos the last two
  said "The connection broke" before they had begun (the same review).
- **A file that has come is saved by itself only when the page was touched
  since the last one was;** else it says "Almost done. Press Save."
  (2026-12-19). Eight files, all pressed at once, in Chrome on an Android
  emulator: Chrome saved the first, asked "… wants to download multiple
  files" about the others, and after **Allow** one or two of the eight
  were nowhere, in four tries out of four, while our page said
  "Downloaded". It is Chrome's own fault (of several saves that start in
  the same instant it forgets one), but the person loses a file and
  believes the page. One save for each touch is what a browser allows
  without asking, so the question does not come at all; three tries out
  of three brought all eight. The price is a second press for files that
  arrive after the last touch. A ZIP of everything would need one press
  only; on a phone it is one more thing to unpack. Not built.
- **`@noble/ciphers` in the page, our own XChaCha20-Poly1305 in Dart.**
  A browser has no `crypto.subtle` on a page without HTTPS. The packages
  for Dart seal 13 to 24 MB a second, ours about 190, which is faster
  than the Wi-Fi; it is held to the published test vectors, to 200
  random cases of `pointycastle` and to what the page opens.

## Recent files (2026-12-19)

The owner: "usually when you need to transfer something, most likely
it's recent files, and it could be anything: photos, documents, files,
videos … let's also have another one which is recent files, and it would
open maybe our own browser … showing only recent files, and that's it.
So think where it's best to put and you can implement it straight away."
The design: `docs/superpowers/specs/2026-12-19-recent-files-design.md`.
All of what follows is the builder's call.

- **A wide, low card over the others.** It is the way used most, so it is
  the first; the four cards keep their places, and nobody's thumb has to
  learn them anew. What it costs: the four are a little lower (88 instead
  of 103 high on most phones), and no phone shows a row of devices less
  than before. In a computer's small window, where the cards are one row,
  it is the first of them and says **Recent**.
- **A page of the app, with ticks, that goes on to the review.** The
  files are not sent from the list: they go through **Review before
  sending** as from every other way of choosing, so duplicates and
  devices are seen there as always.
- **Recent is when a file came or was last changed, whichever is later.**
  A photo another device sent keeps the date it was taken, and is still
  what one looks for. A date in the future (a camera with a wrong clock)
  counts for nothing: such a file would be on top for years.
- **The 300 newest, under their days, and nothing to filter or search:**
  "showing only recent files, and that's it".
- **Left out is what nobody sends:** hidden, empty, half-written and
  temporary files, WhatsApp's nightly backups, the logs a Xiaomi phone
  writes into its own folder (one stood on top of the list there), what
  lies inside a Mac's programs and photo libraries, and folders of source
  code.
- **Android's media store is asked, a computer looks itself.** The store
  knows every file of the shared storage at once, by both dates. Neither
  macOS nor Windows has such a list for other people's programs
  (Spotlight can be switched off, and leaves folders out); looking into
  seven folders takes half a second for 50,000 files. It is done when the
  page opens, in an isolate, and nothing is kept of it.
- **A Mac asks for Desktop, Documents and Downloads, once each,** at the
  first use. A folder that was refused is named under the list; the rest
  is there.
- **A long name takes two lines and loses its middle**
  ("Screenshot_2026-11-20-…labs-edit.jpg"). A real phone's list is half
  screenshots, and whole their names took three lines each, so that five
  files were in view instead of eight. The picture beside it and the end of
  the name say which it is. The review still shows every name whole.
- **The page looks again when the app comes back** and keeps the ticks:
  whoever leaves it for a moment has often just made what they want to
  send.
- **None on an iPhone or iPad:** iOS gives no app a list of files. The
  card is not there, rather than one that says so.
- **The twelve seconds a look may take do not run while macOS asks.** Its
  questions come in the middle of the first look; whoever took their time
  with them got an empty list (found by the second review, shown in a
  test; not seen on a real Mac).
- **The heading over the devices no longer jumps at the first tick**
  (found while the card was measured). In Russian and Serbian the count
  and **Select all** moved to a line of their own only once a device was
  ticked, and pushed the tiles down 30 to 40 px under the finger. Where
  they stand is now decided by the widest words they can ever show.
- **The list stays until the review lies over it.** As first built it
  went, and then the review came: Home shone through for a moment
  (seen in a film of the emulator's screen).

### Full size, squares and small pictures (2026-12-19, later that day)

The owner: "this icon for expanding it. I must be able to click it and see
it's in the full size, because otherwise it's hard to see what it is", and
"probably we want to make it two views, like squares, two in a row, and
like this list." How is the builder's call:

- **A tap on a file still ticks it; the sign with the two arrows shows
  it.** Ticking is what the page is for, and is done more often.
- **It opens inside the app, over the whole screen,** not in another app:
  one comes back to the same place with the same ticks. A finger (on a
  computer an arrow) goes to the next file, and **Select** ticks from
  there, so that one can go through the day's pictures and choose while
  looking. Dark in both looks, as pictures are looked at.
- **A film stands at its first picture until it is pressed,** and then has
  its sound: it was opened on purpose. It stops when the app is left.
- **A picture is read at 4096 dots at most,** and can be brought near
  eight times. Whole, a photo of 108 megapixels would take 430 MB of a
  phone's memory.
- **A file the app cannot show has Open in another app.** On a Mac a
  document shows its first page, with the same button under it.
- **Squares are two in a row on a phone and three in a computer's window**
  of the usual size (as many as are at least 180 wide). The list is what
  one finds first; what was chosen is remembered on that device.
- **Films show a picture of their own** where files are listed, also in
  Activity, on the review and in a link. Nobody asked for it, but in
  squares five films were five times the same drawing. The system makes
  the picture; the app keeps nothing of it on the disk.
- **A document's first page only in squares and in full size:** in a list,
  44 wide, it is a white spot, and the drawn sign (**PDF**) says more.
  Nothing of it on Android: there a page could only be drawn inside the
  app itself, by a program that would then open files from the internet
  which nobody has pressed. On a Mac and on Windows that is done outside
  of the app, as for Finder and Explorer.

## A device that is there and slow is not offline (2026-12-19)

Found by chance, while Recent files was tried on the Android emulator: the
Mac beside it was shown offline in some searches, though it answered the
same question from a terminal 25 times out of 25, within about a tenth of
a second. The app was started ten times in a row and its own log read for
how the check of the announced Mac ended. The published 2.5.0 proved it
in 3 of 9 checks, the version with this change in 10 of 10.

- **The cause:** the half second that an address gets to take the
  connection had counted the TLS handshake as well since 2.0. It is meant
  for the addresses that belong to nobody, hundreds of them, each of which
  costs all of it. A device takes the connection at once, but the
  handshake needs both devices' hands, and an app that has just started is
  busy with its first pictures and 128 questions for longer than that.
- **Now the half second ends when somebody takes the connection**
  (`reachTimeout`, in `startTlsConnect`). The handshake and the answer have
  the rest of the question's two seconds. An address without a device
  costs what it did.
- **An announced device has the two seconds for the connecting too:** it
  says that it is there, and is one, not hundreds. A packet lost on the
  Wi-Fi is sent again only after about a second.
- **What it costs:** an address that takes the connection and then keeps
  TLS waiting holds its place for two seconds instead of half a second.
  Only something hostile in the home network is likely to do that. 200 of
  them would hold up the check of a newly announced device for 25 seconds
  (it was 6); the asking of every address does not wait for those places,
  and finds it anyway.
- **Sending is as it was:** three seconds for the connecting and the
  handshake together.

## The newest text is on top, and old ones go (2026-12-21)

The owner sent a text to the Mac and no window came. They opened the app
by hand, saw yesterday's text, copied it by mistake, and found the new one
only after closing it. "If some text is coming, even if you did not hide
previous ones, we need to show the latest, the freshest ones first … but
preferably just hide expired."

- **What the Mac's log says of it:** the older text was two hours old,
  not a day; it had brought the window forward, the new one had not. So a
  time limit alone would not have helped: the order is the repair.
- **The cause:** texts were shown one at a time, the oldest first, and
  each waited until the one before was closed. What brings the window
  forward, or announces a text on Android, is part of showing it: a text
  that waited did neither. One forgotten page held up all that came after.
- **Owner's rule: a new text is shown at once, over any that is open.**
  The window comes forward, or the notification is given, for each. This
  replaces "shown one at a time".
- **Owner's rule: an old text goes by itself, after twelve hours**
  (`kTextStays`; proposed by the builder, "12 hours is okay"). Nothing else keeps a text (Activity says
  only that one came), so the time has to outlast a night. The price: a
  text that nobody saw for twelve hours is lost, though its sender was
  told that it arrived.
- **Builder's call: a text that was copied or saved goes when a newer one
  comes.** It is somewhere else already. One that nobody touched waits
  under the new one, and Close shows it.
- **Looked over every minute while a text is open**, when one comes, and
  when the app comes back to the screen; not by one timer for twelve
  hours, because timers stand still while a computer sleeps.
- **Close on a text that came over another acts after a moment** (0.6
  seconds, as on the question about files): the press may have been meant
  for the older one, and a closed text is lost.
- **On Android there is one notification, for the newest text**, because
  its **Copy** copies the text on top. When that one was dealt with from
  the notification, the older one that still waits is announced again.

## A scroll bar stands beside what it scrolls (2026-12-21)

The owner, with a picture of the bar over the device tiles on the Mac:
"When there is a scroll, it overlaps with the items. Scrolls should be
separate."

- **Owner's rule: a bar has a place of its own** (`kBarLane`, 12, in
  `own_bar.dart`: Flutter's bar on a computer is 8 wide, 2 from the edge).
  So for the devices on Home, the device tiles and the left column of a
  transfer's page, its list of files, the box a text is written in, and
  the boxes in the middle of the window. The other lists already kept
  that much free.
- **Builder's call: on Home the bar is in the gap beside the tiles**, and
  its room is there whether they scroll or not. So the tiles still end
  where **Select all** and **Search again** do, and nothing moves when
  one more device comes.
- **There were two bars over each other** on the devices and in a
  received text: Flutter gives everything that scrolls on a computer a bar
  by itself, beside the app's own. `OwnBar` leaves one.

## Two devices to a row, and the ticked ones first (2026-12-22)

The owner, from the HONOR, with a screenshot of one device taking the
whole row and "1–1 of 5": "One device takes so much space here … 2 at
least could fit here, maybe even 3", and "I just don't want the
situation when we don't see the devices where we sent."

- **The cause was a name, not the screen.** Tiles get fewer to a row
  where a word of a tile would be cut in two. One device of the circle
  was named like a Windows computer is by itself, one long word with
  hyphens and letters and digits; Flutter cuts no such word, so the whole
  grid went down to one to a row, on the phones and on the computers.
- **Builder's call: below three to a row, the codes in a name have no
  say** (`nameWords` in `recipients.dart`): a piece with a digit, a
  hyphen, an underscore, a dot or a slash in it, or of more than 12
  letters. Such a piece is cut where it has no room, on the name's two
  lines. The real words of a name, the app's own words and large text
  still make the tiles fewer, as before (with text twice as large
  "MacBook" still is not cut).
- **Owner's choice, of three offered: the ticked devices stand first
  each time Home opens** (`SendController.homeOpened`), offline ones too,
  then the others in the order they had (online first, or the user's
  own). A tick or untick after that moves nobody, so no tile jumps from
  under a finger. This changes "nobody put first for being ticked" of
  2026-12-15.
- **Home opens** when the list is first shown, when a page over Home
  closes, when a phone's app comes back to the screen, and when a
  computer's window is shown again after it was closed. **Builder's
  call:** not when a shown window only becomes the active one: the click
  that makes it so could land on a tile that has just moved.
- **A move saves the list as it was seen**, ticked ones first, and the
  moved device then stays where it was put until Home opens again.
- **Tried and taken back the same day: a phone's grid filling the free
  room.** The owner asked for it ("we could see more than the first row
  … maybe the second row wouldn't be visible completely, but at least
  half"); built so (as many rows as fit, the next one cut at its foot
  when half of it had room). Seen on the Xiaomi, the owner said: "now I
  don't like how it looks. A little bit messy. Too much information …
  let's get it back how it was. So we just see the first row of the
  devices. With the scroll." So the grid shows whole rows only, as
  before, and on a phone of the usual size with the line about offline
  devices and the hint that is one row. The room under it stays empty.

## Nothing searches in the background (2026-12-22)

The owner, with a screenshot of the HONOR's System Manager ("Power-
intensive app found: File Syncer is draining battery by frequently
refreshing in the background"): "Why do we scan anything in the
background? … If you look for new devices, then I think it only makes
sense when you open the app. Not when it's closed." Answered "yes" to
both changes below.

- **What the HONOR's battery record showed** (`dumpsys batterystats`,
  1 h 45 min after the app was started): about 5 s of processor time,
  a Wi-Fi multicast lock held for 1 h 10 min without a break, and
  10.8 MB sent in about 10,900 packets with nothing sent by the user.
  The phone itself did not search: its search every minute runs only
  while its app is on the screen.
- **The lock was the announcing library's**: `bonsoir`'s Android part
  takes a multicast lock when announcing starts and gives it back when
  it stops, so for as long as the phone is ready to receive (Android's
  own discovery service then held one as well). **Changed: announcing
  takes no lock**, in our own copy of that part
  (`app/third_party/README.md`). Android answers for an announced
  service by itself, and the computers also ask every address directly.
  Seen on the Xiaomi: neither lock is held any more; dozing with the
  screen off, it was found by the Mac's `dns-sd` and took a text
  ("Text from …" came up).
- **The traffic was the computers'**: a computer's window searched every
  60 seconds while it was shown, also behind other programs, and each
  search asks every address of the network and checks each device it
  finds. The laptop had searched 113 times that day. **Changed: a
  computer searches when its window comes to the front and on Search
  again**, not every minute. A device that leaves stays on the list until
  then; one a send goes to is checked when the send is made, as before.
- **A phone still searches every minute while its app is open** (on the
  screen, used): that is "when you open the app".
- **This returns to the first decision** ("Builder's call: battery
  first. No permanent wake lock and no multicast lock"): the lock had
  come back with the announcing library. A HONOR with its screen off
  still takes no connection at all, with or without it
  (`docs/open-items.md`, "The phone in the background").


## No access to all files on Android, and no Recent files there (2026-12-22)

The owner wants the app in Google Play. Google gives the permission for
all files (`MANAGE_EXTERNAL_STORAGE`) only to the kinds of apps on its
list, and sending files between devices is not one of them; the page
Recent files cannot be without it. The owner: "since, anyway, we cannot
avoid requesting all access to the files, then we can remove it now and
also remove the recent files as well, since it's not gonna work." So it
is an **owner's rule: the Android app asks for no access to all files,
and has no Recent files.** A computer keeps Recent files. All that
follows is the builder's call.

- **Since Android 11 the app asks for no storage permission at all.** It
  saves what it receives by a path, as before: Android lets an app make
  files of every kind in `Download` and `Documents` and in the folders
  inside them, and read and change the files it made itself. Up to
  Android 10 a path into the shared storage needs the old permission
  (`WRITE_EXTERNAL_STORAGE`, declared up to API 29, with
  `requestLegacyExternalStorage`), which the first screen asks for as it
  asked for the other one. Not seen on such a phone.
- **What the app sends it reads with the leave the user gave by choosing
  it,** not by a path: a document at its address (`content://…`), a
  folder's files through the folder. Nothing is copied first, as an
  iPhone must: a copy of a large film takes its time and its room. Only
  a document whose size nobody says is still copied, and what another
  app shares, whose leave ends when that app says so.
- **The leave for a picked document is given to the app itself, not
  kept.** What a chooser gives belongs to the screen that asked, and
  goes when the app is swiped out of the recent apps, in the middle of
  a send. `Documents.hold` gives it to the app as a whole (it lasts
  until the phone restarts), and it is let go when the send's result is
  gone. Leaves that outlast a restart are few (512 for an app since
  Android 11, 128 before), and nothing would ever take them back for
  files that were sent once.
- **The folder of an auto-sync rule is the one leave that is kept,** and
  it is let go only when its rule is gone. The phone is told which
  folders the rules copy from only once they are known: told "none"
  before the rules were read, it let go of every folder, and each rule
  had to have its folder chosen again (found on the emulator that day).
- **A rule that was made with access to all files has no leave.** It
  says **Folder access lost**, and its folder is chosen again, once.
  The app cannot do it for the user: a leave comes only from the
  chooser. Android's chooser gives neither the whole storage nor
  `Download` itself; a folder inside them is fine.
- **The folder for received files must be one the app can save into,**
  and the chooser cannot say which: a folder is tried when it is picked
  (a half file is made there and taken away), and one that takes none
  is refused with a sheet. A folder chosen earlier outside `Download`
  and `Documents` takes nothing more: the app looks at its start
  (Android 11 and newer) and says **Can't save to this folder. Choose
  another one.** at once, not only after a device was turned away. It
  does not move the folder by itself: where files go is the user's
  choice, and files that went somewhere unasked seem lost. The chooser
  keeps no leave to read that folder: files are only saved there.
- **A file of another app that has the name of one that arrives is
  neither replaced nor read:** the new one becomes `name (2)`, by the
  rule as ever. The check for duplicates says of such a file that it
  could not look: name and size match, its contents the app cannot
  read.
- **Small pictures of what the app cannot read are the phone's to
  make:** of a picked document, of a picked folder's files, and of
  another app's file that a record of Activity names (a photo that
  auto-sync copied). A photo the app saved itself it still reads
  itself.
- **What is lost.** Recent files on the phone. And of a file that was
  picked with **Files** or **Folders** Activity keeps no path, as on an
  iPhone: its record has the sign of its kind in place of its picture,
  no **View file**, and to send it again it is chosen again. A file
  that auto-sync copied keeps all of that, through its folder's leave.
- **Not done, by the owner's word ("Hold on yet"):** the app still
  updates itself from GitHub, which a version for Google Play must not,
  and there is no privacy policy.

## The critique before the stores, and what it changed (2026-12-24)

The app as it is (2.7.9) was read as a stranger from a store would meet
it, from one picture of every page and the code. It found eighteen
things. The owner said "Fix all findings", and to the question about
Home "Yes, a line on Home". The look (V03 Soft Colors) was not in
question. What was decided on the way:

- **The first screen says that one device only is the first.** Two
  devices that both chose **Set up my first device** have two keys and
  never see each other, and nothing told the user so. The text now says
  to install the app on each device and to connect them once; **Set up
  my first device** says "Choose this on one device only: your first.",
  and **Join my devices** asks "File Syncer is already on another
  device? Enter its code here." The step's two buttons and their order
  stay.
- **Home with no device asks for the second device.** It said "No
  devices nearby" and "Open File Syncer on the same Wi-Fi.", which
  promises that a device comes by itself; it comes only after it was
  added. Home now says **No devices yet**, "Add your other device here.
  It takes six digits, once.", with **Add another device** as the main
  button, and under it one line for a device that was added and is not
  seen. Where nothing can be added from the list, the old words stay.
- **Home has a line that opens Auto-sync folders.** The owner named
  auto-sync that day as the first thing that tells File Syncer from the
  others, and the only way to it was through the settings. This changes
  what the builder had decided on 2026-12-15 while the owner was away
  ("Auto-sync is a row on Setup and a row on Receiving"): the rows and
  Home's four cards stay, and the line is one more way in. It stands
  under the devices, says **Set up auto-sync** in the accent while
  there is no folder, and then how the folders stand, quietly, or in
  the colour of a warning. Not on an iPhone or iPad, which copy no
  folder of their own, not while no device is listed, and on a phone
  not under a panel of what runs. It takes 44 of a phone's height, and
  the devices give none of it: with the line Home has less air above
  (10 for 23) and under (13 for 22), and none between the line and
  **What to send** but the line's own. The first try took 11 from the
  devices, and on a phone as large as a Pixel 8 with six devices the
  second row then went away while a tile was moved, because the line
  about the order grows a little then: two rows fit there with 5 to 10
  to spare. On a computer the line costs no row in any window that was
  measured.
- **The first section of the settings is Devices, not Setup.** What it
  holds is the devices: adding, joining, this device's name and type,
  its folders to copy, the key. "Setup" read as something done once.
  In the code it stays `SettingsTab.setup`.
- **One thing has one name.** The guide's link is **Add another
  device**, as the button it opens. The way back from Activity and from
  the guide says **Back to home** (it said "Back to Send"; the screen
  is Home everywhere else). "Needs attention" is one phrase in Russian
  and in Serbian.
- **A computer is "Computer", not "PC".** This changes the words fixed
  on 2026-12-11 ("Phone", "Tablet", "PC"): a Mac's owner does not call
  it a PC. What travels between devices stays `pc`.
- **Offline is a ring, online a dot.** They differed by colour alone,
  red and green, which is the pair most people who do not tell colours
  apart confuse. The guide's text names both.
- **A finger gets 48 on a phone, and nothing moved for it.** The bar's
  buttons are drawn 44 square as before and answer on 48 by 48; the
  links of Home are drawn 40 high and answer 4 further up and down; a
  link of the settings is 48 high. A computer's sizes are as they were.
  (Making Home's links 48 high was tried first: it cost a row of
  devices.)
- **Join devices is the main button only once six digits are typed.**
  It stays on before that, and answers "Enter all six digits." as it
  did: a button that is off says nothing.
- **A received text's main button is Copy.** It was **Close**, with
  **Copy** and **Save as file** as two equal buttons above. Copy is why
  a text is sent. **Save as file** stays above, alone.
- **The card of an open link leads with the code,** then the address:
  the code is what is read aloud or typed, the address is copied.
- **The review offers Share by link and Auto-sync this folder as two
  quiet links in one line,** not as two cards as large as the list of
  files; what each does is its tooltip, and its own page says it.
- **Check connection says what "Not added" means,** with **Add another
  device** under the list.
- **Logs has its own heading,** "If something goes wrong"; a folder of
  auto-sync has **Stop sync**, not a bare **Stop**; **Search again** is
  drawn in the accent as the links around it.
- **Two buttons keep their two lines in Russian:** "Отправить 3 новых
  файла" on the review and "Закрыть ссылку" beside "Отправить ссылку и
  код" on a link's page. Shorter words would lose "new" and "link". Two
  others became one word ("Остановить"). A rule that put buttons one
  under the other whenever a label needs two lines was tried and taken
  back: it broke pages that have little height.

## The audit before the stores, and what it changed (2026-12-24)

After the critique the code was read once more for what a system
expects of an app: a screen reader, the keyboard, the system's way back,
colours, sizes. Nine things were found; the owner said "fix them all".
The look (V03 Soft Colors) was not in question. What was decided on the
way:

- **A page that a controller owns can be taken away by the system
  itself.** Review, the page of what is sent and received, Share by
  link, a received text and the page of an update refused every
  attempt of the system to close them (`PopScope(canPop: false)`), so
  that their controller would close them. That switched off the swipe
  from the edge of an iPhone or iPad on exactly those pages, and the
  look at the page behind while Android's Back gesture is held. They
  now let the system take them away where leaving takes the page away
  (`LeaveScope`), and tell the controller a frame later. Not where it
  does not: a step inside the review (Back leads to the review), the
  page that shows two directions (Back puts the one in front away),
  the first 0.6 s of a page that opened by itself (`Steady`).
- **The page is drawn as it was while it slides away** (`Leaving`). A
  page of this kind shows nothing as soon as its controller has
  nothing for it, and would slide away empty.
- **A page the system took away while its controller still has
  something for it is opened again** (`PopupHost`), after the frame in
  which the controller hears of it: an arrival that began as the page
  of a send was swiped away has its page.
- **Android's Back declines incoming files.** This changes the
  builder's call that the question ignores Back ("Pop-ups", above):
  Back did nothing there, and looked like an app that hangs. It waits
  out the 0.6 s of a page that opened by itself, as the buttons do. An
  iPhone has no Back, and the question cannot be swiped away: it is
  answered by its buttons. Escape on a computer still answers nothing.
- **Android's Back is Cancel on "Preparing files".** The page stays
  until who opened it takes it away, as with its button.
- **On a dark screen a switch that is off is a dark track with a grey
  rim and a grey knob, and the knob of one that is on is dark.** The
  design's file has the accent and grey with a white knob in both
  looks. On a dark screen those two tracks are equally light
  (1.03 : 1) and the white knob has 2 : 1 on either, so only where the
  knob stood told on from off. The light look is as designed.
- **A warning in words on Home's wash is the deeper orange**
  (`Palette.warningOnWash`, the ink of a waiting device's tile,
  `#91440B`): the line of auto-sync that needs attention, and the note
  about devices that are waited for. The warning of cards (`#A35409`)
  has 3.7 : 1 two fifths into the wash, this one 4.7. The dark look
  has one orange for both.
- **Five more tap areas of a phone are 48 for a finger.** The tabs of
  the settings and every two-way choice, the choices of Activity's
  filter, the tabs Sending and Receiving and the sign that opens a file
  in full size are drawn as before and answer 2 or 3 further out, into
  the room and the gaps around them (`HitSlack`). The buttons that sort
  a list could not: they are 42 high on a phone now (36 before, and on
  a computer), which with the 3 of their frame over and under them is
  48; under one another they are 48 each.
- **A field of a phone has the grey rim at rest** in the two places
  that drew their own: the six digits and the device's name. Both take
  the keyboard as their page opens and then have the accent's rim, so
  the change shows only when the keyboard is elsewhere. A computer's
  fields keep the design's thin line.
- **The row of a saved file and the picture of a record open with the
  keyboard** (`Openable`): Tab stops on them, a ring shows it, Enter
  and Space open. The picture is a button to a screen reader.
- **The Mac's menus:** Window has **Close Window** (⌘W), which hides
  the window as its red button does; Help has **File Syncer Help**
  (⌘?), which opens the guide over Home or the settings; Edit lost
  what does nothing in this app (Find, Spelling and Grammar,
  Substitutions, Transformations, Speech, Paste and Match Style). The
  menus are in the app's language (`Strings.macMenu`). macOS names a
  few things itself, in its own language: the app's menu, what it adds
  to Services, Window and Help, and Enter Full Screen.

## Cobalt, line icons and a list of devices (2026-12-25)

The owner reopened the look of "V03 Soft Colors": "The violet and pink
feel a bit odd to me", the pictures of the cards and of the devices
"look old-fashioned, they don't match the colours, and they don't fit
the thin line icons in the top bar", and Home's layout. Three colour
schemes, three icon styles and three layouts of Home were drawn on one
page to compare; the owner chose **Cobalt, Line and List**, and the
same day: "Good. Implement the new design now."

- **The colours are Cobalt** (`Palette` in `design.dart`): a clear
  blue (`#1F57D6`, on a dark screen `#8DB1FF`) for links, what is on
  and the main button, near-black ink, cool greys, and green, amber
  and red for what went well, what needs a look and what is wrong.
  Home's wash is all but flat. Every pair of text and ground is held
  to 4.5 : 1 by `design_test.dart`, as before. The green of the dot of
  a device that is there is a little deeper than drawn (`#0E9557`), so
  that it has 3 : 1 on a ticked row.
- **A panel of a transfer is quiet.** The owner on the solid blue
  panels: "too heavy compared to other colors". Home's panels and the
  big panel of the page of a transfer are a soft ground with dark
  words: soft blue while something runs, soft green when it is saved,
  soft amber when it needs a look. The sign, the percentage and the
  bar are in the kind's full colour. Sending and receiving have the
  same ground and are told apart by the arrow and the words.
- **One hand for every picture: lines in the accent** (`line_art.dart`).
  The pastel pictures of the cards and the glossy devices are gone;
  the cards and the devices are drawn as the icons of the top bar are,
  on a 24-unit grid. A shape that lies in front takes away what was
  drawn behind it, so a drawing reads on any ground. A computer is a
  laptop (before: a monitor); a device whose type is not known is a
  laptop with a phone before it. A device that is not there is drawn
  in the quiet colour.
- **The lines do not grow with the drawing.** The first build scaled
  them, so a card's drawing had lines 3.4 wide; the owner the same
  day: "Those icons look somewhat thick ... missing sharpness". A
  line is 1.5 wide in a small drawing and at most 2.25 in a large one
  (`lineArtStroke`), as the icons of the top bar have it, and a shape
  that lies in front has a little air round it (`lineArtAir`), where
  the lines behind it stop.
- **The devices are a list** (`RecipientList`): one device to a row,
  the rows in one card with a thin line between them. A row has the
  drawing, the name, under it whether the device is there **in a
  word** on a phone too (before: a dot alone), when it last was and
  what tells it from another of its name, and at its end a ring that a
  tick fills. A chosen row has the chosen fill and its tick, and no
  rim.
- **A phone shows four rows.** This changes "Two devices to a row, and
  the ticked ones first" of 2026-12-22, where the owner took a fuller
  grid back ("A little bit messy. Too much information") and kept one
  row of tiles with a scroll. The list was drawn with four rows; asked
  again after seeing it built, the owner said: "Yes, four rows is
  fine." It is one number (`RecipientList.phoneRows`). A computer's wide window shows as many
  rows as it has room for (`RecipientList.deskRows`, three to twelve),
  its small window three.
- **Nothing of Home was dropped.** The owner, when the first drawings
  had no scroll bar: "Don't lose such things." Kept as they were: the
  scroll mark in room of its own beside the list ("A scroll bar stands
  beside what it scrolls"), whole rows only and "1–4 of 13", the
  ticked ones first, **Select all** and the count, **Search again**,
  the note about devices that are waited for, a device of version 1,
  two devices of one name, the order of the devices with everything
  that belongs to it, the problem strip, the panels, what another app
  shared, the empty card, the drop of files on a computer.
- **A lifted row and the list's edges.** A row is 56 high where a tile
  was 126, so the band at the top and the foot of a list that scrolls
  is three tenths of a row at the most (`RecipientList.edgeBandOf`):
  with the old 36 the middle of the last row in view lay inside it,
  and the list moved away under a row carried there. And the row a
  lifted one is held over stays the one until the middle is 5 beyond
  it (`holdMargin`): the rows touch, and half the gap, which was the
  margin, is nothing.
- **At very large text the pictures of the rows make way** where a
  word of a name would be cut in two beside them. The grid had fewer
  tiles to a row for that; a list has nothing else to give.
- **Auto-sync is a row of its own** (`HomeSyncLine`): a quiet card
  with its sign, its words and a chevron, at the foot of a phone's
  Home under the cards, and under the devices on a computer. It was a
  link under the devices since 2026-12-24. It still hides on a phone
  while a panel shows. Where its longest word has no room the chevron
  makes way, then the sign.
- **A computer's wide window gives the devices' side a ground of its
  own**, a little deeper than the page, from the window's edge to the
  line between the devices and the cards. That side is the narrower
  one now (44 of 100; it had 53): a row of the list needs less room
  than the cards. With the system's text much larger the two share the
  window evenly, so that the words of a row keep their room.
- **A computer's cards stand four in one row** in every window:
  Recent, Files, Text and Folders, Recent by its short name (it lay
  wide over the other three in a wide window). Where a word of a card
  would be cut they stand two by two. The room under them is all the
  place to drop files on.
- **The app's icon is blue** on every system, and so is the mark in the
  top bars: the same drawing on a blue square
  (`designs/redesign/assets/app-icon.svg`, `tool/make_icons.sh`).

- **Home has no "i" beside By link** any more, as drawn (the owner:
  "Do as recommended"). How sharing by link works is said on the page
  the button opens, by the "i" of that page's bar, which was there
  already.

Drawn and not built, each for a reason (`docs/open-items.md` has
them): the row of
auto-sync is not pinned to the foot of a computer's window, and there
is no **Add another device** under a computer's list; the headings
keep their sizes. The tutorial film is still violet.

## A pull down searches only from an empty place, not from the devices (2026-12-25)

The owner, with the list of devices on the phone: "now it's really easy
to swipe down. Even when I scroll through my devices and the scroll is
in the topmost position, then I swipe down and it begins it, which I
don't want. So it should be like that only if I swipe on empty place,
not on the devices." A swipe down that starts on the card of the
devices (`NoPull` round it in `recipients.dart`) scrolls their list, or
does nothing where the list does not scroll, and never pulls the page
(`PullToSearch` in `home_screen.dart` looks at where the finger came
down). From everywhere else on Home the pull searches as before: the
heading, the line under the devices, the empty room, **What to send**
and its cards. **Search again** is unchanged. This narrows "Pull down
to search again on the phone" above, where the pull could start on
anything.

## Offline devices stand after the online ones, in the user's own order too (2026-12-25)

The owner, with a picture of the Mac's list where an offline computer
stood second, over three online devices: "I thought we wanted to show
online ones and selected ones on the top. If it's offline, then maybe
no sense to show it on the top." That Mac had an order of its own (a
device was moved once), and since "The order of the devices on Home"
of 2026-12-15 such an order was shown as saved, "nobody put first for
being online": one of the things decided while the owner was away,
which waited for their check.

- **The list is: the ticked devices (offline ones too, as the owner
  chose on 2026-12-22), then the online ones, then the offline ones**,
  each part in the user's own order, or in the order the devices were
  first listed in where there is none.
- **Builder's call: right after a move the rows stand as they were
  put**, whoever is there, until Home opens again. So a device that
  was dragged is seen to land where it was dropped, also an offline
  one dragged up; its saved place is the one it gets back when it is
  online.
- A device that goes offline while Home is shown goes after the
  others at once, as it always did where no order was saved.

## A pass over the whole app: what was decided while the owner was away (2026-12-25)

The owner asked for a critique, an audit and the fixes in one go,
"without waiting for me between steps", with the recommended option
taken where a fix needed a decision. These are the builder's calls and
wait for the owner's check. What was found and left for the owner is in
`docs/open-items.md`.

- **Home says why the cards of What to send are grey**: "Select a
  device first.", or, while a send runs, "You can send more when this
  send ends." Under the heading on a phone, where its room is taken
  from the air over the heading; under the cards in a computer's wide
  window. A tick moves no card and no row either way. With no device at
  all, or only one that needs an update, the list says what to do and
  this line does not.
- **While a send runs a computer's Home does not invite to drop
  files**: they were not taken then either.
- **A tablet has the four cards in one row**, as wide as the devices.
- **With the system's text at 150 % or more a phone hides "Hold and
  drag to swap devices"**: it took two lines, the room of a device.
  Holding a row still works, and so does **Help**, **Reorder devices**.
  The cards are lower there and the air smaller too, so that a phone as
  large as a Pixel 8 shows two devices at 200 % and not one.
- **Small headings grow with the text under them** (`SectionTitle`);
  only the big ones stop at 1.3 times (`headingScaler`).
- **The page of one auto-sync folder is headed by the folder's name**
  and its card says where it is; a new one is "New auto-sync folder".
  The bar of all these pages says "Auto-sync", wherever they were
  opened from (it said "Settings", also from Home).
- **While Review auto-sync is off, a line over it says what is
  missing.**
- **The Copy button of a received text says "Copied" itself**, with a
  tick, for two and a half seconds; the line under **Save as file** is
  for what was saved and for what failed.
- **Files that stopped arriving midway say how to get the rest**: send
  them again from the other device. Not where the user stopped them.
- **The list of a transfer's files ends where everything above it
  ends**, and its scroll bar keeps a lane of its own, now in the margin
  of the page, as on Home.
- **In the dark look the ground under a computer's devices is darker
  than the page** (`Palette.rail`), not lighter, and a chosen tab has the
  accent's ground and an edge.
- **Plain text on a Mac, an iPhone, an iPad and Windows has no added
  letter spacing**: Material's is made for Roboto. Android keeps it.
- **Motion, kept small:** the tick grows into its place, its row takes
  the blue and the cards come up (180 ms); on the empty Home five dots
  light up from this device to the other, and on the empty Auto-sync
  page one sign turns, each once (`once.dart`). With "remove animations"
  all of it stands as it ends.

## Four answers after the pass (2026-12-25)

The pass over the whole app left four things alone because they change
what the app does. The owner said yes to all four.

- **A folder of an auto-sync rule that had files and now lists none is
  not taken for empty on Android.** The rule stops, says "No files found
  in this folder" and what to do (restart the phone, **Check now**), and
  has **The folder is empty** for whoever emptied it. Reason: on
  2026-12-24 a HONOR listed every folder as empty and the app said "Up
  to date" while screenshots waited. Only on Android, where the app sees
  a folder through the system's service.
- **Show in folder on Android** after files were saved, as Finder and
  Explorer have it. A phone with no app for it is told so.
- **A HONOR phone is told how to keep File Syncer running**: a panel on
  Home, once, only while there is no other news, a device is added and
  **Receive when closed** is on; and for good a link under that switch in
  Settings → Receiving. The app cannot see whether the switch was
  changed, so it does not claim that it was. Only HONOR, where it was
  measured.
- **Get the rest: the receiving device can ask for what did not arrive.**
  The sender says in its request that it can be asked; the button is
  there only then, only when the transfer broke off, and not where the
  user stopped it. The sender does what its own **Resend** does, for that
  device alone. It is added to what travels and nothing else changed, so
  a device with an older version goes on as before; the button needs the
  new version on both. The sender remembers its last five incomplete
  sends, in memory only.

## Files from the right-click menu and the clipboard, and the Mac's double-click (2026-12-26)

The owner, after 2.8.0: a double-click on the top of the Mac's window
should make it large; File Syncer should be in the list that **Share**
shows for files; and files that were copied should be pasted into the
window with ⌘V, "as if I selected them through the file browser".

- **Paste is a drop without the mouse.** ⌘V, Ctrl+V and the Mac's Edit →
  Paste on Home list the copied files and folders for review, by the way
  dropped ones go (`FileDrops.paste`): only on Home, not in Settings, not
  over another page, not while a send runs. With no file on the clipboard
  Home says so. A copied text or picture is not taken: nobody asked for
  it.
- **On a Mac: an extension of the Share menu** (`app/macos/Share/`, id
  `dev.screensync.mac.share`, frozen like the app's). It shows nothing and
  sends nothing: it opens the app with the files. It takes files and
  folders only. The app claims every kind of file for this
  (`CFBundleDocumentTypes`), with the rank "None", so that it is not
  offered under **Open With**.
- **macOS leaves it switched off** until the user switches it on once, as
  for every app that is not Apple's. The app does not switch itself on
  behind the user's back; the README says how.
- **Closing Settings gives the keyboard back to the window.** It went
  nowhere before, and Ctrl+V and Ctrl+, did nothing until a click.
- **On Windows: Send to**, not Share. Windows' Share lists only programs
  that are installed as packages with a certificate; ours is not.
  **Send to** is a shortcut that the installer makes and takes away.
- **What is shared goes where a share on Android goes**: straight to the
  review with a device ticked, else it waits on Home in place of the
  cards (`SharedPanel`), which a computer's Home now draws too. Open
  Settings make way for it.
- **A double-click on the app's bar, on every page, does what the Mac is
  set to do** on a title bar (make it large, minimise, nothing), and so
  does one on the thin bar above it. Not on a button. Windows does this by
  itself on its own title bar, so nothing changes there.

## Iris in place of Cobalt (2026-12-27)

Two days after choosing blue the owner came back to the page the look
was chosen from (`designs/cobalt/`): "We picked up blue one, but now I
think that iris would be better." They asked to see it first on today's
app, and not to bring the old look back, "because there are multiple
fixes after that". Twelve screens were photographed on the Xiaomi in
both colours, side by side; the owner: "Yes, this iris is what's
needed, apply it."

- **Only the colours changed.** The list of devices, the line drawings,
  the quiet panels of a transfer and everything decided since
  2026-12-25 stay as they are.
- **Iris is the violet without what was odd about the first one**
  (`Palette` in `design.dart`): `#5540C4` for links, what is on and the
  main button (on a dark screen `#B4A9FF`), no pink, no lilac wash down
  the page, and plain greys with only a trace of violet in them. The
  values are those of the scheme "Iris" in `designs/cobalt/schemes.js`.
  The colours that scheme does not name (the deeper violet of what
  arrives, the rims of the tiles, Home's wash, the ground under a
  computer's devices) were worked out from Cobalt's own, each moved the
  way its nearest named colour moved. Green, amber and red moved by a
  hair. Every pair of text and ground is still held to 4.5 : 1 by
  `design_test.dart`.
- **The app's icon is violet on every system**, from deep to deeper,
  with no pink corner: the two drawings in `designs/redesign/assets/`,
  Android's two vector files, the mark in the top bars
  (`symbols.dart`), and every file `tool/make_icons.sh` writes.
- **The page of a shared link has the same colours.** It had been left
  in the violet and pink of before 2026-12-25 when the app turned blue.
- **Not changed:** the tutorial film (still the violet and pink of
  "V03 Soft Colors", with tiles), the shadows and the veil under a
  sheet (Cobalt had left them too), and the small painted coast that
  stands for a photo and a video (`tide_page.dart`).

## The stores: what the app carries for them (2026-12-28)

The owner: "now I would like to publish this app on Google Play Market
and iOS Apple Market. So make sure that we are ready to it, that all the
code is prepared and ready. Do not remove update through GitHub yet, we
can do it as the last step." And a coffee button: research it, and
whether it is allowed in Serbia. `docs/stores.md` holds the whole of
it; these are the decisions.

- **Owner's rule: the app's own updating stays** in the files of the
  Releases page until the owner says otherwise. Nothing was taken from
  them.
- **Builder's call: the app for a store is another build of the same
  code, by one word** (`FS_STORE=true`, only from
  `tool/package_play.sh`). Google Play refuses an app that can install
  a newer version of itself, and refuses the permission for it already
  on a test track, so without this nothing could be uploaded. One word
  decides both halves, Dart's (`kFromStore`) and the manifest's
  (`src/store/AndroidManifest.xml` laid over it by `build.gradle.kts`):
  two switches could disagree, and an app with the permission and no
  updater, or the other way round, is the worse of both. A product
  flavour would have changed every existing build command. The Kotlin
  of the updater stays in the store's app, unreachable: without the
  permission Android refuses what it would do.
- **Builder's call: Privacy policy is a line in Settings → App, in the
  card "File Syncer", in every build**, and it opens a page on the web
  in the system's browser. Both stores want the policy reachable from
  inside the app. A page inside the app would have needed the whole
  text in three languages in `l10n.dart`, and the stores want an
  address as well: one text in one place. The arrow up and to the
  right says that the line leaves the app. Where no browser takes it,
  the address is written under the card, to copy.
- **Owner's rule (2026-12-28): the policy is done as for their other
  apps** ("same like it's done for medical app and media hub"). So it
  names AI Code Studio as the publisher, the page people open is on
  the studio's site (`https://aicodestudio.dev/filesyncer/privacy/`,
  which is `kPrivacyAddress`), and for questions it gives the support
  address shown in the store and on that page. `PRIVACY.md` here is
  the text; the site's page mirrors it. No address is written in this
  repository.
- **Builder's call: the app opens a web page through its own shells**
  (`Shell.openAddress`: `open` on a Mac, Windows' own handler of
  addresses, a small call into Kotlin and into Swift), not through a
  plugin: four short pieces we can read, against one more package in
  every build. Only `https` and `http` are taken by the phones' parts.
- **Builder's call: the iPhone and iPad app says of itself what Apple
  asks** (`PrivacyInfo.xcprivacy`): nothing collected, nobody followed,
  and a reason for each system call Apple wants one for. The reasons
  are the narrowest that are true; "shows file dates to the person"
  was left out, because an iPhone shows the times of transfers, not of
  files.
- **Owner's rule (2026-12-28): the App Store version is not offered in
  France** ("no need if it's more complex"): with France, Apple wants
  a French declaration about encryption filed a month ahead. So
  `ITSAppUsesNonExemptEncryption` is `false`, and France is taken out
  of the countries by hand.
- **Not decided, the owner's:** trader or not in the EU, and whether to
  build the coffee line.
- **The coffee button: found, not built.** Neither store lets its app
  lead to a donation page; Buy Me a Coffee itself cannot pay out to
  Serbia (it pays only through Stripe); GitHub Sponsors and PayPal
  can. So the proposal is a line under Privacy policy in the apps that
  do not come from a store, and nowhere in those that do.

## One branch, one folder (2027-01-01)

- **Owner's rule: everything is in `main`, and work is done only
  there** ("Merge everything to main branch. Everything should be in
  the main branch. Develop only in the main branch."). Until that day
  the current code lived on a branch `tutorial` in a second folder
  (a worktree), and the repository's own folder stood on a branch of
  11 December with old leftovers. The owner typed `make allow` in the
  own folder and got "No rule to make target": the command existed,
  only not there. One place ends that.
- **What was folded in that day.** Every other branch was inside
  `tutorial` already, but one: the quick settings tile for wireless
  debugging, a small tool of 8 December, which now lies in
  `tool/wireless_debug_tile/`. The tutorial film in the Iris look,
  rendered on 2026-12-30 and left uncommitted, was committed.
- **What it costs.** A half-done change has no branch to hide on: it is
  either finished, or kept out of a commit. A test version for the
  devices is built from the folder as it is (numbered below the next
  release, as before), and `main` is pushed only at the owner's word,
  so what is on GitHub can be behind the folder.
- **Builder's call: `designs/latest/` is named in `.gitignore`.** The
  design of 14 and 15 December (about 800 MB) lies in the own folder
  and was never in git (`designs/README.md`). Now that work happens in
  that folder, one `git add` of everything would have taken it along.
