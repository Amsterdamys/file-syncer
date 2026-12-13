# Pictures of the apps as they are

**These pictures show version 2.1.0 (build 9), with the texts of Add a
device as they were changed after it.** They were taken on 13 December
2026. The pictures before these (11 December 2026, the test version
1.5.9 from before the new design and the key) are in the repository's
history.

- [`mobile/`](mobile/): the Android phone app, 52 pictures.
- [`desktop/`](desktop/): the Mac app, 43 pictures.

Each picture is named after its screen in the design
(`designs/mobile/screens/`, `designs/desktop/screens/`) where the design
has that screen, and in the same way where it has none
(`android-add-device`, `android-check-connection`, `android-tutorial`).

## How they were taken

There are two kinds of picture here. The tables say of each picture
which kind it is.

- **Capture** (19 pictures, all of the phone): a real picture of the
  Android app's screen in the emulator `fs_redesign` (Android 15), with
  Android's demo mode for a tidy status bar. The app was installed new
  from the release build of that day and made a first device with a key
  of its own. No other device was played beside it, so its list of
  devices is empty in every capture.
- **Painted** (33 pictures of the phone, all 43 of the Mac): the app's
  own screens, painted into a picture on the build Mac by a throwaway
  widget test. The screens are the real ones; what they show comes from
  the fake controllers of `app/test/fakes.dart`, which were told what
  to say: which devices are found, how far a transfer is, what
  arrived. Nothing was sent or received for a painted picture. The
  phone is painted at the emulator's size, in Roboto, with the
  emulator's emoji font; the Mac's window at 810 x 620 (its size at the
  first start), in the Mac's own font, with the Mac's emoji.

What a painted picture does not show, because the system draws it and
not the app:

- **The Mac's title bar.** Every Mac picture begins under it, at the
  app's own bar.
- **The phone's status bar and the handle at the foot** are not
  painted: on the painted phone pictures they are laid on from a
  capture (light or dark).
- **The keyboard.** The captures of the name and of the six digits
  have it; the painted Send text has none.

A painted picture shows how a screen looks when the app is in a state.
It does not show that the app gets into that state: that is what the
checks in `docs/open-items.md` are for.

Only sample names are shown: "MacBook Pro", "Pixel 8", "iPad", "Windows
laptop", and "Jordan's MacBook Pro" for a device of somebody else. The
six digits are made up (`418 205`) or were made by the emulator's own
key (`891 172`, `433 504`), which no device has: the app was removed
from the emulator afterwards. The film shows `483 920` as its example.
Check connection and every list of found devices are painted: a real
app on the build Mac's network would have listed the owner's devices
by name.

How to take them again: `docs/lessons.md`, "Take pictures for
`designs/`".

## Not pictured

- **Windows, the iPhone and the iPad.** The Windows window holds what
  the Mac window holds, in Windows' own frame; the iPhone and iPad app
  looks like the phone.
- **On the Mac:** the title bar; the two panels that macOS draws, for
  the question of **Ask me first** and for a text that arrived; the
  film's page; the page for a new key (**Start over**).
- **On the phone:** the notifications (a question, a text, the notice
  that the app listens); Android's file chooser; the turning sign of a
  pull down on the main screen; a new device that was added (the page
  after the digits were typed right); **Start over with a new key**.
- **A real transfer.** Every picture of sending and receiving is
  painted.

## The phone

### Setting up

| | |
|---|---|
| <img src="mobile/android-access.png" width="240"> | **First start.** The app asks for access to files, to save what arrives. *Capture.* |
| <img src="mobile/android-first-start.png" width="240"> | **Connect your devices:** **This is my first device**, **Add to my devices**, and the film, **Watch how it works · 1 min**. *Capture.* |
| <img src="mobile/android-join.png" width="240"> | **Add to my devices:** the six digits that another device shows are typed here. The same page opens from **Join other devices** in the settings. *Capture.* |
| <img src="mobile/android-join-none.png" width="240"> | **No device is adding right now:** the digits were typed while no device had **Add a device** open. *Capture.* |
| <img src="mobile/android-add-device.png" width="240"> | **Add a device,** from the settings: the six digits for the new device, how long they still work, and what to choose on a device that is set up already. *Capture.* |
| <img src="mobile/android-add-device-russian.png" width="240"> | **The same in Russian.** *Capture.* |

### The film

| | |
|---|---|
| <img src="mobile/android-tutorial.png" width="480"> | **How to use File Syncer,** held sideways, with its controls: close, pause, the time, subtitles, sound, the steps. *Capture.* |
| <img src="mobile/android-tutorial-steps.png" width="480"> | **The steps,** each with its time; a tap goes there. *Capture.* |

### The main screen

| | |
|---|---|
| <img src="mobile/android-searching.png" width="240"> | **Searching the Wi-Fi,** right after the first start. *Capture.* |
| <img src="mobile/android-no-results.png" width="240"> | **No devices found,** what to check, **Search again** and **Check connection**. *Capture.* |
| <img src="mobile/android-home.png" width="240"> | **Send to:** three devices found, two ticked, and **Search again** under them. *Painted.* |
| <img src="mobile/android-home-empty.png" width="240"> | **Nothing ticked:** **Send file** and **Send text** wait for a device. *Painted.* |
| <img src="mobile/android-recipients.png" width="240"> | **All three ticked;** **Select all** has nothing left to do. *Painted.* |
| <img src="mobile/android-recipient-missing.png" width="240"> | **A ticked device that the last search did not find** stays in the list, and the page says how long it is waited for. *Painted.* |
| <img src="mobile/android-searching-again.png" width="240"> | **Searching again,** with the devices of the last search still listed. *Painted.* |

### Sending

| | |
|---|---|
| <img src="mobile/android-review.png" width="240"> | **Review files:** who gets them and which files, and nothing goes before **Send**. *Painted.* |
| <img src="mobile/android-compose.png" width="240"> | **Send text,** to three devices. *Painted.* |
| <img src="mobile/android-sending.png" width="240"> | **Sending to three devices:** one has the files, one gets them now, with a bar for each file, one is next. *Painted.* |
| <img src="mobile/android-sending-one.png" width="240"> | **Sending to one device.** *Painted.* |
| <img src="mobile/android-home-active.png" width="240"> | **The send on the main screen,** after **Hide**, with **Stop sending**. *Painted.* |
| <img src="mobile/android-waiting-approval.png" width="240"> | **Waiting for approval:** the other device asks first. *Painted.* |
| <img src="mobile/android-waiting-device.png" width="240"> | **Waiting for a device** that is off, with the time left. *Painted.* |
| <img src="mobile/android-hidden-wait.png" width="240"> | **The waiting on the main screen,** with **Stop all waiting sends**. *Painted.* |
| <img src="mobile/android-completed.png" width="240"> | **Files sent,** to all three. *Painted.* |
| <img src="mobile/android-home-completed.png" width="240"> | **The same on the main screen.** *Painted.* |
| <img src="mobile/android-mixed-result.png" width="240"> | **Partially delivered:** one device lost the connection after the first file. *Painted.* |
| <img src="mobile/android-home-mixed-result.png" width="240"> | **The same on the main screen.** *Painted.* |

### Receiving

| | |
|---|---|
| <img src="mobile/android-incoming-offer.png" width="240"> | **Save incoming files?** With **Ask me first**: who sends, each file, and where they would go. *Painted.* |
| <img src="mobile/android-receiving.png" width="240"> | **Receiving files.** *Painted.* |
| <img src="mobile/android-home-receiving.png" width="240"> | **The same on the main screen,** with **Stop receiving**. *Painted.* |
| <img src="mobile/android-received.png" width="240"> | **Files saved,** and the folder they are in. *Painted.* |
| <img src="mobile/android-received-text.png" width="240"> | **Received text:** **Copy**, **Save as file** or **Close**. *Painted.* |

### Settings

| | |
|---|---|
| <img src="mobile/android-settings.png" width="240"> | **Settings:** the name, **Add a device**, **Join other devices**, **Start over with a new key**, and receiving. *Capture.* |
| <img src="mobile/android-settings-bottom.png" width="240"> | **The foot of the settings:** the language, the film, **Check connection** and **Updates**. *Capture.* |
| <img src="mobile/android-name.png" width="240"> | **Device name.** *Capture.* |
| <img src="mobile/android-language.png" width="240"> | **Language.** *Capture.* |

### Check connection

| | |
|---|---|
| <img src="mobile/android-check-connection-vpn.png" width="240"> | **A VPN is on:** the check stops here until it is off. *Painted.* |
| <img src="mobile/android-check-connection.png" width="240"> | **Check connection:** no VPN, this device's three ticks, and the three pictures to compare with the other device. *Painted.* |
| <img src="mobile/android-check-connection-network.png" width="240"> | **On this network:** every File Syncer that is heard, yours or not. *Painted.* |
| <img src="mobile/android-check-connection-causes.png" width="240"> | **They differ:** the likely causes, most likely first. *Painted.* |

### Languages, dark, the update

| | |
|---|---|
| <img src="mobile/android-home-russian.png" width="240"> | **The main screen in Russian.** *Painted.* |
| <img src="mobile/android-no-results-russian.png" width="240"> | **No devices found, in Russian.** *Capture.* |
| <img src="mobile/android-sending-russian.png" width="240"> | **Sending in Russian:** the longer words wrap, the buttons hold. *Painted.* |
| <img src="mobile/android-settings-russian.png" width="240"> | **The settings in Russian.** *Capture.* |
| <img src="mobile/android-home-serbian.png" width="240"> | **The main screen in Serbian.** *Painted.* |
| <img src="mobile/android-sending-serbian.png" width="240"> | **Sending in Serbian.** *Painted.* |
| <img src="mobile/android-settings-serbian.png" width="240"> | **The settings in Serbian.** *Capture.* |
| <img src="mobile/android-home-dark.png" width="240"> | **Dark.** *Painted.* |
| <img src="mobile/android-no-results-dark.png" width="240"> | **No devices found, dark.** *Capture.* |
| <img src="mobile/android-sending-dark.png" width="240"> | **Sending, dark.** *Painted.* |
| <img src="mobile/android-settings-dark.png" width="240"> | **The settings, dark.** *Capture.* |
| <img src="mobile/android-update.png" width="240"> | **Update File Syncer?** Version 2.1.0 offered to 2.0.0, with 2.1.0's own lines of what is new. *Painted.* |

## The Mac

All of these are painted, and none has the Mac's title bar.

### Setting up

| | |
|---|---|
| <img src="desktop/mac-first-start.png" width="400"> | **Connect your devices,** at the first start. |
| <img src="desktop/mac-join.png" width="400"> | **Add to my devices:** the box for the six digits. |
| <img src="desktop/mac-join-none.png" width="400"> | **No device is adding right now.** |
| <img src="desktop/mac-add-device.png" width="400"> | **Add a device,** from the settings: the six digits and how long they still work. |

### The window

| | |
|---|---|
| <img src="desktop/mac-home.png" width="400"> | **Send to** with three devices found and two ticked, **Activity** beside it. The round arrow searches again. |
| <img src="desktop/mac-home-empty.png" width="400"> | **Nothing ticked.** |
| <img src="desktop/mac-searching.png" width="400"> | **Searching your Wi-Fi.** |
| <img src="desktop/mac-no-results.png" width="400"> | **No devices found,** with **Check connection**. |
| <img src="desktop/mac-recipient-missing.png" width="400"> | **A ticked device that the last search did not find.** |
| <img src="desktop/mac-compact.png" width="210"> | **The window at its smallest,** 420 x 540: Activity goes under the devices. |
| <img src="desktop/mac-wide.png" width="400"> | **A wide window,** 1100 x 700, after a send: Activity lists the files. |

### Sending

| | |
|---|---|
| <img src="desktop/mac-review.png" width="400"> | **Review files.** |
| <img src="desktop/mac-compose.png" width="400"> | **Send text.** |
| <img src="desktop/mac-sending.png" width="400"> | **Sending to three devices:** the devices on the left, the files of the one in front on the right. |
| <img src="desktop/mac-sending-one.png" width="400"> | **Sending to one device.** |
| <img src="desktop/mac-home-active.png" width="400"> | **The send in Activity,** after **Hide**. |
| <img src="desktop/mac-waiting-approval.png" width="400"> | **Waiting for approval.** |
| <img src="desktop/mac-waiting-device.png" width="400"> | **Waiting for a device** that is off. |
| <img src="desktop/mac-home-waiting.png" width="400"> | **The waiting in Activity,** with **Stop all waiting sends**. |
| <img src="desktop/mac-completed.png" width="400"> | **Files sent.** |
| <img src="desktop/mac-home-completed.png" width="400"> | **The same in Activity.** |
| <img src="desktop/mac-mixed-result.png" width="400"> | **Partially delivered.** |
| <img src="desktop/mac-home-mixed-result.png" width="400"> | **The same in Activity.** |

### Receiving

| | |
|---|---|
| <img src="desktop/mac-receiving.png" width="400"> | **Receiving files.** |
| <img src="desktop/mac-home-receiving.png" width="400"> | **The same in Activity,** with **Stop receiving**. |
| <img src="desktop/mac-received.png" width="400"> | **Files saved,** and the folder they are in. |
| <img src="desktop/mac-home-received.png" width="400"> | **The same in Activity.** |

### Settings

| | |
|---|---|
| <img src="desktop/mac-settings.png" width="400"> | **This Mac:** the name, **Add a device**, **Join**, **Start over**. |
| <img src="desktop/mac-settings-receiving.png" width="400"> | **Receiving:** the folder, and what happens when files arrive and after they are saved. |
| <img src="desktop/mac-settings-general.png" width="400"> | **General:** the language, **Start at login**, the film, **Check connection**, and **Updates** (the page scrolls). |
| <img src="desktop/mac-name.png" width="400"> | **Device name.** |

### Check connection

| | |
|---|---|
| <img src="desktop/mac-check-connection-vpn.png" width="400"> | **A VPN seems to be on.** A Mac cannot be sure, so the check can be told that it is off. |
| <img src="desktop/mac-check-connection.png" width="400"> | **Check connection:** no VPN, this device's three ticks, and the three pictures. |
| <img src="desktop/mac-check-connection-network.png" width="400"> | **On this network.** |
| <img src="desktop/mac-check-connection-causes.png" width="400"> | **They differ:** the likely causes. |

### Languages, dark, the update

| | |
|---|---|
| <img src="desktop/mac-home-russian.png" width="400"> | **The window in Russian,** with a send in Activity. |
| <img src="desktop/mac-compact-russian.png" width="210"> | **The smallest window in Russian:** the two actions take two lines each. |
| <img src="desktop/mac-settings-russian.png" width="400"> | **The settings in Russian.** |
| <img src="desktop/mac-home-serbian.png" width="400"> | **The window in Serbian.** |
| <img src="desktop/mac-settings-serbian.png" width="400"> | **The settings in Serbian.** |
| <img src="desktop/mac-home-dark.png" width="400"> | **Dark.** |
| <img src="desktop/mac-sending-dark.png" width="400"> | **Sending, dark.** |
| <img src="desktop/mac-update.png" width="400"> | **Update File Syncer?** On a Mac the download page opens in the browser. |
