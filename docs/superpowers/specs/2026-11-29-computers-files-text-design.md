# Equal devices: any files and text, from any device to any device — design

Date: 2026-11-29 · Size: project · Approach A (one app for all devices), stated in
conversation, not objected to · Approved 2026-11-29 ("Okay, leave out Bluetooth for now")

Extends `2026-11-28-mac-app-design.md` and `2026-11-20-screenshot-sync-design.md`.
Anything not mentioned here stays as they say. "(my call)" marks decisions the user
hasn't seen yet. The apps are called **File Syncer**.

## Intent

File Syncer started as "send my phone's screenshots to my Mac". The user now wants it to
be one tool across all their devices, several phones and several computers, a Windows
machine among them soon:

- every device can send to every other device and receive from it;
- each device has a name the user gives it, so a list of five phones and three computers
  is readable;
- what gets sent is any files, or a piece of text, not only screenshots;
- the phone's "send what's new in the screenshots folder" stays, and remembers
  separately for each device it sends to.

The Windows build is the next project. This design makes everything else ready for it.

## Goals

1. **Equal devices.** Every device running File Syncer can send to any other one and
   receive from any other one. Today that means the Android phone and the Mac.
2. **Names.** Each device has a name, set in its settings. Every other device shows it
   under that name.
3. **Choosing where to send.** Each device shows which device it sends to, lists the
   devices it finds on the Wi-Fi, remembers the one picked last, and lets the user pick
   another at any time.
4. **Send files.** Pick any files, any number at once; they go to the chosen device.
5. **Send text.** Type text, tap Share; the chosen device shows it in a small window
   with **Copy** and **Save as file**. (Changed by the user on 2026-11-29; before, it
   arrived as a `.txt` file.)
6. **Sync, on the phone.** "Send what's new in the screenshots folder" stays a phone
   feature, with a separate "already synced" memory for each device it sends to.
7. **Wording.** "Files" where it said "screenshots"; the device's name where it said
   "Mac".

## Non-goals

- The Windows build (next project).
- Receiving on the phone while File Syncer is not open on its screen (see The phone as a
  receiver).
- "Share → File Syncer" from other apps on the phone (the Android share sheet). Dragging
  files onto the desktop window.
- Sending over Bluetooth when the devices share no Wi-Fi (asked about on 2026-11-29;
  the user decided to leave it out for now). It needs separate Bluetooth code for
  Android, macOS and Windows, and is 50 to 100 times slower than Wi-Fi.
- Sending to several devices at once. Sending whole folders.
- Sync on the computers, or Sync of any phone folder other than screenshots.
- A history of what was sent or received.

## Anti-goals

- A file going to a device other than the one shown as "Send to".
- A sent file silently replacing a different file of the same name on the receiver.
- Files marked as synced for one device because they were synced to another.
- The earlier ones stand: nothing marked sent that isn't fully on the receiver; no hidden
  directories; with "Ask me first", nothing saved before the user said yes.

## Constraints

- The phone app keeps its Android identity (`dev.screensync.screensync`) and the Mac app
  its bundle id (`dev.screensync.mac`), so updates keep data, settings and permissions.
- All devices are built from this project and share its one secret token. A device
  without the token can't send to the others.
- Today every device would announce itself under the same name, and the phone takes the
  first one it finds. The phone has one sent list (`sent.txt`, about 320 names), all of
  it sent to the Mac.
- Android stops apps that aren't on screen; Xiaomi's battery manager is strict about it.
- The Mac app has no Flutter plugins today, because CocoaPods isn't installed. Finding
  other devices from the Mac is new: today the Mac only announces itself.
- A VPN on a device hides the others (seen on 2026-11-29). The status says so.

## Approaches

- **A. One app for all devices — picked.** The phone app and the Mac app become one
  Flutter project that builds for Android and macOS, and later Windows. Sending,
  receiving, choosing a device and the settings exist once. Only the parts tied to a
  system differ: the menu bar and Finder on the Mac, the screenshots folder on the phone.
  Costs a restructuring now; Windows then needs its own system parts and a build, not a
  third copy of everything.
- **B. Two apps sharing code underneath — not picked.** Less change now, but every
  screen and every feature is built twice, and a third time for Windows.
- **C. Keep phone = sender, computers = receivers — rejected.** It is what the user is
  moving away from.

Inside A:

- **Devices are told apart by an id each one makes for itself.** The name is for people;
  names change and two devices can share one. The phone's Sync memory hangs on the id.
- **Text and picked files travel as ordinary uploads.** The request says what kind it is
  and who is asking; asking first, progress and the "saved" answer are the flow that
  exists.
- **Reaching a device is kept apart from sending to it.** Finding devices and carrying
  the bytes sit behind one seam, with Wi-Fi as the only way today, so a second way
  (Bluetooth) can be added later without touching the send, ask and Sync logic (my call).

## Design

### A device's identity

- On first start the app makes a random id and keeps it with its settings.
- **Name:** a text field in the settings, "This device's name". At first it holds the
  system's name for the device (the Mac's computer name, the phone's device name). The
  user can change it at any time; the others see the new name the next time they look.
- The app announces itself on the Wi-Fi with its id and its name.
- Every request says who is asking (id and name), and every answer says who is answering.
- Two devices with the same name are both listed; nothing breaks (my call).

### Choosing where to send

- **Send to** shows the chosen device. Opening it lists the devices found on the Wi-Fi
  right now, by name; the search takes about 3 seconds and runs again each time the list
  is opened. The device itself is not in its own list.
- The choice is remembered: id, name, and the address it last answered at.
- With nothing chosen, the search also runs when the app or its window opens (my call).
- Nothing chosen yet and exactly one device found: it is chosen automatically (my call).
  Several found: the user picks; until then the send actions are off and the status says
  "Choose a device first".
- A chosen device that isn't found right now stays chosen; sending tries its last
  address.
- **The receiver must prove it is the chosen one.** Files go out only after the answer
  to the request carries the chosen device's id. Any other answer counts as "not found".
  This covers an address that now belongs to a different device. The request also names
  the device it is meant for, so a different device at that address refuses it without
  showing its own question (my call).

### Send files

- **Send files…** opens the system's file picker. Any kind of file, any number at once.
- They go to the chosen device straight away, through the steps a Sync uses: request,
  "Ask me first" if the receiver is set that way, one file after another, each confirmed.
- Status lines: "Sending 2 of 5…", "Sent 5", "Sent 4, failed 1".
- Nothing is remembered; picking the same file again sends it again. After "Sent 4,
  failed 1" there is no retry; the user picks the failed file again.
- A file of any size is given up on only when nothing has moved for 10 seconds, not
  after a time worked out from its size (my call). Today's limit would let a stuck 4 GB
  file hang for hours.
- A send runs only while the app is open; on the phone, with the screen on, as Sync does
  today.
- On the receiver a sent file never replaces a file that is already there: if the name
  is taken it becomes `name (2).ext`, `name (3).ext`, and so on (my call). Synced
  screenshots still replace, as before; their names are unique.

### Send text

- **Send text…** opens a box for the text, several lines, with **Share** and **Cancel**.
  Share is off while the box is empty.
- The text is sent as a file named after the moment, for example
  `Text 2026-11-29 12.30.05.txt`, in UTF-8 (the name's form is my call). No file is left
  on the sender.
- **The receiver shows the text instead of saving it** (the user's change, 2026-11-29):
  a small window "Text from Xiaomi 11T Pro" with the text and three buttons.
  - **Copy** puts the text on the clipboard.
  - **Save as file** saves it into the receiving folder under the name above; if the
    name is taken it becomes `… (2).txt`.
  - **Close** does neither.
  Each button closes the window. Nothing is written to the folder and the clipboard is
  not touched unless the user clicks (my calls for the details).
- A text is shown whatever "When files arrive" says: the window is itself the question
  (my call). A text of more than 1 MB is refused and the sender says so (my call).
- Several texts arriving in a row are shown one after another (my call).

### Sync (phone only)

- As today: everything in the phone's screenshots folder that the chosen device hasn't
  got yet.
- "Already synced" is kept per device id. "N not synced" is counted for the chosen
  device and changes when another is chosen. For a device never synced with, everything
  counts as not synced.
- **The existing list** becomes the list of the first device chosen after the update
  (my call). Today that is the Mac, which is where those files went.

### Receiving

Every device receives the same way the Mac does today, with the same two settings:

- **When files arrive:** Save automatically (the default) or Ask me first.
- The question names the sender: "Xiaomi 11T Pro wants to send 3 files (4.2 MB)".
- After saving, the device says what arrived and from whom: "3 files received from
  Xiaomi 11T Pro". A text is shown in its own window instead (see Send text).
- **One sender at a time.** While a device is receiving from one sender, or asking about
  its request, a request from a different sender gets "busy" and doesn't disturb the
  first (my call). That sender shows "Eugene's MacBook Pro is busy. Try again in a
  moment." A new request from the same sender replaces its old one, as today.

**A computer as a receiver:** as today. Pop-up window for the question, notification
afterwards, "Show them in Finder" if set, the folder chosen in the window. The default
folder stays `~/Documents/phone-screenshots` (my call): the user named it and can change
it.

**The phone as a receiver** (new):

- It receives **only while File Syncer is open on its screen** (my call; asked, not yet
  answered). With the app in the background or the screen off, senders get "not found".
  Receiving in the background would need a permanent notification and an exemption from
  battery saving; it can be added later.
- Files are saved to `Download/File Syncer` on the phone (my call), visible in any file
  manager. The folder is not changeable in this version.
- "Ask me first" is a dialog inside the app. What arrived is shown in the app's status
  line; there is no system notification, since the app is on screen.
- A received text is shown in a dialog with the same Copy, Save as file and Close.
- The phone keeps its screen on while it is receiving or showing the question (my call),
  so the screen timeout can't cut a long transfer.

### The screen

The same parts on every device. On the phone:

```
┌───────────────────────────────────────┐
│  File Syncer                      ⚙︎   │
│                                       │
│  Send to                              │
│  ┌─────────────────────────────────┐  │
│  │ Eugene's MacBook Pro          ▾ │  │
│  └─────────────────────────────────┘  │
│                                       │
│  [ Send files… ]     [ Send text… ]   │
│                                       │
│  Screenshots folder                   │
│  4 not synced              [  Sync  ] │
│                                       │
│  Sent 4                               │
└───────────────────────────────────────┘
```

The gear opens the settings: this device's name; when files arrive.

On a computer, one window with everything:

```
┌─ File Syncer ─────────────────────────────────────────┐
│  Send to   [ Xiaomi 11T Pro                       ▾ ]  │
│  [ Send files… ]   [ Send text… ]                     │
│                                                       │
│  This device's name   [ Eugene's MacBook Pro       ]  │
│  Save to   ~/Documents/phone-screenshots              │
│            [ Change… ]  [ Show in Finder ]            │
│  When files arrive       (•) Save automatically       │
│                          ( ) Ask me first             │
│  After files are saved   (•) Just notify me           │
│                          ( ) Show them in Finder      │
│  [✓] Start at login                                   │
│                                                       │
│  Ready. Last received: 3 files from Xiaomi 11T Pro,   │
│  today 14:09                                          │
└───────────────────────────────────────────────────────┘
```

One status line per device serves both directions: what it is sending, and what it
last received.

### Wording

- The receiver's name replaces "Mac": "Eugene's MacBook Pro not found. Make sure both
  devices are on the same Wi-Fi, and that File Syncer is open there.", "Waiting for an
  answer on Eugene's MacBook Pro…", "Declined on Eugene's MacBook Pro", "No answer from
  Eugene's MacBook Pro", "Eugene's MacBook Pro can't save files".
- With a VPN on: "…not found. A VPN is on and may be hiding it. Turn it off, or exclude
  this app in the VPN's settings."
- New: "Choose a device first"; in an empty list, "No devices found. Make sure both
  devices are on the same Wi-Fi, and that File Syncer is open on the other one."
- On the computer, "screenshots" becomes "files": "When files arrive", "After files are
  saved", "3 files received from …", "File received from …".

### Updating

- All devices change together. An old app can't talk to a new one and the other way
  round.
- The phone keeps its data, the Mac its settings, permissions and start at login. Each
  gets its id on first start.

## Left to the builder

- How the project is laid out as one app, and what becomes of `mac/` and `receiver/`.
- How devices announce themselves and find each other on each system, and whether that
  needs plugins on the Mac (and so CocoaPods or Swift packages).
- The exact form of the id, of what is announced, and of the request's "kind" and
  "who is asking".
- Which plugin opens the file picker on each system, and how picked files are read.
- Where the per-device Sync lists and the chosen device are kept.
- How the system's device name is read on each system.
- Layout details beyond the sketches.

## Risks to check first

- **Finding devices from the Mac.** The Mac app must now search, not only announce, and
  both need the Local Network permission. Checked with a throwaway build before the rest
  is built on it.
- **Plugins on the Mac.** One project means the phone's plugins that have macOS versions
  are built for the Mac too. CocoaPods isn't installed and Flutter's Swift-package
  setting is off, so the same throwaway build checks that the Mac app still builds.
- **The phone announcing itself and accepting connections** on the home Wi-Fi, checked
  from the Mac with the real phone.
- **Names with spaces and apostrophes** ("Eugene's MacBook Pro") surviving the
  announcement and the search on both systems.
- **Large picked files** (a video of several GB) must not be read into memory, and
  should not need a second full copy on the sender.
