# File Syncer

Sends files and text between your own devices over your home network, by
Wi-Fi or by cable. It needs no internet, no account and no cloud: the
devices find each other on the same network and talk directly.

There is an Android phone app, a Mac app and a Windows app (new: tried on
one Windows 10 PC so far). [Download them here](#download). An app for
iPhone and iPad is new: it is installed on one real iPad, and most of it
was tried only in Apple's simulator so far;
[it has to be built from the code](#5-an-iphone-or-ipad).

<p>
  <img src="designs/screenshots/mobile/android-home.png" alt="The phone's main screen" width="230">
  &nbsp;&nbsp;
  <img src="designs/screenshots/desktop/mac-home.png" alt="The Mac's window" width="330">
</p>

- **Files**: pick any files, look at the list, tap **Send**; they land
  in the other device's folder. Both devices show each file on its way.
- **Text**: type a text (a link, a note), or press **Paste** to put in
  what you copied (the clipboard is read only when you press it); the
  other device shows it with **Copy** and **Save as file**.
- **Media** (on a phone or tablet): pick photos and videos from the
  system's photo picker; they are sent like files. A computer has no
  such card: **Files** there shows photos and videos too.
- **Recent files** (on a computer): one tap shows the newest files on
  it, of every kind, as a list or as squares; look at any of them in
  full size, tick them and send.
- **Folders**: pick a whole folder the same way as files. Its files go
  one by one and arrive in the same folders. On an iPhone or iPad the
  folder is copied first, which a large one takes a moment for.
- **Each device has its picture** on the others: a phone, a tablet or a
  computer. A computer starts as "Computer", everything else as "Phone";
  change it on the device itself in **Settings → Devices → Device
  type**. A device that runs an older version has a neutral picture.
- **To one device or to several**: tick the devices under **Send to**,
  and each of them gets what you send, one after another.
- **Your devices in your order**: hold a device and drag it onto
  another, and the two swap places (with a mouse, just drag). The order
  is remembered on that device; **Undo** takes the last move back.
  Each time Home opens, the devices you have ticked stand first, so the
  ones you send to are in view.
- **Every device sends and receives.** The Mac receives from its menu bar
  with the window closed; the phone receives with the app closed and the
  screen off.
- **To somebody without File Syncer: share by link.** Pick the files and
  send the person a link and a code. They open the link in any browser on
  the same Wi-Fi and download the files; nothing has to be installed.
- **If two devices do not see each other** (from version 2.1): open
  **Check connection** on both, from the settings (**Devices**, **Missing a
  device?**) or under **No devices yet**. It looks for a VPN first,
  then checks the device, and shows three pictures to compare on the two
  devices ("Do the pictures match?"): the same pictures mean the same
  network. It also lists every File Syncer it hears, with why one may be
  missing ("Not added", "Not set up", version 1); under a device that is
  "Not added" it says what that means, with **Add another device**.
  **Copy report** asks
  first, then copies what it saw as text, to send to us: device names,
  local addresses and recent connection events, never the key, file names
  or what you sent.
- **Logs, when something goes wrong** (**Settings → App → Logs**): the
  app writes down what it does (searches, devices found and lost, sends
  and arrivals) and keeps it for a week on the device. **Copy the last
  hour**, **the last 24 hours** or **the last week**, and paste it into a
  message to whoever helps you. It names your devices and their local
  addresses; it holds no texts, keys or codes.
- **Your devices share a key that only they know.** They see only each
  other, and what they send each other is encrypted. Several people on
  one network each see only their own devices.
- **English, Russian and Serbian.**

More pictures of every screen are in [`designs/`](designs/README.md).

## Download

| For | Download | Then |
|---|---|---|
| **Windows** 10 or 11, 64-bit | [FileSyncer-windows-setup.exe](https://github.com/Amsterdamys/file-syncer/releases/latest/download/FileSyncer-windows-setup.exe) | Run it. |
| **Mac**, macOS 12 or newer | [FileSyncer-macos.dmg](https://github.com/Amsterdamys/file-syncer/releases/latest/download/FileSyncer-macos.dmg) | Open it and drag File Syncer onto Applications. |
| **Android** phone, Android 7 or newer | [FileSyncer-android.apk](https://github.com/Amsterdamys/file-syncer/releases/latest/download/FileSyncer-android.apk) | Open the file on the phone. |

These links always give the newest version. Every version, with what
changed in it, is on the [Releases](https://github.com/Amsterdamys/file-syncer/releases) page.

What you should know first:

- **What is sent is encrypted, and only your own devices can reach each
  other** (since version 2.0). What it does not hide is under
  [Security](#security).
- **Version 2.0 does not talk to the versions before it.** Update every
  device, and add each one again, once: see
  [Connecting your devices](#connecting-your-devices).
- **The apps are not signed with a paid developer certificate,** so each
  system warns once before it lets you install. The steps below say what
  to click.
- **All devices must be on the same network:** the same router, by Wi-Fi
  or by cable. A VPN on a device can hide the others from it.
- **There is no app-store version.**

## Install

Install it on every device. On the first one choose **Set up my first
device**; then add the others from it, with six digits:
[Connecting your devices](#connecting-your-devices) says how.

### Windows

1. Run `FileSyncer-windows-setup.exe`. Windows may say **Windows protected
   your PC**: click **More info**, then **Run anyway**.
2. It installs for you alone, without administrator rights, adds **File
   Syncer** to the Start menu and starts it.
3. **Windows asks whether File Syncer may be reached from the network.**
   Choose **Allow access**, with the box ticked for the kind of network
   the PC is on: Windows calls many home networks "Public". If the
   question was closed without Allow, the other devices still list the PC
   but can send nothing to it. Then allow File Syncer under Windows
   Security → Firewall & network protection → Allow an app through
   firewall.

To remove it: Settings → Apps → File Syncer → Uninstall.

### Mac

1. Open `FileSyncer-macos.dmg` and drag **File Syncer** onto
   **Applications**. Then open it from Applications.
2. macOS says that it cannot check the app. Close that message, open
   **System Settings → Privacy & Security**, scroll down to the line about
   File Syncer and click **Open Anyway**. This is needed once.
   With this repository on the Mac, `make allow` in Terminal does the
   same for the app in Applications (`make allow APP="/path/to/File
   Syncer.app"` for one somewhere else): it takes away the mark macOS
   puts on what a browser downloaded, and changes nothing else.
3. On the first run macOS asks three things; allow all three:
   - **Notifications**: a banner at the top right. Choose **Options →
     Allow**. If the banner goes away unanswered, macOS counts that as
     "no"; turn notifications on under System Settings → Notifications →
     File Syncer.
   - **Devices on the local network**: this is how devices find each
     other.
   - **The Documents folder**: where received files go at first.

### Android

1. Open `FileSyncer-android.apk` on the phone. Android asks whether the
   browser or the file app may install apps: allow it. If Play Protect
   warns about an unknown app, choose to install anyway.
2. Open File Syncer. It asks for no access to your files: it saves what
   it receives into `Download/File Syncer` and reads only what you
   choose to send. (On Android 10 and older it asks once, **Allow file
   access**: there it cannot save into `Download` without.)
3. Allow notifications when asked.

If the phone says only **App not installed**, download the file again.
On a Samsung phone, **Auto Blocker** stops every app that doesn't come
from a store, also when it is updated later: turn it off under Settings
→ Security and privacy → Auto Blocker.

Tested on Android 13 (a Xiaomi phone) and Android 15 (an emulator).

### Updating

From version 1.3.0 the apps look for a newer version themselves and
show **Update available** when there is one (before the version after
2.1.2 the page was a question, **Update File Syncer?**, with **Update**
and **Not now**). Up to version 1.4.0 they look once a day. From version
1.5.0 they look every two hours while the app runs (a phone: when it is
opened). The page names the version you have and the new one
(`File Syncer 2.1.0 → 2.1.2`) and lists what the new version brings
under **What's new in 2.1.2**; for each version you skipped there is a
row, **Also included in 2.1.1**, that opens that version's lines.

- **Windows:** **Update now** downloads the new version, installs it and
  starts File Syncer again. There is nothing else to do. The window
  comes up for the question by itself, also when it was closed.
- **Android:** **Update now** downloads the new version and hands it to
  Android. The first time, Android says that File Syncer isn't allowed to
  install apps: tap **Settings** there, turn **Allow from this source**
  on, and tap **Update** when Android asks. Later Android asks only that
  last question, or updates without asking. Either way it closes the app
  while it replaces it: open File Syncer again afterwards. On many
  phones receiving in the background starts again by itself; on some
  (seen on a Xiaomi) only when the app is opened.
- **Mac:** **Open download page** opens the download page in your
  browser. Replace the app in Applications with the new one, then open
  File Syncer again.
- **iPhone and iPad:** build the new version from the code.

**Later**, the cross and the arrow close the page about that version
until the next day; a version that comes out meanwhile is offered when
the app finds it. The first time File Syncer starts as the new version
after an update that was begun from inside it, it says **You're up to
date** with the version, once.
In the settings, **Check for updates** looks at once, whenever you
like, and the switch **Check automatically** turns the app's
own looking off. With no internet nothing happens, and the app tries
again later. An update waits while files are being sent or received.

For this the app asks GitHub, where the versions are published, which one
is the newest. It is the one thing the app uses the internet for:
see [Security](#security).

**Version 1.2.0 and older don't do this.** Update them by hand, once:
download the newest file and install it over what you have. Run the new
setup on Windows, replace the app in Applications on a Mac, open the new
file on Android. Names and settings stay.

Don't uninstall the phone app to update it: that wipes the phone's name,
its key and its settings, and it has to be added to your devices again.

After an update that changes how devices talk, update all your devices: an
old and a new version may not find each other. Version 2.0 is such an
update, and more: each device is added again, once (below).

## Connecting your devices

**A one-minute video inside the app shows these steps** (from version
2.1): **Watch how it works** on the first start, or in the short guide
that the **?** button at the top of the settings opens (it was on the
main screen before). The guide ("How to use
File Syncer") says the four steps in a few lines (connect your devices,
choose who gets a copy, pick what to send, review and send) and has
**Add another device**. The video
plays without the internet and starts with the sound off.

Your devices share a key that only they know. Only devices with the same
key see each other, and what they send each other is encrypted. The key
is never shown, and you never type it: six digits stand in for it, once,
when a device is added.

**The first start** shows **Connect your devices** before anything else:

- **Set up my first device** makes a new key at once. There is nothing
  to show or remember.
- **Join my devices** asks for the six digits that a device of yours
  shows under **Add another device**, and joins your devices with them.

**Add another device** is in the settings (the gear), in the section
**Devices**, under **Connect your devices**, and on Home while no device
is added yet. It shows six new digits and
"Expires in 4:52". On the new device choose **Join my devices** and type
them. Both devices then say "Connected" and "Added: Pixel 8", with the
new device's name, and the new device sees all the others at once.

- The digits work only while **Add another device** is open. It closes
  after five minutes, when a device was added, after three wrong tries,
  or when you leave the page. **Show a new code** gives new digits.
- Wrong tries can come from someone else on the same Wi-Fi as well; the
  device that adds says so when three of them have closed it.
- If the new device says "No device is showing a code right now", open
  **Add another device** on one of your devices, on the same Wi-Fi, and
  type its digits again.
- While **Add another device** is open, the device stays awake, so that
  the new one finds it.

**Join my devices** is also in the settings of a device that is already
in, beside **Add another device**: it leaves its devices and joins the
ones whose digits you type. When the device found others of its own in
its last search, the page says so before you join: "Joining will
disconnect this device from your current devices." So type the digits on
the device that is to join, never on the one whose devices should stay
together.

**Reset encryption** (Settings, **Devices**, **Encryption & recovery**) is
for a device that was lost: it makes a new key on this device, and every
other device has to be added again, with **Add another device** from
this one. It asks first. The lost device keeps the old key, which nobody
uses any more. The page then says "New key created", with **Add another
device** on it. A send that was on its way when the key changed stops:
"Stopped: this device has a new key."

**Version 2.0 does not talk to the versions before it.** Update every
device, then add each one again, once: after the update each device shows
**Connect your devices**. Choose **Set up my first device** on one of
them and add the others from it. Until a device of yours has 2.0, the
updated ones list it as "update File Syncer there"; it cannot be ticked,
and nothing is sent to it. (That is so for a device that had the same
six-digit code under version 1; any other old device is simply not
found.)

What the key protects, and what not, is under [Security](#security).

## Build it yourself

You don't need this to use the app. Build it yourself to change it, or to
have it on an iPhone or iPad. (Up to version 1.5 a build of your own was
also a closed circle, by the secret token built into it. Since 2.0 every
person's devices are a closed circle, by their own key, and the token no
longer decides who may talk.)

You need:

- **A Mac** with macOS 12 or newer and Xcode. No Apple developer account is
  needed.
- **An Android phone** and a USB cable.
- **[Flutter](https://docs.flutter.dev/get-started/install)** 3.47 or
  newer, set up for macOS and Android (`flutter doctor` shows what is
  missing).
- **adb**, which comes with the Android SDK in its `platform-tools` folder.

### 1. Get the code

```sh
git clone https://github.com/Amsterdamys/file-syncer.git
cd file-syncer
```

### 2. The Mac app

```sh
tool/install_mac.sh
```

It creates your build's secret token (once), builds the app, puts it into
`/Applications` and opens it. On the first run macOS asks three things;
allow all three:

- **Notifications**: a banner at the top right. Choose **Options → Allow**.
  If the banner goes away unanswered, macOS counts that as "no"; turn
  notifications on under System Settings → Notifications → File Syncer.
- **Devices on the local network**: this is how devices find each other.
- **The Documents folder**: where received files go at first.

Then choose **Set up my first device**.

Install the Mac app first: building the phone app needs the token that this
step creates.

### 3. The phone app

Plug the phone in over USB with USB debugging turned on (on some phones
also "Install via USB").

```sh
cd app
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Open File Syncer on the phone:

1. On Android 10 and older, tap **Allow file access** and allow it. A
   newer Android asks nothing here.
2. Choose **Join my devices**. On the Mac open **Settings › Devices ›
   Add another device**, and type the six digits it shows on the phone.
3. Allow notifications when asked.

The Mac now appears under **Send to** on the phone, and the phone on the
Mac. Tick it there to send to it.

### 4. A Windows PC

The Windows app is new: it was built and tried on one Windows 10 PC.

The PC needs git and Flutter set up for Windows (`flutter doctor` asks for
Visual Studio's C++ build tools). Get the code there as in step 1. Then
copy the file `protocol/lib/token.dart` from the Mac into the same place
on the PC, by hand: it is not in git, on purpose, and the build needs
it. Then, in the project's folder:

```powershell
powershell -ExecutionPolicy Bypass -File tool\install_windows.ps1
```

It builds the app, puts it into your own programs folder, adds **File
Syncer** to the Start menu and starts it. No administrator rights are
needed.

- **Windows asks whether File Syncer may be reached from the network.**
  Choose **Allow access**, with the box ticked for the kind of network
  the PC is on: Windows calls many home networks "Public". If the
  question was closed without Allow, the other devices still list the PC
  but can send nothing to it. Then allow File Syncer under Windows
  Security → Firewall & network protection → Allow an app through
  firewall.
- Choose **Join my devices** and type the six digits that **Add another
  device** shows on the Mac.

### 5. An iPhone or iPad

**New on 2026-12-02.** It was put on one real iPad with the steps below;
most of what it does was tried only in Apple's simulator so far. There is
no download for it: Apple lets an app onto
an iPhone or iPad only from the App Store, from TestFlight, or from Xcode
on a Mac with your own Apple ID.

You need a Mac with Xcode and the project set up as in steps 1 and 2.

1. In Xcode: **Settings → Accounts**, sign in with your Apple ID.
2. Connect the iPhone or iPad with a cable, unlock it, tap **Trust**, and
   turn on **Settings → Privacy & Security → Developer Mode**.
3. Tell Xcode to sign the app with your account: open
   `app/ios/Runner.xcworkspace` in Xcode, click the blue **Runner** at the
   top of the left column, then **Runner** under **Targets**, then the tab
   **Signing & Capabilities**, and choose your name at **Team**. Signing
   in under Accounts is not enough without this choice. If Xcode then
   says that the identifier is not available (an identifier belongs to
   the first Apple account that used it), change **Bundle Identifier**
   just below to one of your own, for example with your name at the end.
   Quit Xcode afterwards.
4. Build and install:

   ```sh
   cd app
   flutter build ios --release
   xcrun devicectl list devices            # find your device's name
   xcrun devicectl device install app --device "<its name>" build/ios/iphoneos/Runner.app
   ```

5. On the device: **Settings → General → VPN & Device Management**, trust
   your own Apple ID. Then open File Syncer.
6. **The first start asks whether File Syncer may find devices on your
   local network. Choose Allow**; without it nothing is found.
7. Choose **Join my devices** and type the six digits that **Add another
   device** shows on the Mac.

With a free Apple ID the app stops opening after seven days and has to be
installed again (it keeps its settings); with a paid Apple developer
account it lasts a year.

### Updating your own build

An app you built doesn't look for newer versions and shows only its
version in the settings: it is not the published app.

Run the same commands again. On the phone always use `adb install -r`.
**Never use `flutter install`, and don't uninstall the app:** both wipe the
phone's name, its key and its settings, and it has to be added to your
devices again.

### Giving your own build to your family

- **Another phone:** send them the file
  `app/build/app/outputs/flutter-apk/app-release.apk` from your build and
  let them install it.
- **Another Mac:** run `tool/install_mac.sh` there, in that Mac's own copy
  of the project.

Then each person chooses **Set up my first device** on their first device
and adds their others from it. Everyone sees only their own devices. A
device is in one person's devices only: sending to somebody else's devices
is not what the app is made for.

## How it works for you

- **Your devices.** They share a key that only they know; only devices
  with the same key see each other. A new device asks at its first start:
  **Set up my first device** on your first device, **Join my devices**
  on the others. The settings have **Add another device**, **Join my
  devices** and **Reset encryption**: see
  [Connecting your devices](#connecting-your-devices).
- **Names.** Each device has a name, shown on the others. It starts as the
  system's name ("Pixel 8") and can be changed in the app: in the window on
  the Mac, behind the gear on the phone.
- **Send to.** Home lists your devices, each with its own box: first
  those found on the network right now, then those that were reached
  before and are not around at the moment (the app remembers each device
  of yours it has reached, and when). A device is listed only once it
  has proved that it is one of yours, by holding your key. Tick one or several (**Select
  all** ticks every one that can be ticked); the tick counts at once,
  there is nothing to confirm. Your choice is remembered. A device that is not around
  right now is marked "Not found in last search"; it can be ticked all
  the same, and what you send then waits for it for up to ten minutes.
  When this device gets a key (the first start,
  joining your devices, Reset encryption), the list looks again at once
  with it. Joining other devices or resetting the encryption unticks
  every device and forgets the devices of before: they were of the old
  key. The files you received stay where they are. A device of yours that still has version 1 says
  "update File Syncer there": it cannot be ticked, nothing is sent to
  it, and with only such a device ticked the cards under **What to send**
  are off. No device is ticked for you: a device that is found for the
  first time waits for your tick. Two devices with the same name each
  show "ID ending" and four characters, to tell them apart. A device
  whose app was installed again is a new device to the others; when it is
  found under the same name as a ticked device that is not, it takes that
  one's place and tick by itself. (So give your devices different names.)
  The cards under **What to send** are off until a device is ticked, and
  while a send is on its way; ticks can be changed meanwhile, and count
  for the next send (the heading then reads **Next send**). What is already on its way keeps its devices.
  You can put the devices in an order of your own: hold one until it
  lifts and drag it onto another (with a mouse, drag it), and the two
  swap places (the other one moves aside at once, to show where each
  will be when you let go); or choose the hint under the devices, or **Help →
  Reorder devices**, and then two devices one after the other; or press
  Alt (Option) with an arrow. From your first move on the list stays in
  your order, new devices join at the end, and what is ticked stays
  ticked. The ticked devices still stand first and the offline ones
  last, each group in your order. The order is kept on this device only.
- **Several devices.** (New in 2.0.) With several devices ticked,
  each card sends to each of them, one device after
  another; the devices that are around go first. A device that is asleep
  is waited for (see below) while the others get theirs, and what one
  device does (declines, is busy, loses the connection) changes nothing
  for the others. The page of such a send has a row for each device
  with how it stands ("Sent", "Looking for it…", "Waiting for an
  answer…", "Now" with a bar, "Waits its turn", "Waiting · about 9 min
  left", "Not found"), and under them the files for the device that is
  being sent to. **Stop sending** stops everything of that send that is
  not over; what a device already has stays there. At the end one line
  says who got it: "Sent 3 to Pixel 8 and Windows laptop. iPad wasn’t
  found."
- **Files, Media, Folders.** On a computer you can also drag files and
  folders from Finder or Explorer onto the main screen of the window,
  paste the ones you copied there (⌘V, on Windows Ctrl+V), or send them
  straight from the right-click menu: **Share → File Syncer** on a Mac,
  **Send to → File Syncer** on Windows. A Mac shows it there after you
  switch it on once: open **System Settings → General → Login Items &
  Extensions**, find **File Syncer** under **Extensions** and turn it on.
  With no device chosen, the
  shared files wait on the main screen until you choose one.
  Nothing is sent when you pick files, a
  folder, or photos and videos. A page, "Review before sending", first
  asks each device which of the files it already has. A file counts as
  already there only when a file with the same name lies in the same
  folder there and its contents are exactly the same; nobody on the
  other device is asked for this, and nothing is written. Then the page
  says, for each device, how many files are new and how many are
  already there ("3 new files", "5 files are already on MacBook Pro"),
  and a tap on either shows which. Files that are already there are
  skipped. If you want them once more, check **Save all 5 as copies
  anyway** for that device: they are sent again and saved beside the
  originals under numbered names ("Coast (2).mov"); the originals stay
  as they are. Under the cards stands what will travel ("12.0 MB to
  send · 1.2 GB to skip"), and the button says it too: "Send 3 new
  files", "Send 3 files + 5 copies", "Send to 2 devices", or **Done**
  when every device has everything. A file with the same name and other
  contents is sent, and saved with a number beside the one that is
  there. If a file could not be checked, the page names it and Send
  stays off until you **Check again** or take the file out. **Edit
  files** opens the list with a checkbox for each file: uncheck what
  should not go, and **Review N files** checks the rest again. The
  lists show each file's size, the day it was last changed ("18 MB ·
  Dec 12, 2026", where the device knows it: on an iPhone or iPad it
  does not, and for a file that had to be copied only sometimes) and
  the folder it lies in; **Sort by** shows them as you picked them
  (**Original**), by **Size** or by **Date**, and only changes what you
  see. **Cancel** drops the list. A device that is offline is checked
  when it connects, before anything is sent to it. A device with an
  older version of File Syncer cannot be asked: it gets every file, as
  before, and the page says so (and, for a folder, that it may save the
  files without their folders). The
  page then shows
  the send: each device with a bar
  for its files, the percentage, how much is through and the time left
  ("55% · 2.1 MB of 3.8 MB · about 1 min left"), a check when a file has
  arrived. Files that were skipped stand in a group of their own
  ("Skipped · 5 — already on MacBook Pro"), a copy says "Copy" and then
  the name it was saved under, and the end says "3 sent · 5 skipped" or
  "3 sent · 5 copies saved". Up to three files travel at the same time. **Hide** only puts
  the page away, the send goes on; its panel on home brings it back.
  **Stop sending** stops the send. On a computer the page fills the
  window. Escape closes the review.
- **Text.** A page with a field, ready for typing as soon as it
  opens; **Cancel** (or Escape) closes it and drops what you typed. A text
  that was sent but did not arrive is kept: **Text** opens with it
  again.
- **Receiving.** Files are saved under their own names; a file that is
  already there is never replaced, the new one becomes `name (2).ext`.
  When the first file starts to arrive (with **Ask me first**, at
  **Save**, every file still waiting), a page opens on the receiving
  device with who sends, the files and a bar under each, **Stop
  receiving** and **Hide** (the app must be on the screen to see it: a
  Mac's window may be closed, a phone may be in a pocket, and the files
  arrive all the same). When all is saved, **Close** and where the files
  are. A file that is saved shows itself small there, and a tap opens
  it. Stopped, or a file lost: it stays and says how many were saved.
  A send of your own and an arrival each have their own panel on home.
  What is over is shown while the app is open: leave the app on a
  phone, or close the window on a computer, open it again, and you
  are on home; **Activity** has what was
  sent and received. What is still going keeps its page.
- **What runs.** Home shows a panel above the devices for what runs or
  needs a look: soft violet for a send and for files arriving, amber
  for what waits or did not go. Tap a panel to open its page; **Stop** is
  on that page. A send that went well leaves nothing on home. A problem
  of the device is an amber line above everything, never hidden by a
  transfer. With more than two things going on, **View all N transfers**
  stands under the two panels.
- **Big files.** While files travel, the panel on both devices
  shows a bar for all of them together, the percentage, how much is left
  and about how long ("143.7 MB left · ~11 sec"); the page of the
  transfer says more.
  **Stop** there stops the transfer on either device: the file that was not
  finished is removed from the receiving device, files that arrived whole
  stay. A transfer that broke off starts that file again from the
  beginning. The Mac and the phone stay awake while files travel; closing
  the Mac's lid still stops it.
- **A device that isn't answering.** If the device you send to is asleep,
  or File Syncer isn't open there, the send waits for 10 minutes:
  "Waiting for iPad. Open File Syncer there." Open the app on that device
  and what waited goes by itself. Meanwhile you can send more: to the
  same device (it goes after what already waits for it, and all of it
  then waits 10 minutes from that moment) or to another one (it goes at
  once). The card's **Stop all waiting sends** gives up everything that
  waits. If something else fails in the meantime, its line stands in red
  under the waiting. While anything waits, the sending device is kept
  awake as during a transfer: a Mac does not sleep by itself, a phone or
  tablet keeps its screen on while File Syncer is on it. The waiting ends
  when you quit File Syncer on the device that sends. A transfer that
  broke off in the middle is not sent again by itself. The page of a send
  that waits says so too; put away with **Hide**, it opens again by
  itself the moment the device answers.
- **A computer on a cable.** The devices need not all be on Wi-Fi: one
  can be on the router by cable. Some routers keep a device on a cable
  and a device on Wi-Fi from seeing each other's announcements, and then
  neither lists the other. So a device also asks every address of your
  home network directly who is there. If a Windows PC is listed but
  nothing reaches it, its firewall is in the way: see the Windows steps
  under [Install](#install).
- **A device that still has version 1** cannot send to a device with 2.0,
  nor receive from it. Update it, and add it again: see
  [Connecting your devices](#connecting-your-devices).
- **Ask me first.** With this on, a device asks before it saves files,
  and names the files with their sizes and the folder they go to. The
  question is a page inside the app on every system (a computer brings
  its window forward for it); a long list scrolls in its card while
  the sender, the count, the folder and the two buttons stay in place
  (a sender that names only some of its files has "and 12 more" at the
  end). When a folder is sent, the question shows the folders
  with their files under them (when the sending device has the version
  after 2.1.2; an older one lists plain names). When the sender
  checked for duplicates first, the question says what comes: "Save 3
  new files and 5 copies?", with the size of the new files, the size of
  the numbered copies and how many files were already here and are
  skipped; your original files stay unchanged, and the buttons are
  **Decline** and **Accept**. (The check itself asks nobody and writes
  nothing.) Only **Save** (or **Accept**) or
  **Decline** answers it; on an Android phone the Back button declines
  too. After **Save**
  the page
  with the bars opens. A text is never asked about, because it is only
  shown.
- **A received text** is not saved and not copied by itself. It shows
  who sent it, with **Copy** as the main button, **Close** beside it,
  and **Save as file** (into the receiving folder) above them. Copy and Save as file leave the page open and
  say what they did ("Copied", "Saved as …" with the file's name).
  Texts can be up to 1 MB. A newer text opens over an older one. The
  older one goes if you had copied or saved it, and any text left open
  goes by itself after 12 hours.
- **A text that couldn't be sent** is still in the **Text** box the
  next time you open it. While a text waits for its device the box is
  empty, for the next one. A text sent to several devices is back in the
  box unless every one of them got it; sending it again sends it to all
  of them, so a device that had it gets it a second time.
- **Recent files** (on a computer). The first card under **What to send**
  lists the newest files on this computer, whatever they are: photos,
  videos, documents, or what another device just sent. Tick what you
  want; **Review** goes on as usual. It shows the 300 newest, by the day
  they came or were last changed.
  - The sign with two arrows shows a file **in full size**: a picture,
    which two fingers or two taps bring near; a film, which plays; on a
    Mac the first page of a document. Swipe to the next file (on a
    computer use the arrow keys), and press **Select** there to tick
    it. What the app cannot show has **Open in another app**.
  - The button at the top right changes between the **list** and
    **squares**. The app remembers which.

  A Mac asks once each for Desktop, Documents and Downloads
  before File Syncer may look there. A phone or tablet has no such
  list: Android shows an app the phone's files only with access to all
  of them, which File Syncer does not ask for, and iOS does not let an
  app see your files at all.
- **Share by link.** For somebody who does not have File Syncer. Press
  **By link** beside **What to send** and choose the files (or press
  **Share by link** on **Review before sending**, or under files that
  another app shared). The **i** at the top of the page that opens says
  in short how it works. The page shows a link and a six-digit code:
  **Send link and code** opens the phone's list of apps, **Copy link and
  code** puts both on the clipboard for any messenger. The other person
  opens the link in a browser on the same Wi-Fi, types the code and
  presses **Download** at each file; a picture is shown at once. A break
  of the Wi-Fi does no harm, the download goes on where it was. After
  several presses in a row the page asks for one more, **Save**, at some
  of the files: a browser saves only one for each press.
  - The link works for **one hour**, and no longer than you want: **Stop
    sharing** ends it at once, and so does quitting the app. Five wrong
    codes close it too. Every link has a new code.
  - The page says whether somebody opened it and which files they have;
    while it works, Home has a panel for it.
  - Only the files you chose can be reached, and one link works at a
    time.
  - A phone keeps sharing with the screen off; its notification says so.
    An iPhone or iPad shares only while File Syncer is on the screen.
  - Chrome asks whether to keep some kinds of files (a PDF, for example),
    because the page has no certificate: choose **Keep**.
  - It does not open? A guest Wi-Fi often keeps devices apart, and a VPN
    on either device hides them from each other.
- **Activity.** The clock in the top bar opens the history of what
  this device sent and received: each day with one card for each
  transfer, the newest first. A closed card shows its first files
  small. The arrow at a card's end lists its files under it; a tap on
  the card opens the transfer, and a file opens its record: when, how large, to or from which
  device, where it is on this device, and how it went for each device
  (**Delivered**, **Already there**, **Not sent**, **Declined**,
  **Stopped**, **Received**, **Not saved**). **View file** opens it with
  the program or app the device has for it, and **Show in Finder**
  (**Show in Explorer**, **Show in folder** on Android) shows it in its
  folder; an iPhone or iPad opens the folder in Files. You can search by
  file, folder or device, show only what was sent or received, and
  filter by device or by kind (photos and videos, documents, text,
  folders, auto-sync, what needs attention). A wide window shows the
  list and the record side by side. A text is listed as a fact, without
  its words: they are not kept. The history stays on this device and is
  never sent anywhere. **Settings → App → Privacy → Activity history**
  turns the small pictures of photos off and has **Clear history**,
  which removes the records and nothing else: your files, transfers
  under way, devices and auto-sync folders stay as they are.
- **Sending again from Activity.** A file that did not get to a device
  has a button on its record: **Retry for iPad only** when another
  device has it, **Send again** otherwise; a transfer has **Retry 5
  unfinished files**, which leaves out what was delivered. Each opens
  **Review before sending** first: nothing goes until you press
  **Send again** there, and **Cancel** brings you back to the record.
  While the device is away the review says so and waits; it does not
  send by itself when the device is back. If the original was moved or
  deleted, **Choose original again** opens the chooser; on an Android
  phone also for a file that was chosen with **Files** or **Folders**,
  which the phone lets File Syncer read only for that send. What you send
  again is a new entry; the old one stays as it was. Something that did
  not arrive on this device has no retry here: ask the sender.
- **Help.** The question mark is at the top right of the settings, on
  every section. It opens the short guide with the video, **Reorder
  devices** and **View activity**.
- **Light and dark.** The app follows the system's light or dark mode.
  **Settings → App → Appearance** has **System**, **Light** and **Dark**:
  Light and Dark stay whatever the system does, also after a restart.
  The moon or the sun in the top bar, before the clock, is the
  short way: the moon switches to dark, the sun to light, and what you
  were doing stays as it was. The choice is this device's own; your other
  devices keep theirs.
- **Languages.** English, Russian and Serbian (Latin script). The app
  follows the system's language, also when you change it while the app
  runs; **Language** in the settings sets another one.

## Auto-sync folders

A folder can be copied to your other devices by itself: every new file
that appears in it goes to the devices you chose, with nothing to tap.
Screenshots are the usual case.

- **Set it up** on the device that has the folder: the row **Set up
  auto-sync** on Home (at the foot on a phone, under the devices on a
  computer), or **Settings → Devices
  → Auto-sync folders**. Once there are folders, that row of Home says
  how they stand ("Auto-sync: 3 folders · Active") and opens them. Choose the folder, choose **New files only**
  or **Existing and new files**, choose the devices, review, **Start
  auto-sync**. On the review of a folder you were about to send there
  is also **Auto-sync this folder**.
- **Each device asks once**: **Allow auto-sync?** shows whose folder
  it is, where the files will be saved and what happens after they
  arrive. After **Allow** that folder's files come without a
  question. **Settings → Receiving → Incoming folders** lists what a
  device receives; **Stop receiving** ends it there at once.
- **One way, adding only.** Files are copied from the folder to the
  other devices. Deleting or changing a file on one side changes
  nothing on the other, and no file is ever replaced.
- **It works while File Syncer runs.** A device that was away or
  closed gets what it missed when it is back.
- **A Mac, a Windows PC and an Android phone can share a folder this
  way. An iPhone or iPad can only receive.**
- **On an Android phone** the folder is chosen in Android's own folder
  chooser, and File Syncer may then read that folder and nothing else.
  Android does not let the whole storage or `Download` itself be
  chosen; a folder inside them is fine. A folder that was set up with
  version 2.7.0 or older is chosen once more: it says **Folder access
  lost**, with **Choose folder again**. When a folder that had files
  suddenly shows none, it says **No files found in this folder**:
  restart the phone and tap **Check now**, or, if you emptied it
  yourself, **The folder is empty**.
- **Every device needs this version.** A device with an older one is
  listed as "Needs an update" and is sent nothing by itself.
- **Pause**, **Check now** and **Stop sync** are on the folder's page.
  What was already copied stays where it is.
- **The small "i"** beside **Auto-sync folders** and **Incoming
  folders**, and at the top of each of their pages, says in a few
  lines how it works.

## Mac

- **The window:** home is for sending: the devices with a box each,
  **Files**, **Text** and **Folders** (beside them in a wide window, in
  a row under them in a small one), and above them a panel for whatever runs. **Settings** (the button in the
  bar, or ⌘, ) has its own page with three sections. **Devices**: **Add
  another device**, **Join my devices** and **Check connection** come
  first, then this Mac's name with **Rename**, **Device type**,
  **Auto-sync folders** and **Encryption & recovery** (with **Reset
  encryption**). **Receiving**: **Save automatically** or **Ask
  me first**, the folder for received files with **Change folder** and
  **Show in Finder**, and what happens after files are saved: **Just
  notify me** or **Show in Finder**. **App**: the language, **Start at
  login**, the app's version with **Check for updates**, and **Check
  automatically**. The window opens at 810 × 620
  and can be made as small as 420 × 540; the title bar has the colour of
  the app's bar. ⌘, does nothing while a page or box (a send, the text
  box) is open, so that it keeps the keyboard.
- **In the background:** closing the window (its red button, or ⌘W)
  keeps the app running behind
  its menu bar icon. Open it again from the menu bar icon, Spotlight or
  `/Applications`. **Start at login** is a switch in the window.
- **The menus** at the top of the screen are in the app's language.
  **Help → File Syncer Help** (⌘?) opens the short guide.
- **Received files** go to the folder shown in the window; at first that is
  `~/Documents/phone-screenshots`. A notification appears; clicking it
  selects the new files in Finder.
- **Log:** `~/Library/Logs/screensync.log`
- **Uninstall:** quit the app from its menu bar icon, then
  ```sh
  rm -rf "/Applications/File Syncer.app"
  rm -f ~/Library/LaunchAgents/dev.screensync.mac.plist
  rm -rf ~/Library/Application\ Support/dev.screensync.mac
  rm -f ~/Library/Logs/screensync.log
  ```

## Windows

- **The window** is the Mac's, with "This PC" and **Show in Explorer**.
  The question about incoming files and a received text appear inside
  the window: the question as a page, the text in a box. There are no
  Windows notifications.
- **In the background:** closing the window takes it off the taskbar and
  the app keeps running: its icon stays next to the clock. A click on
  the icon opens the window; the right mouse button gives **Quit**, which
  is also the row **Quit File Syncer** in **App** of the Settings page.
  Ctrl+, opens Settings. Starting File Syncer a second time brings the
  running window back.
- **Received files** go to the folder shown in the window; at first that
  is `Downloads\File Syncer`. A name that Windows cannot store is
  changed: `a:b?.txt` is saved as `a_b_.txt`.
- **When files arrive,** their folder opens in Explorer on top of the
  other windows, with the new files selected. If the folder is open
  already, that window is used. While you are typing in another program
  the keyboard stays there. To switch this off, set **After saving** to
  **Just notify me**; then only the line at the bottom of the window says
  what arrived.
- **The PC is not kept awake** while files travel; the Mac is.
- **Log:** `%LOCALAPPDATA%\File Syncer\file-syncer.log`
- **Uninstall:** Settings → Apps → File Syncer → Uninstall. Your settings
  and the log stay behind in `%APPDATA%\File Syncer` and
  `%LOCALAPPDATA%\File Syncer`; delete those folders by hand. (A copy
  installed with `tool\install_windows.ps1` has no entry there: turn
  **Start at login** off, click **Quit**, then delete
  `%LOCALAPPDATA%\Programs\File Syncer` and **File Syncer** in the Start
  menu as well.)

## Phone

- **No access to your files.** File Syncer asks Android for none (on
  Android 11 and newer). It saves what it receives, and reads only what
  you choose: files in Android's file chooser, photos and videos in its
  photo picker, a folder in its folder chooser.
- **Received files** go to `Download/File Syncer` at first and show up in
  the gallery and the file apps. **Change folder** in the settings
  (**Receiving**) opens Android's folder chooser: pick a folder inside
  `Download` or `Documents`. Android lets an app save files of every
  kind only there; of any other folder the app says **This folder can't
  be used**. If the folder you chose with an older version is elsewhere,
  Home says **Can't save to this folder. Choose another one.**
- **Settings** (the gear): three sections. **Devices**: **Add another
  device**, **Join my devices** and **Check connection** come first,
  then this phone's name with **Rename**, **Device type**, **Auto-sync
  folders** and **Encryption & recovery** (with **Reset encryption**);
  each opens its own page. **Receiving**: **Save
  automatically** or **Ask me first**, **Save files to** with **Change
  folder**, and **Receive when closed**. **App**: the language (its own
  page; a tap applies it and returns) and the app's version with **Check
  for updates** (tap it to look for a newer one) and **Check
  automatically**. On a tablet the settings are no wider than 620.
- **Share from any app.** File Syncer is in Android's share sheet. In
  the gallery, a file manager, a browser or a messenger, choose
  **Share** and then **File Syncer**: photos, videos, documents, any
  files, one or many; and text or a link.
  - With a device already ticked, the files open in **Review before
    sending**, as if you had chosen them with **Files**; a text opens in
    **Send text**, already written. Press **Send**: nothing goes before
    that.
  - Meant for another device? Press **Change devices** on that review,
    tick where the files should go (one device at least) and press
    **Done**: the review is then for those devices. The same button is
    on every review, also after **Files**, **Media** or **Folders**.
    Going back instead leaves the files waiting on Home, "3 files ready
    to send", until you press **Review** or **Cancel** there.
  - With no device ticked, Home holds them: "3 files ready to send".
    Tick where they should go and press **Review**. **Cancel** lets go
    of them.
  - Shared while you are reviewing other files, or while a send is
    running, they wait on Home in the same way, and your list is not
    touched.
  - If the other app does not let File Syncer read something, the app
    says how many files it could not read and goes on with the rest.
- **In the background.** With that switch on (it is at first), the phone
  receives whether the app is open or not, also after the phone was
  restarted or the app updated. Android shows a permanent notification,
  "Ready to receive", for it.
  - While the app isn't on screen, what arrives is a notification: files
    ("3 files received from…"), a text ("Text from…"), and with **Ask me
    first** the question, with **Decline** and **Save** right on the
    notification.
  - **A text can be copied right from its notification.** It shows the
    beginning of the text and a **Copy** button: one tap puts the whole
    text on the clipboard, and you stay in the app you were in. Tapping
    the notification itself opens File Syncer at the text. While the
    phone is locked, the notification says "Tap to open" in place of the
    words (**Copy** works there too); the words appear when you unlock.
  - With the switch off, the phone receives only while the app is on its
    screen, and the permanent notification goes.
  - Some phones (Xiaomi, among others) stop apps in the background on their
    own. If the phone stops being found after a while: Settings → Apps →
    File Syncer → turn **Autostart** on and set **Battery saver** to **No
    restrictions**.
  - **On a HONOR phone** File Syncer tells you once, on Home, which
    switch to change: Settings → Apps → App launch → File Syncer, turn
    **Manage automatically** off and leave the three switches on. The
    steps stay in **Settings → Receiving**, under **Receive when
    closed**.

## iPhone and iPad

The phone's app, with what iOS sets. **Tried mostly in Apple's simulator
so far;** on one real iPad it finds the other devices, sends and
receives.

- **It receives only while File Syncer is open on the screen.** iOS stops
  an app soon after it leaves the screen; there is no switch for that.
  While it is open and something is being sent or received, the screen
  stays on. What another device sends in the meantime waits there for up
  to 10 minutes: open File Syncer on the iPad or iPhone and it arrives.
- **Received files** are in the Files app under **On My iPad** (or **On My
  iPhone**) **› File Syncer**. The folder cannot be changed. **Open in
  Files** in the settings opens the Files app where that folder is; the Files
  app shows the folder once the first file has arrived.
- **Media** opens the photo library, **Files** the Files app, and
  **Folders** the Files app to choose one folder, which is copied for
  the send with everything in it (if a part of it is only in iCloud,
  File Syncer says that it could not read the folder and sends
  nothing). Pick as many photos or files as you like. File Syncer
  needs no permission for either: iOS hands over only what you picked.
  A photo or video goes as your library has it now, in its own format
  (also HEIC), with your edits. If iOS cannot hand over something you
  picked (a photo that is only in iCloud, with no internet), File Syncer
  says how many it could not read and sends the others.
- **Settings** (the gear): the same three sections as on Android.
  **Receiving** has the one folder, with **Open in Files**, and no
  switch for the background; **App** shows the version only. A new
  iPhone or iPad is called "iPhone" or "iPad": **Rename** it in
  **Devices**.
- **No notifications**: off the screen the app does not run.

## What home says

Under **Send to** the devices are a list, one to a row: a small
drawing of the device, its name, **Online** or
**Offline** (with when it was last reached), and a
ring at the end that holds a tick when the device is chosen. A green dot
in a row means the device is
online, a red ring that it is offline. An offline device can be ticked too: what you
send waits for it, up to 10 minutes. A device that goes to sleep sends
no goodbye: its row turns **Offline** at the latest a minute later, and
at once when something you send finds no connection to it. When you
press **Files**, **Text**, **Media** or **Folders**, the ticked devices
are also asked whether they are still there, so a sleeping one is
offline by the time you have chosen what to send. Under the devices a
line counts them
("2 online · 1 offline"), and **Search again** looks for them once more
(a phone also searches when you pull the page down from anywhere but the list of devices). The app looks for
devices only while you use it: a phone while its app is open, a computer
when you bring its window to the front. In the background it only waits
to receive. With more devices
than fit, the devices scroll by themselves and "1–4 of 12" jumps to the
next ones.

Above the devices stands a panel for each thing that runs or needs a
look, at most two at a time. A tap on a panel opens the page of that send
or arrival.

`X` and `Y` stand for the names of the devices. The lines are given here
in English.

| The panel says | What it means, and what to do |
|---|---|
| `Sending to X` (violet), with a bar and `143.7 MB left · ~11 sec · 1 more device` | Files are on their way to X, and the bar shows how far. A tap opens the page that shows each file; **Stop sending** is there. |
| `X needs to accept` (amber) | X is set to "Ask me first" and is showing its question. |
| `Receiving from X` (violet), with a bar | Files are coming in. A tap opens the page that shows each file; **Stop receiving** is there. |
| `Waiting for X` (amber), under it `7:48 left to reconnect` | X didn't answer. The send is tried again every few seconds for 10 minutes after your last send to X, and goes as soon as X answers: open File Syncer on X. You can go on sending meanwhile; `2 sends waiting` says how many wait. A tap opens the page, where the waiting can be stopped. |
| `Waiting for X`, under it `Busy · 7:48 left` | The same, but every device waited for is receiving from another device, or is asking its user about one. The send goes when it is free. |
| `Delivery incomplete` (amber), under it `2 unsent · Review` | A send ended and something did not go: a device wasn't found, declined, lost the connection, or still has version 1. A tap opens the page that says what happened for each device, where the missing files can be sent again. The panel stays until you have opened that page and closed it. |
| `Delivery incomplete`, under it `Text not sent · Review` | The text didn't reach every device. A tap opens the page that says which device has it and which has not. The text itself is kept: open **Text** to send it again. |
| `Receiving stopped` / `Receiving interrupted` | The transfer was stopped here, or broke off: the files that came whole are in the folder; for the rest, tap **Get the rest** on the page (both devices need the newest version), or send them again from the other device. A tap opens the page; the panel stays until you have looked. |
| `Files saved` (green), under it `From X` | Files arrived and were saved. It goes by itself after a few seconds. |
| `Choose a recipient to start sending.`, `Text is too long. Shorten your draft in Text and try again.`, `Something went wrong. Try again.` (amber, no page) | A line about something that could not start. A tap puts it away. |
| `No devices yet` (in place of the devices), under it `Add your other device here. It takes six digits, once.`, the button **Add another device** and `Already added? Open File Syncer on it, on the same Wi-Fi.` | None of your devices answered on this network, and none was reached before. A device is listed only once it has proved that it holds your key: one that was never added, or that started over with a new key, isn't found; add it with **Add another device**. A device that still has version 1 isn't found either, unless it had the same six-digit code (then it says `update File Syncer there`): update it and add it. **Check connection** beside **Search again** says more. |

**The page that follows a transfer.** A tap on a panel opens it; it also
opens by itself at **Send**. Its heading says what happens (`Sending`,
`Waiting for approval`, `Waiting for device`, `Delivered`,
`Delivery incomplete`, `Sending stopped`, `Timed out`). With more than
one device each has a tile with how it stands (`Sending · 28%`, `Next`,
`Needs approval`, `Offline`, `Delivered`, `2 not sent`); a tap on a tile
shows that device's files and changes nothing of the send, and
**Follow current transfer** goes back to the device that receives. The
files that move stay in sight under the panel (`Sending now`, up to
three, each with its own percentage); under them one list scrolls with
all the others: `Up next`, then `Not sent`, then `Sent` (`Not received`
and `Saved` when files come in). A file that has arrived moves down in
that list and the next one moves up. The words over the list (`Up next ·
8`, `Sent · 7`) lead to their files, and what you are reading stays in
its place while files finish. Where the page is short, the first of the
files that move is shown with "and 2 more". Files up to 200 MB go three
at a time, a larger one alone (`Large files transfer one at a
time.`). **Stop
sending** and **Stop receiving** ask first; **Hide** puts the page away
and the transfer goes on. When a transfer is over the page stays until
you press **Done**: it does not close by itself. When files did not
arrive, **Resend** stands beside each of them and **Resend all unsent**
beside **Done**: both first list exactly which files go to which
device, and send only those; a file a device already has is not sent to
it again. A file that fails again can be sent again. This works until
you press **Done** or quit File Syncer; after that, choose the files
and send them anew. If a file was moved or deleted meanwhile, it is
named and left out (`Needs attention`). For received files it
says where they were saved, and on a computer **Show in Finder** (or
**Show in Explorer**) opens that folder; on an Android phone, **Show in
folder**; on an iPhone or iPad, **Open in Files**. When files go out and come in at the same time, a phone and a
small window show two tabs, a larger window shows both side by side,
each with its own buttons.

The lines of a problem of this device, in an amber strip above
everything else on home, one at a time:

| It says | What it means, and what to do |
|---|---|
| `Other devices can't find this Mac…` | Allow File Syncer under System Settings › Privacy & Security › Local Network. |
| `Other devices can't find this phone. Check that Wi-Fi is on.` | The phone couldn't announce itself on the network. |
| `Can't save to this folder. Choose another one.` | The receiving folder can't be written to. |
| `Port 8765 is in use…` | Another program, or a second copy of File Syncer, holds the port. |
| `Notifications are off…` (on a computer, when there is no problem to show) | Files are still saved, but you aren't told. Turn notifications on in System Settings › Notifications. |

## Security

Since version 2.0 your devices share a key that only they know, and every
connection between two of them is encrypted (TLS).

Nothing is collected: there is no account and no server of ours. The
[privacy policy](PRIVACY.md) says what stays where; **Settings → App →
Privacy policy** opens it in your browser, on the studio's site.

What that protects:

- **Nobody on the network can read what is sent:** the files, the texts,
  the names of the files.
- **Nobody without your devices' key can send to one of them, pose as one
  of them, or join them.** A device talks only to a device that proves it
  holds the key. Listening to the network gives no way to work out the
  key or the six digits.
- **The six digits are only for adding a device** and open nothing
  afterwards. They work only while **Add another device** is open: five minutes
  at most, and three wrong tries close it. Someone on the same Wi-Fi can
  close it that way too; then open it again for new digits.

What it does not protect:

- **Files once they are saved, or the key on a device that is stolen and
  unlocked.** A lost device means a new key: **Reset encryption**
  on a device you still have, then add your other devices again. The lost
  one keeps the old key, which nobody uses any more.
- **That a device runs File Syncer, its name, or which devices belong
  together:** the network can still see these. Your devices announce
  themselves, with the same sign for all of them.
- **How much is sent and when.** Each file travels on a connection of its
  own, so the amount of traffic tells a file's size, and a text's length,
  roughly.
- **One of your own devices from another:** all of them hold the same key,
  so one could pose as another. They are all yours.

**Sharing by link** is apart from all that: it has a key of its own for
each link and does not use your devices' key.

- **Nobody who listens on the Wi-Fi can read the files, their names or
  the code.** They are locked on your device and unlocked in the other
  person's browser. What that takes stands in the link after the `#`, and
  browsers never send that part.
- **The link alone is not enough:** it takes the code as well, and five
  wrong ones close it. Nor does it help somebody who has the link to
  listen while another person types the code.
- **Somebody who has both the link and the code can download the files**
  until the link ends. If you send both in one message, everybody who
  reads that message has both.
- **Not protected:** against somebody who does not only listen but changes
  what travels on the Wi-Fi (its owner could). The page itself comes
  without encryption, because browsers accept no certificate from a
  device at home. On a Wi-Fi you do not trust, do not share this way.

Up to version 1.5 nothing was encrypted, and a six-digit code that was not
a secret was all that kept other people's copies of the app from sending
to your devices. Version 2.0 does not talk to those versions at all, so
that nothing old weakens what is new.

- **Your files and texts never leave your network.** The app has no
  account and collects nothing.
- **The one thing the app uses the internet for is to look for a newer
  version.** Every two hours while it runs (up to version 1.4.0: once a
  day) it downloads one small file from this project's page on GitHub,
  and the new version itself when you say yes. It sends nothing about
  you, your devices or your files. GitHub sees the request as any
  website does: the address of your network. The switch **Check
  automatically** in the settings (**App**) turns this looking off; an
  iPhone or iPad never looks.
- **An update is installed only if it is the author's.** The small file
  is signed, and the app checks the signature with a key that is built
  into it; the downloaded app must have exactly the size and the checksum
  that the signed file names. A file from anybody else, or one that was
  changed on the way, is not installed. Android also refuses an app that
  is not signed with the key of the one you have.

## What it doesn't do

- **No Linux app, and no download for iPhone or iPad** (Apple does not
  allow one; see [An iPhone or iPad](#5-an-iphone-or-ipad)).
- **An iPhone or iPad does not receive in the background**, does not put
  received photos into the Photos library, and has no "Share → File
  Syncer" in other apps.
- **No sending over the internet** or between different networks.
- **No sending to somebody else's devices.** A device is in one person's
  devices only. (Files for somebody else go by link, to their browser.)
- **A link shares files only,** not texts, and has no "download all": the
  other person downloads each file.
- **No taking out one device** while the others keep the key: a lost
  device means a new key, and adding the others again.
- **No resuming.** A file whose transfer broke off or was cancelled is
  sent again from its start: by itself while the other device still
  waits for it, and after that with **Resend** on the send's page.
- **Not to several devices at the same moment.** They get it one after
  another. What a device missed can be sent again to that device alone
  from the send's page (**Resend**), until that page is closed.
- **What waits for a device is not kept** when File Syncer is quit on
  the device that sends.
- **No check for free space** before a file is received.
- **No Bluetooth.**
- **A phone's hotspot as the shared network** has not been tried.
- **Guest networks** that keep devices apart from each other will not work.

## For developers

- [`AGENTS.md`](AGENTS.md): start here. The rules, the commands, and where
  everything is written down. It is also what coding agents read first.
- [`docs/how-it-works.md`](docs/how-it-works.md): the parts and the
  protocol.
- [`docs/decisions.md`](docs/decisions.md): what was decided and why.
- [`docs/lessons.md`](docs/lessons.md): what went wrong before and how to
  check a build on real devices.
- [`docs/open-items.md`](docs/open-items.md): what is not built, not
  verified, or imperfect.

The code:

- `protocol/`: what all devices agree on (addresses, names of fields,
  device names and ids, the key and what is made from it, adding a
  device).
- `receiver/`: the receiving side, a plain Dart library.
- `app/`: the one Flutter app for Android, iPhone and iPad, macOS and
  Windows, with a little Swift, Kotlin and C++ for what only the system
  can do.
- `tool/`: the Mac install script and the token maker.

Tests:

```sh
tool/make_token.sh
(cd protocol && dart test)
(cd receiver && dart test)
(cd app && flutter test)
```

The apps were called "Screenshot Sync" at first; file and package names
inside the project still say `screensync`.

## Licence

[MIT](LICENSE). Use it, change it, share it.
