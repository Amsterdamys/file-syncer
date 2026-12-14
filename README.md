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
  <img src="designs/redesign/screens/phone-01-home.png" alt="The phone's main screen" width="230">
  &nbsp;&nbsp;
  <img src="designs/redesign/screens/mac-01-window.png" alt="The Mac's window" width="330">
</p>

- **Send file**: pick any files, look at the list, tap **Send**; they land
  in the other device's folder. Both devices show each file on its way.
- **Send a folder**: pick a whole folder the same way (on Windows and
  Android **Send file** first asks: files or a folder). Its files go one
  by one and arrive in the same folders. Not from an iPhone or iPad yet.
- **Send text**: type or paste a text (a link, a note); the other device
  shows it with **Copy** and **Save as file**.
- **To one device or to several**: tick the devices under **Send to**,
  and each of them gets what you send, one after another.
- **Every device sends and receives.** The Mac receives from its menu bar
  with the window closed; the phone receives with the app closed and the
  screen off.
- ****If two devices do not see each other** (from version 2.1): open
**Check connection** on both, from the settings or under **No devices
found**. It looks for a VPN first, then checks the device, and shows
three pictures to compare on the two devices: the same pictures mean
the same network. It also lists every File Syncer it hears, with why
one may be missing (not added, not set up, version 1). **Copy report**
copies what it saw as text, to send to us: device names and local
addresses, never the key, file names or what you sent.

Your devices share a key that only they know.** They see only each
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

Install it on every device. On the first one choose **This is my first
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
2. Open File Syncer and tap **Allow file access**, then turn the access
   on. The app needs it to save what it receives into `Download`.
3. Allow notifications when asked.

If the phone says only **App not installed**, download the file again.
On a Samsung phone, **Auto Blocker** stops every app that doesn't come
from a store, also when it is updated later: turn it off under Settings
→ Security and privacy → Auto Blocker.

Tested on Android 13 (a Xiaomi phone) and Android 15 (an emulator).

### Updating

From version 1.3.0 the apps look for a newer version themselves and ask
**Update File Syncer?** when there is one. Up to version 1.4.0 they look
once a day. From version 1.5.0 they look every two hours while the app
runs (a phone: when it is opened), and the question also lists, in a few
lines, what the newer version brings.

- **Windows:** **Update** downloads the new version, installs it and
  starts File Syncer again. There is nothing else to do. The window
  comes up for the question by itself, also when it was closed.
- **Android:** **Update** downloads the new version and hands it to
  Android. The first time, Android says that File Syncer isn't allowed to
  install apps: tap **Settings** there, turn **Allow from this source**
  on, and tap **Update** when Android asks. Later Android asks only that
  last question, or updates without asking. Either way it closes the app
  while it replaces it: open File Syncer again afterwards. On many
  phones receiving in the background starts again by itself; on some
  (seen on a Xiaomi) only when the app is opened.
- **Mac:** **Download** opens the download page. Replace the app in
  Applications with the new one.
- **iPhone and iPad:** build the new version from the code.

**Not now** closes the question about that version until the next day;
a version that comes out meanwhile is asked about when the app finds it.
In the settings, **Check for updates** looks at once, whenever you
like, and the switch **Check for updates automatically** turns the app's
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
2.1): **Watch how it works** on the first start, the **?** button of the
main screen, or **How to use File Syncer (video)** in the settings. It
plays without the internet and starts with the sound off.

Your devices share a key that only they know. Only devices with the same
key see each other, and what they send each other is encrypted. The key
is never shown, and you never type it: six digits stand in for it, once,
when a device is added.

**The first start** shows **Connect your devices** before anything else:

- **This is my first device** makes a new key at once. There is nothing
  to show or remember.
- **Join other devices** asks for the six digits that a device of yours
  shows under **Add a device**, and joins your devices with them.

**Add a device** is in the settings: on a phone behind the gear, on a
computer under **This Mac** or **This PC** (the row **Your devices**). It
shows six new digits and "Open for 4:52". On the new device choose **Add
to my devices** and type them. Both devices then say "Added: Pixel 8",
with the new device's name, and the new device sees all the others at
once.

- The digits work only while **Add a device** is open. It closes after
  five minutes, when a device was added, after three wrong tries, or with
  **Cancel**. Open it again for new digits.
- Wrong tries can come from someone else on the same Wi-Fi as well; the
  device that adds says so when three of them have closed it.
- If the new device says "No device is adding right now", open **Add a
  device** on one of your devices, on the same Wi-Fi, and type its digits
  again.
- While **Add a device** is open, the device stays awake, so that the new
  one finds it.

**Join other devices** is also in the settings of a device that is
already in (on a computer: **Other devices › Join**): it leaves its
devices and joins the ones whose digits you type. When it has others, it
says so first: "This device will leave its 2 devices and join the new
ones." So type the digits on the device that is to join, never on the
one whose devices should stay together.

**Start over with a new key** (on a computer: **Key › Start over**) is
for a device that was lost: it makes a new key on this device, and every
other device has to be added again, with **Add a device** from this one.
The lost device keeps the old key, which nobody uses any more. The row
then says "New key made. Add your other devices again." A send that was
on its way when the key changed stops: "Stopped: this device has a new
key."

**Version 2.0 does not talk to the versions before it.** Update every
device, then add each one again, once: after the update each device shows
**Connect your devices**. Choose **This is my first device** on one of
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

Then choose **This is my first device**.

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

1. Tap **Allow file access** and turn the access on.
2. Choose **Join other devices**. On the Mac open **Settings › This Mac ›
   Add a device**, and type the six digits it shows on the phone.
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
- Choose **Join other devices** and type the six digits that **Add a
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
7. Choose **Join other devices** and type the six digits that **Add a
   device** shows on the Mac.

With a free Apple ID the app stops opening after seven days and has to be
installed again (it keeps its settings); with a paid Apple developer
account it lasts a year.

### Updating your own build

An app you built doesn't look for newer versions and has no **Updates**
in its settings: it is not the published app.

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

Then each person chooses **This is my first device** on their first device
and adds their others from it. Everyone sees only their own devices. A
device is in one person's devices only: sending to somebody else's devices
is not what the app is made for.

## How it works for you

- **Your devices.** They share a key that only they know; only devices
  with the same key see each other. A new device asks at its first start:
  **This is my first device** on your first device, **Join other devices**
  on the others. The settings have **Add a device**, **Join other
  devices** and **Start over with a new key**: see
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
  joining your devices, Start over), the list looks again at once with
  it. Joining other devices or starting over with a new key unticks
  every device and forgets the devices of before: they were of the old
  key. The files you received stay where they are. A device of yours that still has version 1 says
  "update File Syncer there": it cannot be ticked, nothing is sent to
  it, and with only such a device ticked **Send file** and **Send text**
  are off. No device is ticked for you: a device that is found for the
  first time waits for your tick. Two devices with the same name each
  show "ID ending" and four characters, to tell them apart. A device
  whose app was installed again is a new device to the others; when it is
  found under the same name as a ticked device that is not, it takes that
  one's place and tick by itself. (So give your devices different names.)
  **Send file** and **Send text** are off until a device is ticked, and
  while a send is on its way; ticks can be changed meanwhile, and count
  for the next send. What is already on its way keeps its devices.
- **Several devices.** (New in 2.0.) With several devices ticked,
  **Send file** and **Send text** send to each of them, one device after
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
- **Send file.** Nothing is sent when you pick files. A page, "Review
  files", lists them with their sizes and the devices they go to: the
  minus beside a file takes it out, **Cancel** drops the list, **Send**
  sends it. The same page then shows the send: each device with a bar
  for its files, the percentage, how much is through and the time left
  ("55% · 2.1 MB of 3.8 MB · about 1 min left"), a check when a file has
  arrived. Up to three files travel at the same time. **Hide** only puts
  the page away, the send goes on; **Activity** on home brings it back.
  **Stop sending** stops the send. On a computer the page fills the
  window. Escape closes the review.
- **Send text.** A page with a field, ready for typing as soon as it
  opens; **Cancel** (or Escape) closes it and drops what you typed. A text
  that was sent but did not arrive is kept: **Send text** opens with it
  again.
- **Receiving.** Files are saved under their own names; a file that is
  already there is never replaced, the new one becomes `name (2).ext`.
  When the first file starts to arrive (with **Ask me first**, at
  **Save**, every file still waiting), a page opens on the receiving
  device with who sends, the files and a bar under each, **Stop
  receiving** and **Hide** (the app must be on the screen to see it: a
  Mac's window may be closed, a phone may be in a pocket, and the files
  arrive all the same). When all is saved, **Close** and where the files
  are. Stopped, or a file lost: it stays and says how many were saved.
  While a send of your own is on the wire, the Activity card is the
  send's, and an arrival you hid cannot be opened from home until that
  send ends.
- **Activity.** Home says what runs: a send, an arrival, what waits, or
  how the last one ended; tap the card to open its page, **Stop** on it
  stops that one. Under it, or in its column on a computer, stands a
  problem of the device (in red, never hidden by a transfer). A computer
  with nothing yet says "No transfers yet".
- **Big files.** While files travel, Activity on both devices
  shows a bar for all of them together, how much is through ("4.2 GB of
  10.0 GB"), the speed and the time left.
  **Stop** stops the transfer on either device: the file that was not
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
  and names each file with its size and the folder it goes to (on a
  phone and on Windows the question is a page, on a Mac a panel that
  lists the first four files and "and 2 more"). After **Save** the page
  with the bars opens. A text is never asked about, because it is only
  shown.
- **A received text** is not saved and not copied by itself. It shows
  who sent it, with **Copy**, **Save as file** (into the receiving
  folder) and **Close**. Copy or Save as file leaves one quiet line on
  home, "Text copied" or "Text saved to …", until something newer
  happens. Texts can be up to 1 MB.
- **A text that couldn't be sent** is still in the **Send text** box the
  next time you open it. While a text waits for its device the box is
  empty, for the next one. A text sent to several devices is back in the
  box unless every one of them got it; sending it again sends it to all
  of them, so a device that had it gets it a second time.
- **Languages.** English, Russian and Serbian (Latin script). The app
  follows the system's language, also when you change it while the app
  runs; **Language** in the settings sets another one.

## Mac

- **The window:** home is for sending: the devices with a box each,
  **Send file**, **Send text** and **Activity** (beside them in a wide
  window, under them in a narrow one). **Settings** (the button in the
  bar, or ⌘, ) has its own page with three sections. **This Mac**: its
  name, **Add a device**, **Join** other devices and **Start over** with
  a new key. **Receiving**: the folder for received files, **Save
  automatically** or **Ask me first**, and what happens after files are
  saved: **Just notify me** or **Show in Finder**. **General**: **Start
  at login**, the language, the app's version with **Check for updates**,
  and **Check for updates automatically**. The window opens at 810 × 620
  and can be made as small as 420 × 540; the title bar has the colour of
  the app's bar. ⌘, does nothing while a page or box (a send, the text
  box) is open, so that it keeps the keyboard.
- **In the background:** closing the window keeps the app running behind
  its menu bar icon. Open it again from the menu bar icon, Spotlight or
  `/Applications`. **Start at login** is a switch in the window.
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

- **The window** is the Mac's, with **This PC** and **Show in Explorer**.
  The question about incoming files and a received text appear inside
  the window: the question as a page, the text in a box. There are no
  Windows notifications.
- **In the background:** closing the window takes it off the taskbar and
  the app keeps running: its icon stays next to the clock. A click on
  the icon opens the window; the right mouse button gives **Quit**, which
  is also a card in **General** of the Settings page. Ctrl+, opens Settings. Starting File Syncer a second
  time brings the running window back.
- **Received files** go to the folder shown in the window; at first that
  is `Downloads\File Syncer`. A name that Windows cannot store is
  changed: `a:b?.txt` is saved as `a_b_.txt`.
- **When files arrive,** their folder opens in Explorer on top of the
  other windows, with the new files selected. If the folder is open
  already, that window is used. While you are typing in another program
  the keyboard stays there. To switch this off, set **After saving** to
  **Do nothing**; then only the line at the bottom of the window says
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

- **Received files** go to `Download/File Syncer` at first and show up in
  the gallery and the file apps. **Save files to** in the settings opens
  Android's folder chooser: pick any folder of the phone's own storage or
  of its memory card (Android itself does not let an app take the top of
  the storage or `Download` as a whole; a folder inside them is fine).
- **Settings** (the gear): sections of rows. This device's name (its own
  page), **Add a device**, **Join other devices** and **Start over with a
  new key** (each its own page), **Save automatically** or **Ask me
  first**, **Save
  files to**, **Receive when closed**, the language (its own page; a tap
  applies it and returns), and **Updates**: the app's version with
  **Check for updates** (tap it to look for a newer one) and **Check for
  updates automatically**. On a tablet the pages are no wider than 720.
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
  iPhone**) **› File Syncer**. The folder cannot be changed. **Save files
  to** in the settings opens the Files app where that folder is; the Files
  app shows the folder once the first file has arrived.
- **Send file** asks where from: **Photos and videos** opens the photo
  library, **Files** the Files app. Pick as many as you like. File Syncer
  needs no permission for either: iOS hands over only what you picked.
  A photo or video goes as your library has it now, in its own format
  (also HEIC), with your edits. If iOS cannot hand over something you
  picked (a photo that is only in iCloud, with no internet), File Syncer
  says how many it could not read and sends the others.
- **Settings** (the gear): this device's name, **Add a device**, **Join
  other devices**, **Start over with a new key**, **Save automatically**
  or **Ask me first**, and the language. A new iPhone or
  iPad is called "iPhone" or "iPad": change the name there.
- **No notifications**: off the screen the app does not run.

## What Activity says

**Activity** is a card with a sign, a title, and under it who and how. A
phone shows it at the foot of home, a computer in its Activity column
(beside the devices in a wide window, under them in a narrow one). A
problem of this device stands above the card, in red, and never hides a
transfer. Where a card opens "a page", a tap on its top opens the page of
that send or arrival.

`X` and `Y` stand for the names of the devices. The lines are given here
in English. The sign says what kind of news it is: a clock while something
waits, an arrow while files travel, a check when all is well, a triangle
when something needs attention.

| The card says | What it means, and what to do |
|---|---|
| `Sending files` or `Sending text`, under it `To X`, with a bar for files | Files are on their way to X, and the bar shows how far. If you sent to several devices, `Delivered — Y` is added for the ones that have it. **Stop sending** stops this send. A tap opens the page that shows each file. |
| `Waiting for approval`, under it `To X` | X is set to "Ask me first" and is showing its question. |
| `Receiving files`, under it `From X`, with a bar | Files are coming in. **Stop receiving** stops it, on this device. A tap opens the page that shows each file. |
| `Waiting for a device`, under it `X · about 9 min left` | X didn't answer. The send is tried again every few seconds for 10 minutes after your last send to X, and goes as soon as X answers: open File Syncer on X. You can go on sending meanwhile; `2 sends waiting` says how many wait. **Stop all waiting sends** gives up everything that waits. A line in red under the card is something else that did not go in the meantime. |
| `Waiting for a busy device` | The same, but every device waited for is receiving from another device, or is asking its user about one. The send goes when it is free. |
| `A VPN is on and may be hiding them. Turn off the VPN or exclude File Syncer in its settings.` (a note under a waiting card) | A VPN on this device sends home-network traffic into its tunnel. Turn it off, or exclude File Syncer in the VPN's split tunnelling settings. |
| `Files sent` or `Text sent`, under it `To X` | All went through. On a wide computer window the files are listed under the card. |
| `Wait expired`, under it `X — Not found` (or `Busy`) | X didn't answer for 10 minutes, or was busy all that time; nothing was sent to it. Under the card: `X wasn’t found. Check that both devices use the same Wi-Fi, and open File Syncer on X.` The other app isn't running (on a phone with background receiving turned off: isn't on screen), the two aren't on the same network, or X no longer has this device's key (one of the two started over with a new key, or joined other devices: add it again). With a VPN on, the note says so instead: turn it off or exclude File Syncer. |
| `Transfer incomplete`, under it `X — Declined` / `No answer` / `Can’t save files` / `Connection lost` / `Not sent` / `update File Syncer there` | Nothing went in. Declined: someone tapped Decline there. No answer: nobody answered within a minute. Can't save files: the folder chosen on X can't be written to; open the app there to see why. Connection lost: the network dropped or X went away. update File Syncer there: a search found X with version 1 while the send waited for it; update X and add it again. |
| `Partially delivered`, under it `X — 3 of 5 sent` | Some files arrived, the others did not; the first ones stay there. Send the rest again. |
| `Sending stopped`, under it `X — Stopped` or `X — Stopped there` | `Stopped`: you stopped it here, or this device got a new key meanwhile (**Start over**, or joining other devices). `Stopped there`: someone stopped it on X. The file that was on its way is removed from X; files that had arrived whole stay there. |
| `Files saved`, under it `From X` | Files arrived and were saved. The page of the arrival says in which folder, and keeps saying it if you change the receiving folder later. |
| `Receiving stopped` / `Receiving interrupted`, under it `From X · 1 of 3 saved` | The transfer was stopped here, or broke off: the files that came whole are in the folder, the others say `Not received`. Ask for them again. |
| `Choose a recipient to start sending.` | Nothing is chosen under **Send to** yet. Tick a device. |
| `Text wasn’t sent. Open Send text to try your draft again.` | The text didn't arrive. Open **Send text** again: it is still in the box. |
| `Text is too long. Shorten your draft in Send text and try again.` | A text can be up to 1 MB. Send it as a file instead. |
| `Something went wrong. Try again.` | An error nobody planned for; the log on the Mac may say more. |
| `Text copied`, `Text saved to receiving folder` or `Text saved to …` (a quiet line with a tick) | What was done with the last text that arrived. It shows while nothing else is going on. |
| `No devices found` (in the **Send to** list), under it `Open File Syncer on your devices, on the same Wi-Fi. Add new ones in Settings › Add a device. A VPN can hide devices.` | None of your devices answered on this network. A device is listed only once it has proved that it holds your key: one that was never added, or that started over with a new key, isn't found; add it with **Add a device**. A device that still has version 1 isn't found either, unless it had the same six-digit code (then it says `update File Syncer there`): update it and add it. |

The lines of a problem of this device, in red above the card. While one
shows, the phone does not also say `Ready to send and receive.`:

| It says | What it means, and what to do |
|---|---|
| `Other devices can't find this Mac…` | Allow File Syncer under System Settings › Privacy & Security › Local Network. |
| `Other devices can't find this phone. Check that Wi-Fi is on.` | The phone couldn't announce itself on the network. |
| `Can't save to this folder. Choose another one.` | The receiving folder can't be written to. |
| `Port 8765 is in use…` | Another program, or a second copy of File Syncer, holds the port. |
| `Notifications are off…` (on the Mac) | Files are still saved, but you aren't told. Turn notifications on in System Settings › Notifications. |

## Security

Since version 2.0 your devices share a key that only they know, and every
connection between two of them is encrypted (TLS).

What that protects:

- **Nobody on the network can read what is sent:** the files, the texts,
  the names of the files.
- **Nobody without your devices' key can send to one of them, pose as one
  of them, or join them.** A device talks only to a device that proves it
  holds the key. Listening to the network gives no way to work out the
  key or the six digits.
- **The six digits are only for adding a device** and open nothing
  afterwards. They work only while **Add a device** is open: five minutes
  at most, and three wrong tries close it. Someone on the same Wi-Fi can
  close it that way too; then open it again for new digits.

What it does not protect:

- **Files once they are saved, or the key on a device that is stolen and
  unlocked.** A lost device means a new key: **Start over with a new key**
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
  website does: the address of your network. The switch **Check for
  updates automatically** in the settings turns this looking off; an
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
  devices only.
- **No taking out one device** while the others keep the key: a lost
  device means a new key, and adding the others again.
- **No resuming.** A file whose transfer broke off or was cancelled is
  sent again from its start, and only when you send it again.
- **Not to several devices at the same moment.** They get it one after
  another. And there is no sending again to only the devices that missed
  it: untick the others, or send to all again.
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
