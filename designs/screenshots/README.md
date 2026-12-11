# Pictures of the apps as they are

Taken on 11 December 2026 from the test version 1.5.9 (build 6), the one
with sending to several devices, which is to be published as 1.6.0. The
pictures before these (29 November 2026, the app before the redesign) are
in the repository's history.

How they were taken:

- **Phone:** the Android app in the emulator (Android 15), with Android's
  demo mode for a tidy status bar. The other devices are played on the
  build Mac by the `receiver` package under the sample code, with sample
  names; one of them was made slow or asks first, so that a transfer or
  a question lasts long enough to take a picture.
- **Mac:** a second copy of the Mac app with a temporary home folder,
  `screencapture` of its window. The owner's own app was stopped for
  those minutes and started again afterwards.
- **Painted:** what a script cannot reach in a real window (a click into
  the Mac window is not done from a script; see `docs/lessons.md`) was
  painted by the app's own drawing code in a throwaway test, with the
  Roboto font instead of the Mac's own. These have no title bar.

Only sample names ("MacBook Pro", "Pixel 8", "iPad", "Windows laptop")
and the sample code `483 920` are shown. The one other code, on the
picture of a new code, was made by the emulator and is used by no device.
How to take them again: `docs/lessons.md`, "Take pictures for `designs/`".

Windows and the iPhone and iPad app are not pictured. The Windows window
holds what the Mac window holds, in Windows' own frame; the iPhone and
iPad app looks like the phone.

## The phone

### Setting up

| | |
|---|---|
| <img src="phone-00-first-launch.png" width="240"> | **First start.** The app asks for access to files, to save what arrives. |
| <img src="phone-01-first-launch-code.png" width="240"> | **The code.** Create one on the first device, or type the one you have. |
| <img src="phone-02-code-created.png" width="240"> | **A new code**, to be typed on the other devices. |
| <img src="phone-03-no-device-yet.png" width="240"> | **No device chosen yet.** |
| <img src="phone-04-enter-code.png" width="240"> | **Typing a code**, here from the settings (with **New code**). |

### Sending to one device

| | |
|---|---|
| <img src="phone-05-searching.png" width="240"> | **Send to:** searching the Wi-Fi. |
| <img src="phone-06-choose-device.png" width="240"> | **The devices found**, each with a tick box. |
| <img src="phone-07-home.png" width="240"> | **The main screen** with one device chosen. |
| <img src="phone-08-files-chosen.png" width="240"> | **Send file:** after Android's file chooser, the files are listed, and nothing goes before **Send**. |
| <img src="phone-09-sending.png" width="240"> | **Sending**, with a bar for the file on its way. |
| <img src="phone-10-sent.png" width="240"> | **Sent**, in the popup. |
| <img src="phone-11-after-sending.png" width="240"> | **After sending**, on the main screen. |

### Sending to several devices

| | |
|---|---|
| <img src="phone-12-choose-several.png" width="240"> | **Several devices ticked**, here with **Select all**. |
| <img src="phone-13-home-several.png" width="240"> | **The main screen** names every chosen device, in smaller letters. |
| <img src="phone-14-device-not-found.png" width="240"> | **A chosen device that is off** stays in the list, "not found". |
| <img src="phone-15-no-devices-found.png" width="240"> | **Nothing found**, and what to check. |
| <img src="phone-16-files-to-several.png" width="240"> | **The files before they go**, to three devices. |
| <img src="phone-17-sending-to-several.png" width="240"> | **Under way:** one device has them, one gets them now, one waits its turn. Under the devices, the files of the one in front. |
| <img src="phone-18-waiting-for-answer.png" width="240"> | **A device whose connection broke**, and one that asks first ("Waiting for an answer…"). |
| <img src="phone-19-several-over.png" width="240"> | **Over, with a device that missed some.** |
| <img src="phone-20-after-sending-problem.png" width="240"> | **The same on the main screen.** |
| <img src="phone-21-waiting-for-device.png" width="240"> | **A device that is off is waited for**, about ten minutes. |
| <img src="phone-22-waiting-status.png" width="240"> | **The waiting on the main screen**, with **Cancel**. |
| <img src="phone-23-sent-to-several.png" width="240"> | **It came back and got the file.** |
| <img src="phone-24-send-text.png" width="240"> | **Send text**, to three devices. |

### Receiving

| | |
|---|---|
| <img src="phone-25-received-text.png" width="240"> | **A text arrived:** **Copy**, **Save as file** or **Close**. |
| <img src="phone-26-receiving.png" width="240"> | **Files arriving.** |
| <img src="phone-27-received.png" width="240"> | **Saved.** |
| <img src="phone-28-after-receiving.png" width="240"> | **After receiving**, on the main screen. |
| <img src="phone-29-ask.png" width="240"> | **"Ask me first"**: who sends, how many, how big, each file, and where they would go. |
| <img src="phone-30-notifications.png" width="240"> | **With the app closed:** a question with **Decline** and **Save**, a text with **Copy**, and the notice that the app listens. |
| <img src="phone-31-notification-saved.png" width="240"> | **After Save in the notification.** |

### Settings, languages, dark, the update

| | |
|---|---|
| <img src="phone-32-settings.png" width="240"> | **Settings.** |
| <img src="phone-33-settings-bottom.png" width="240"> | **The foot of the settings**, with **Updates**. |
| <img src="phone-34-home-russian.png" width="240"> | **In Russian.** |
| <img src="phone-35-settings-russian.png" width="240"> | **The settings in Russian.** |
| <img src="phone-36-home-dark.png" width="240"> | **Dark.** |
| <img src="phone-37-choose-devices-dark.png" width="240"> | **The list of devices, dark.** |
| <img src="phone-38-update.png" width="240"> | **The update question**, with what is new. *Painted*, as for version 1.5.0 offered to 1.4.0. |

## The Mac

| | |
|---|---|
| <img src="mac-01-window.png" width="300"> | **The window** with one device chosen. |
| <img src="mac-02-window-several.png" width="300"> | **Three devices chosen.** |
| <img src="mac-03-first-launch.png" width="300"> | **First start:** the same question about the code as on the phone. |
| <img src="mac-04-ask.png" width="300"> | **"Ask me first"**: a small panel above other apps that does not take the keyboard. |
| <img src="mac-05-received-text.png" width="300"> | **A text arrived**, in the same kind of panel. |
| <img src="mac-06-receiving.png" width="300"> | **Files arriving**, in the window and in the status at its foot. |
| <img src="mac-07-received.png" width="300"> | **Saved.** |
| <img src="mac-08-window-russian.png" width="300"> | **The window in Russian.** |
| <img src="mac-09-ask-russian.png" width="300"> | **The question in Russian.** |
| <img src="mac-10-received-text-russian.png" width="300"> | **A text in Russian.** |
| <img src="mac-11-window-dark.png" width="300"> | **Dark.** The title bar is cut off: the Mac was light when the picture was taken, and its title bar stayed light. |

### Painted: what needs a click in the window

The same on Windows, in Windows' own frame.

| | |
|---|---|
| <img src="computer-01-choose-devices.png" width="300"> | **Send to:** tick boxes, **Select all**, **Cancel** and **Done**; a chosen device that is off says "not found". |
| <img src="computer-02-files-chosen.png" width="300"> | **The files before they go.** |
| <img src="computer-03-sending-to-several.png" width="300"> | **A send to three devices under way.** |
| <img src="computer-04-update.png" width="300"> | **The update question** on a Mac, where the download page opens in the browser. |
