# File Syncer: how it works, and what it looks like today

This folder is the brief for a visual redesign. It shows every screen the
app has today and explains what each one is for. The pictures were taken
from the real apps on 29 November 2026 with sample names ("MacBook Pro",
"Pixel 8").

## What the app is

File Syncer sends files and text between one person's own devices over
Wi-Fi. Today there is an Android phone app and a Mac app; a Windows app is
planned. There are no accounts, no cloud and no internet: the devices find
each other on the same Wi-Fi and talk directly. Several people can use it
on one Wi-Fi: a six-digit code tells one person's devices from another's.

Every device does the same four things:

1. **Send files** to another device.
2. **Send a text** to another device (a link, a password, a note).
3. **Receive** files and texts from another device, also while the app is
   closed (the Mac from its menu bar, the phone from the background).
4. The phone only: **Sync**, which sends every screenshot the chosen device
   hasn't got yet.

The current icon is `screenshots/icon.png`.

## The four ideas a user has to understand

- **Your code.** Six digits shared by one person's devices. Only devices
  with the same code see each other. The first device creates the code, the
  others are given it by typing; after that it is only looked up, in the
  settings.

- **Send to.** The devices found on the Wi-Fi are listed by name. The user
  picks one once; it stays chosen. With only one other device around, it is
  chosen automatically.
- **Each device has a name**, shown on the other devices. It starts as the
  system's name and can be changed.
- **One status line** says how things stand: ready, sending, receiving, what
  went wrong and what to do about it. It is the only place for feedback, so
  it must stay readable when the sentence is long.

## The phone

| Picture | What it is |
|---|---|
| ![](screenshots/phone-00-first-launch.png) | **First launch.** The app needs access to the phone's files before it can do anything. One sentence, one button. |
| ![](screenshots/phone-11-first-launch-code.png) | **First launch, second step: the code.** What a code is for, and the two ways to get one. Nothing else is on the screen until the phone has a code. |
| ![](screenshots/phone-12-code-created.png) | **A new code.** After "Create a new code" the phone shows it once, to be typed on the other devices. It is the one number the user has to carry from one device to another. |
| ![](screenshots/phone-13-enter-code.png) | **Entering a code.** Opens from "I have a code" and from "Change code…" in the settings (only there with "New code"). Only digits can be typed; **Save** is off until there are six. |
| ![](screenshots/phone-01-home.png) | **Main screen.** From the top: where to send; the two send buttons; the screenshots count with the big **Sync** button; the status line. The gear opens the settings. Sync is the action used most. |
| ![](screenshots/phone-02-choose-device.png) | **Choosing a device.** Opens from "Send to". Shows "Searching…" for about three seconds, then the names; the chosen one has a check mark. With nothing found it explains why (same Wi-Fi, app open on the other device). |
| ![](screenshots/phone-03-send-text.png) | **Send text.** A box to type or paste into. If sending fails, the text is still in the box next time. |
| ![](screenshots/phone-04-after-sending.png) | **After sending.** The status line says how it went: "Text sent", "Sent 3", "Sent 3, failed 1", "MacBook Pro not found…" |
| ![](screenshots/phone-07-received-text.png) | **A text arrived.** It is shown, not saved. The user chooses: **Copy**, **Save as file**, or **Close**. |
| ![](screenshots/phone-08-ask.png) | **"Ask me first".** With this setting on, the phone asks before saving files: who is sending, how many, how big. |
| ![](screenshots/phone-09-after-receiving.png) | **After receiving.** The status line names what arrived last, from whom and when. |
| ![](screenshots/phone-05-settings.png) | **Settings.** The device's name, its code with the way to change it, whether to ask before saving, the language, and the switch for receiving while the app is closed, with a note under it that says what the switch's position means. |
| ![](screenshots/phone-10-notifications.png) | **Notifications.** The phone receives with the app closed, so what happens then arrives here. From the top: a question with **Decline** and **Save** on it ("Ask me first"); a received text, shown without its words, because a notification can be read by anyone holding the phone; and, under "Silent", the permanent one that Android requires while the app is ready to receive. Received files get one too ("3 files received from MacBook Pro"). Tapping any of them opens the app. |
| ![](screenshots/phone-06-settings-russian.png) | **The same in Russian.** Russian and Serbian words are noticeably longer than English ones; every layout has to survive that. |

## The Mac

The Mac app lives in the menu bar and keeps receiving with its window
closed. The window is small and holds everything.

| Picture | What it is |
|---|---|
| ![](screenshots/mac-01-window.png) | **The window.** Top: where to send and the two send buttons (the Mac has no Sync). Below the line, the settings: this device's name, its code, the folder for received files, whether to ask first, what happens after files are saved, start at login, language. Bottom: the status line, and under it a second line in red for a warning that doesn't stop the app. |
| ![](screenshots/mac-07-first-launch.png) | **First launch.** The same question about the code as on the phone; the window shows nothing else until it is answered. Entering a code opens the same small box as on the phone. |
| ![](screenshots/mac-03-ask.png) | **"Ask me first" on the Mac.** A small panel that floats above other apps without taking the keyboard, so it also appears when the window is closed. |
| ![](screenshots/mac-02-received-text.png) | **A text arrived.** The same three choices as on the phone, in a floating panel. Long texts scroll. |
| ![](screenshots/mac-04-window-russian.png) | **The window in Russian.** |
| ![](screenshots/mac-05-received-text-russian.png) ![](screenshots/mac-06-ask-russian.png) | **The two panels in Russian.** Buttons grow with their labels. |

Not pictured:

- **The menu bar icon** with its menu: Open File Syncer, Show folder, Quit.
- **The notification** after files arrive ("3 files received from Pixel 8");
  clicking it selects the files in Finder.
- **The system's own file and folder choosers**, which the app can't
  restyle.

## What happens, step by step

**Sending files (either direction)**

Before anything, once per device: the code. A device with another code is
simply not in the list.

1. The user taps **Send files…** and picks files in the system's chooser.
2. Status: "Looking for MacBook Pro…", then "Sending 2 of 5…".
3. If the other device is set to ask first: "Waiting for an answer on
   MacBook Pro…" until someone there taps Save or Decline.
4. Status: "Sent 5". On the other device: a notification (Mac) or the status
   line (phone). Nothing there is ever replaced; a second file of the same
   name becomes "name (2)".

**Sending a text**

1. **Send text…**, type or paste, **Share**.
2. On the other device a box appears with the text and Copy / Save as file /
   Close. Nothing is saved or copied unless the user chooses it.

**Sync (phone)**

1. The main screen shows how many screenshots the chosen device hasn't got:
   "3 not synced".
2. **Sync** sends them; the count goes to 0. The phone remembers per device
   what it has already sent.

**When something is wrong**, the status line says what and what to do:
"MacBook Pro not found. Make sure both devices are on the same Wi-Fi, and
that File Syncer is open there.", "Declined on MacBook Pro", "MacBook Pro is
busy. Try again in a moment.", "Other devices can't find this Mac. Allow
File Syncer under System Settings › Privacy & Security › Local Network."
The full list is in the project's main `README.md`.

## What a redesign has to keep in mind

- **Three languages** (English, Russian, Serbian), chosen by the system or
  in the settings. Russian and Serbian labels are up to twice as long. The
  longest status sentence is about 170 characters.
- **Device names** are up to 30 characters and are the user's own words.
- **The phone is also used sideways.** The main screen scrolls then, and the
  Send text box shrinks to stay above the keyboard.
- **Light and dark.** The app follows the system's setting; only light is
  pictured.
- **What is ours to restyle:** everything in the phone app and in the Mac
  window (built with Flutter), the two floating Mac panels, the menu bar
  icon, the app icon, and the small one-colour icon of the phone's
  notifications (`app/android/app/src/main/res/drawable/ic_notice.xml`).
  The layout of a notification itself is Android's.
- **What belongs to the system:** file and folder choosers, notifications,
  permission prompts, the window's title bar.
- **Sizes today:** the Mac window opens at 460 × 760 points, can be made
  larger, and no smaller than 460 × 720; the phone pictures are
  1080 × 2400 pixels.
- **The code** is always six digits, shown in two halves ("483 920").
  It is typed far more often on a phone than on a computer.

## What is about to change

- **A Windows app** with the same window as the Mac's.
