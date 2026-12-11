# Pictures of the apps as they are

**Out of date since 2026-12-12.** The pictures below show the app before
the approved transfer design (`docs/decisions.md`, "Approved transfer
design, as built"). They still show the old interface:

- every phone picture, `phone-00` to `phone-38`: the dark "Send to" card
  and its list with **Done**, the popups for sending and receiving, the
  old status line, the single settings list, the update row "Update to
  the latest";
- every Mac picture, `mac-00` to `mac-34`: the window with its **Send
  to** list and the settings on the same page, the boxes for sending and
  receiving, the status at the foot of the window, the question panel that
  says only the count and size;
- the pictures of the first start and of the code (`phone-00` to
  `phone-04`, `mac-00` to `mac-03`) stay right until encryption replaces
  the code.

The Windows window and the iPhone and iPad app are not pictured. New
pictures are to be taken once, on the combined 2.0 build, after the
encryption screens (`docs/open-items.md`, "The transfer design: built,
nothing seen on a device"). Until then these stay as the record of 1.5.9.

## Pictures to take

Name each picture after its design screen, in `designs/mobile/screens/`
and `designs/desktop/screens/` (the same names, with `.png`), and take it
in the sample state the design shows. Sample names only ("MacBook Pro",
"Pixel 8", "iPad", "Windows laptop"), the sample code `483 920`. Recipes:
`docs/lessons.md`, "Take pictures for `designs/`". Pictures go into
`mobile/` and `desktop/` here, and replace the old ones.

**Phone, in the emulator `fs_redesign`**
- `android-home`: three devices found, two ticked, Activity quiet.
- `android-home-empty`: nothing found, nothing ticked.
- `android-recipients`: the list with ticks and **Select all**.
- `android-recipient-missing`: a ticked device that is not found.
- `android-no-results`: the search ended with nothing found.
- `android-searching`: the search still running, rows filling in.
- `android-review`: three files, two devices, before **Send**.
- `android-compose`: the text page with some text typed.
- `android-sending`: three files to two devices, one under way.
- `android-sending-one`: one device, a bar and the time left.
- `android-waiting-device`: a device that is off, with its time left.
- `android-waiting-approval`: a device that asks first, no countdown.
- `android-hidden-wait`: the send hidden, the card on home.
- `android-completed`: all sent.
- `android-mixed-result`: one device missed some.
- `android-incoming-offer`: the question of **Ask me first**, three files.
- `android-receiving`: files arriving.
- `android-received`: saved.
- `android-received-text`: a text with **Copy**, **Save as file**, **Close**.
- `android-settings`, `android-name`, `android-language`: Settings, its
  name page and its language page.

**iPhone and iPad, in the simulator**
- `iphone-source`: the page that asks **Photos and videos** or **Files**.
- `iphone-preparing`: files being made ready.
- `ipad-transfer-wide`: a send on the iPad, two panes.

**Mac, in a throwaway copy**
- `mac-home`: devices ticked, Activity beside them.
- `mac-compact`: the window at 420 x 540.
- `mac-home-active`: a send under way on home.
- `mac-home-waiting`: a waiting send on home.
- `mac-review`, `mac-compose`, `mac-sending`, `mac-mixed-result`.
- `mac-settings`, `mac-settings-receiving`, `mac-settings-general`:
  the three sections.
- `mac-name`: the name box.
- `mac-incoming-offer`: the native question with files and folder.
- `mac-received-text`: the native text panel.
- `mac-update`: the update offer.

**Windows, on the laptop**
- `windows-home`, `windows-settings-general`, `windows-incoming-offer`,
  `windows-received-text`, `windows-quit` (the Quit card in General).

Take light first; take dark and Russian too where a state is likely to
break (the longest words). Pictures only of the app's own window, never of
the whole screen, the Dock or the menu bar.

Taken on 11 December 2026 from the test version 1.5.9 (build 6), the one
with sending to several devices, which is to be published as 1.6.0. The
pictures before these (29 November 2026, the app before the redesign) are
in the repository's history.

- [`mobile/`](mobile/): the Android phone app, 39 pictures.
- [`desktop/`](desktop/): the Mac app, 35 pictures.

How they were taken:

- **Phone:** the Android app in the emulator (Android 15), with Android's
  demo mode for a tidy status bar. The other devices are played on the
  build Mac by the `receiver` package under the sample code, with sample
  names; one of them was made slow or asks first, so that a transfer or
  a question lasts long enough to take a picture.
- **Mac, the window:** a throwaway build of the same version, run as a
  second copy with a temporary home folder and kept out of sight. It
  differs from the app in three ways, none of which shows: a script
  presses its buttons from inside it, through a small command port on
  the Mac itself; its file chooser hands over three sample files
  instead of opening the Mac's own; and it receives on another port, so
  that the owner's own app kept running. The copy draws its window into
  a picture itself; the title bar, which macOS draws, is that of a real
  picture of the same window. The other devices are played as for the
  phone. The dark pictures have no title bar: the Mac itself was light.
- **Mac, receiving and the Russian window and panels** (`mac-24` to
  `mac-30`): real pictures of a copy of the published build's window
  and panels (`screencapture`), taken earlier the same day; the owner's
  own app was stopped for those minutes. The panels for a question and
  a text are drawn by macOS, not by the app, so the copy cannot draw
  them itself.
- **The update question** (`desktop/mac-34-update.png`): the same kind
  of copy, built to believe it is version 1.4.0, was offered the
  published 1.5.0 by GitHub, with 1.5.0's own lines of what is new.

Only sample names ("MacBook Pro", "Pixel 8", "iPad", "Windows laptop")
and the sample code `483 920` are shown. The one other code, on the
phone's picture of a new code, was made by the emulator and is used by
no device. How to take them again: `docs/lessons.md`, "Take pictures for
`designs/`".

Windows and the iPhone and iPad app are not pictured. The Windows window
holds what the Mac window holds, in Windows' own frame; the iPhone and
iPad app looks like the phone.

## The phone

### Setting up

| | |
|---|---|
| <img src="mobile/phone-00-first-launch.png" width="240"> | **First start.** The app asks for access to files, to save what arrives. |
| <img src="mobile/phone-01-first-launch-code.png" width="240"> | **The code.** Create one on the first device, or type the one you have. |
| <img src="mobile/phone-02-code-created.png" width="240"> | **A new code**, to be typed on the other devices. |
| <img src="mobile/phone-03-no-device-yet.png" width="240"> | **No device chosen yet.** |
| <img src="mobile/phone-04-enter-code.png" width="240"> | **Typing a code**, here from the settings (with **New code**). |

### Sending to one device

| | |
|---|---|
| <img src="mobile/phone-05-searching.png" width="240"> | **Send to:** searching the Wi-Fi. |
| <img src="mobile/phone-06-choose-device.png" width="240"> | **The devices found**, each with a tick box. |
| <img src="mobile/phone-07-home.png" width="240"> | **The main screen** with one device chosen. |
| <img src="mobile/phone-08-files-chosen.png" width="240"> | **Send file:** after Android's file chooser, the files are listed, and nothing goes before **Send**. |
| <img src="mobile/phone-09-sending.png" width="240"> | **Sending**, with a bar for the file on its way. |
| <img src="mobile/phone-10-sent.png" width="240"> | **Sent**, in the popup. |
| <img src="mobile/phone-11-after-sending.png" width="240"> | **After sending**, on the main screen. |

### Sending to several devices

| | |
|---|---|
| <img src="mobile/phone-12-choose-several.png" width="240"> | **Several devices ticked**, here with **Select all**. |
| <img src="mobile/phone-13-home-several.png" width="240"> | **The main screen** names every chosen device, in smaller letters. |
| <img src="mobile/phone-14-device-not-found.png" width="240"> | **A chosen device that is off** stays in the list, "not found". |
| <img src="mobile/phone-15-no-devices-found.png" width="240"> | **Nothing found**, and what to check. |
| <img src="mobile/phone-16-files-to-several.png" width="240"> | **The files before they go**, to three devices. |
| <img src="mobile/phone-17-sending-to-several.png" width="240"> | **Under way:** one device has them, one gets them now, one waits its turn. Under the devices, the files of the one in front. |
| <img src="mobile/phone-18-waiting-for-answer.png" width="240"> | **A device whose connection broke**, and one that asks first ("Waiting for an answer…"). |
| <img src="mobile/phone-19-several-over.png" width="240"> | **Over, with a device that missed some.** |
| <img src="mobile/phone-20-after-sending-problem.png" width="240"> | **The same on the main screen.** |
| <img src="mobile/phone-21-waiting-for-device.png" width="240"> | **A device that is off is waited for**, about ten minutes. |
| <img src="mobile/phone-22-waiting-status.png" width="240"> | **The waiting on the main screen**, with **Cancel**. |
| <img src="mobile/phone-23-sent-to-several.png" width="240"> | **It came back and got the file.** |
| <img src="mobile/phone-24-send-text.png" width="240"> | **Send text**, to three devices. |

### Receiving

| | |
|---|---|
| <img src="mobile/phone-25-received-text.png" width="240"> | **A text arrived:** **Copy**, **Save as file** or **Close**. |
| <img src="mobile/phone-26-receiving.png" width="240"> | **Files arriving.** |
| <img src="mobile/phone-27-received.png" width="240"> | **Saved.** |
| <img src="mobile/phone-28-after-receiving.png" width="240"> | **After receiving**, on the main screen. |
| <img src="mobile/phone-29-ask.png" width="240"> | **"Ask me first"**: who sends, how many, how big, each file, and where they would go. |
| <img src="mobile/phone-30-notifications.png" width="240"> | **With the app closed:** a question with **Decline** and **Save**, a text with **Copy**, and the notice that the app listens. |
| <img src="mobile/phone-31-notification-saved.png" width="240"> | **After Save in the notification.** |

### Settings, languages, dark, the update

| | |
|---|---|
| <img src="mobile/phone-32-settings.png" width="240"> | **Settings.** |
| <img src="mobile/phone-33-settings-bottom.png" width="240"> | **The foot of the settings**, with **Updates**. |
| <img src="mobile/phone-34-home-russian.png" width="240"> | **In Russian.** |
| <img src="mobile/phone-35-settings-russian.png" width="240"> | **The settings in Russian.** |
| <img src="mobile/phone-36-home-dark.png" width="240"> | **Dark.** |
| <img src="mobile/phone-37-choose-devices-dark.png" width="240"> | **The list of devices, dark.** |
| <img src="mobile/phone-38-update.png" width="240"> | **The update question**, with what is new. *Painted*, as for version 1.5.0 offered to 1.4.0. |

## The Mac

### Setting up

| | |
|---|---|
| <img src="desktop/mac-00-first-launch.png" width="300"> | **First start:** the same question about the code as on the phone. |
| <img src="desktop/mac-01-code-created.png" width="300"> | **A new code**, to be typed on the other devices. |
| <img src="desktop/mac-02-no-device-yet.png" width="300"> | **No device chosen yet:** **Send file** and **Send text** wait for one. |
| <img src="desktop/mac-03-enter-code.png" width="300"> | **Typing a code**, from **Change** beside it (with **New code**). |

### Sending to one device

| | |
|---|---|
| <img src="desktop/mac-04-searching.png" width="300"> | **Send to:** searching the Wi-Fi. |
| <img src="desktop/mac-05-choose-device.png" width="300"> | **The devices found**, each with a tick box. |
| <img src="desktop/mac-06-window.png" width="300"> | **The window** with one device chosen. |
| <img src="desktop/mac-07-files-chosen.png" width="300"> | **Send file:** after the Mac's file chooser, the files are listed, and nothing goes before **Send**. |
| <img src="desktop/mac-08-sending.png" width="300"> | **Sending**, in the box and in the status at the window's foot. |
| <img src="desktop/mac-09-sent.png" width="300"> | **Sent.** The box closes by itself a moment later. |
| <img src="desktop/mac-10-after-sending.png" width="300"> | **After sending**, in the status. |

### Sending to several devices

| | |
|---|---|
| <img src="desktop/mac-11-choose-several.png" width="300"> | **Several devices ticked**, here with **Select all**. |
| <img src="desktop/mac-12-window-several.png" width="300"> | **The window** names every chosen device. |
| <img src="desktop/mac-13-device-not-found.png" width="300"> | **A chosen device that is off** stays in the list, "not found". |
| <img src="desktop/mac-14-no-devices-found.png" width="300"> | **Nothing found**, and what to check. |
| <img src="desktop/mac-15-files-to-several.png" width="300"> | **The files before they go**, to three devices. |
| <img src="desktop/mac-16-sending-to-several.png" width="300"> | **Under way:** one device has them, one gets them now, one waits its turn. Under the devices, the files of the one in front. |
| <img src="desktop/mac-17-waiting-for-answer.png" width="300"> | **A device whose connection broke**, and one that asks first ("Waiting for an answer…"). |
| <img src="desktop/mac-18-several-over.png" width="300"> | **Over, with a device that missed some.** |
| <img src="desktop/mac-19-after-sending-problem.png" width="300"> | **The same in the status.** |
| <img src="desktop/mac-20-waiting-for-device.png" width="300"> | **A device that is off is waited for**, about ten minutes. |
| <img src="desktop/mac-21-waiting-status.png" width="300"> | **The waiting in the status**, with **Cancel**. The status grows over the last row of the settings, which scroll under it. |
| <img src="desktop/mac-22-sent-to-several.png" width="300"> | **It came back and got the files;** the box opens again to say so. |
| <img src="desktop/mac-23-send-text.png" width="300"> | **Send text**, to three devices. |

### Receiving

| | |
|---|---|
| <img src="desktop/mac-24-ask.png" width="300"> | **"Ask me first"**: a small panel above other apps that does not take the keyboard. |
| <img src="desktop/mac-25-received-text.png" width="300"> | **A text arrived**, in the same kind of panel. |
| <img src="desktop/mac-26-receiving.png" width="300"> | **Files arriving**, in the window and in the status at its foot. |
| <img src="desktop/mac-27-received.png" width="300"> | **Saved.** |

### Languages, dark, the update

| | |
|---|---|
| <img src="desktop/mac-28-window-russian.png" width="300"> | **The window in Russian.** |
| <img src="desktop/mac-29-ask-russian.png" width="300"> | **The question in Russian.** |
| <img src="desktop/mac-30-received-text-russian.png" width="300"> | **A text in Russian.** |
| <img src="desktop/mac-31-sending-to-several-russian.png" width="300"> | **Sending to three devices in Russian:** the longer lines wrap, the buttons hold. |
| <img src="desktop/mac-32-window-dark.png" width="300"> | **Dark.** |
| <img src="desktop/mac-33-choose-devices-dark.png" width="300"> | **The list of devices, dark.** |
| <img src="desktop/mac-34-update.png" width="300"> | **The update question** on a Mac, where the download page opens in the browser: 1.5.0 offered to 1.4.0. |
