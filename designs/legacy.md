# Earlier Android and Mac design handoff

This is the earlier design brief. Use the [December 11 handoff](README.md) for implementation.

The approved Android and Mac design has two sending actions. Choose a
recipient, then **Send file** to pick one or more files or **Send text**
to compose a message. Receiving follows the recipient’s settings.

### Earlier handoff files

1. Open the [interactive design](redesign/index.html) in a browser. Switch
   platform, language, theme or window size to try the flows with sample devices.
2. Use the [screen atlas](redesign/atlas.html) for individual PNGs. It covers
   31 Android states, 22 Mac states, the icon and layout variants.
3. For implementation, read the [design guide](redesign/GUIDE.md). It maps
   each flow to its Flutter, Kotlin or Swift owner and lists the native
   acceptance checks. The [editable sources and assets](redesign/) live
   beside the preview.

Take the [handoff ZIP](redesign/legacy-handoff.zip) to a different
checkout and extract it at the project root to preserve repository links.
For offline review, extract it anywhere and open `designs/redesign/index.html`.
The prototype simulates transfers and system dialogs. Native implementation
and device checks are tracked in the repository’s [open items](../docs/open-items.md).
[Pictures of the apps as they are](screenshots/) were taken on 14 December 2026
from what was built after version 2.1.2 and is not published yet: the phone in `screenshots/mobile/`, the Mac in
`screenshots/desktop/`. The page there says what each shows and how it was
taken.

[![File Syncer redesign on Android and Mac](redesign/preview.png)](redesign/index.html)

## What the app is

File Syncer sends files and text between one person's own devices over
Wi-Fi. Devices with the same six-digit code discover one another on the
local network and exchange data directly. Android and Mac are the
current platforms.

**Send file** opens the system picker, which supports selecting one or more
files. **Send text** opens a composer for a note or link. An incoming file
can be saved automatically or approved first. Incoming text gives the
recipient a choice of copying, saving or closing it.

The [launcher and status icons](redesign/index.html#icon/app-icon) have
editable masters and previews at several sizes.

## The four ideas a user has to understand

- **Your code.** Six digits shared by one person's devices. Only devices
  with the same code see each other. Create the code on one device and type it on the others.
  Look it up later in settings.
- **Send to.** The devices found on the Wi-Fi are listed by name. The user
  picks a destination once and it stays chosen. With only one other device around, it is
  chosen automatically.
- **Each device has a name**, shown on the other devices. It starts as the
  system's name and can be changed.
- **Transfer status** shows progress, the latest result and any recovery
  instructions. Longer status messages wrap.

## The phone

| Picture | What it is |
|---|---|
| ![](redesign/screens/phone-00-first-launch.png) | **First launch.** The phone requests file access to save incoming files. One button opens Android’s permission settings. |
| ![](redesign/screens/phone-11-first-launch-code.png) | **First launch, second step: the code.** What a code is for, and the two ways to get one. Nothing else is on the screen until the phone has a code. |
| ![](redesign/screens/phone-12-code-created.png) | **A new code.** After "Create a new code" the phone shows it once, to be typed on the other devices. It is the one number the user has to carry from one device to another. |
| ![](redesign/screens/phone-13-enter-code.png) | **Entering a code.** Opens from "I have a code" and from "Change code…" in the settings (only there with "New code"). Only digits can be typed; **Save** is off until there are six. |
| ![](redesign/screens/phone-01-home.png) | **Main screen.** The recipient panel shows where the transfer will go. **Send file** and **Send text** sit directly underneath, with the transfer status at the bottom. The gear opens settings. |
| ![](redesign/screens/phone-02-choose-device.png) | **Choosing a device.** Opens from "Send to". Shows "Searching…" for about three seconds, then the names; the chosen one has a check mark. With nothing found it explains why (same Wi-Fi, app open on the other device). |
| ![](redesign/screens/phone-03-send-text.png) | **Send text.** A box to type or paste into. If sending fails, the text is still in the box next time. |
| ![](redesign/screens/phone-04-after-sending.png) | **After sending.** The status line says how it went: "Text sent", "Sent 3", "Sent 3, failed 1", "MacBook Pro not found…" |
| ![](redesign/screens/phone-07-received-text.png) | **A text arrived.** Read it and choose **Copy**, **Save as file** or **Close**. |
| ![](redesign/screens/phone-08-ask.png) | **"Ask me first".** With this setting on, the phone asks before saving files: who is sending, how many, how big. |
| ![](redesign/screens/phone-09-after-receiving.png) | **After receiving.** The status line names what arrived last, from whom and when. |
| ![](redesign/screens/phone-05-settings.png) | **Settings.** The device's name, its code with the way to change it, whether to ask before saving, the language, and the switch for receiving while the app is closed, with a note under it that says what the switch's position means. |
| ![](redesign/screens/phone-10-notifications.png) | **Notifications.** While background receiving is active, an incoming file request offers **Decline** and **Save**. A received text notice names the sender, shows the beginning of the text and has **Copy**, which copies the whole text without opening File Syncer; on a locked phone it says "Tap to open" in place of the words (added on 2026-12-07; the picture is from before and shows the notice without them). A separate notice confirms saved files. Android also shows a persistent service notification. Tap a notice to open File Syncer. |
| ![](redesign/screens/phone-06-settings-russian.png) | **The same in Russian.** Russian and Serbian words are noticeably longer than English ones; every layout has to survive that. |

## The Mac

The Mac app lives in the menu bar and keeps receiving with its window
closed. The window is small and holds everything.

| Picture | What it is |
|---|---|
| ![](redesign/screens/mac-01-window.png) | **The window.** Choose a recipient, then **Send file** or **Send text**. Below, set this Mac’s name, code, receiving folder, approval policy, after-save behavior, startup and language. The status stays at the bottom with room for a notification warning. |
| ![](redesign/screens/mac-07-first-launch.png) | **First launch.** The same question about the code as on the phone; the window shows nothing else until it is answered. Entering a code opens the same small box as on the phone. |
| ![](redesign/screens/mac-03-ask.png) | **"Ask me first" on the Mac.** A small panel that floats above other apps without taking the keyboard, so it also appears when the window is closed. |
| ![](redesign/screens/mac-02-received-text.png) | **A text arrived.** The same three choices as on the phone, in a floating panel. Long texts scroll. |
| ![](redesign/screens/mac-04-window-russian.png) | **The window in Russian.** |
| ![](redesign/screens/mac-05-received-text-russian.png) ![](redesign/screens/mac-06-ask-russian.png) | **The two panels in Russian.** Buttons grow with their labels. |

The [Mac scenarios](redesign/atlas.html#mac-states) also cover these system surfaces.

- **The menu bar icon** with its menu: Open File Syncer, Show folder, Quit.
- **The notification** after files arrive ("3 files received from Pixel 8");
  clicking it selects the files in Finder.
- **The system's own file and folder choosers**, which the app can't
  restyle.

## What happens, step by step

**Sending files (either direction)**

Before anything, once per device: the code. A device with another code is
simply not in the list.

1. The user taps **Send file** and picks files in the system's chooser.
   Since 2026-12-03 a popup then lists them and nothing goes before
   **Send** in it (below, "The list and the two popups").
2. Status: "Looking for MacBook Pro…", then "Sending 2 of 5…".
3. If the other device is set to ask first: "Waiting for an answer on
   MacBook Pro…" until someone there taps Save or Decline.
4. Status: "Sent 5". On the other device: a notification (Mac) or the status
   line (phone). Nothing there is ever replaced; a second file of the same
   name becomes "name (2)".

**While files travel (added in the app on 2026-12-02, after this design).**
The status area of both devices grows: under the line ("Sending 1 of 2…",
"Receiving file 1 of 2…") a thin bar filled as far as the transfer is, and
under the bar one small line: "42% · 4.2 GB of 10.0 GB · 31.0 MB/s · about
4 min left" (the speed and the time appear after two seconds). Beside the
line stands **Cancel**, as a link in the accent colour, from the first
moment of a send ("Looking for MacBook Pro…") to its end. Afterwards:
"Cancelled. Sent 1 of 3." or, when the other device cancelled, "Stopped on
MacBook Pro. Sent 1 of 3." The bar takes the colour of the status sign.
**The editable preview and its exported screens (`phone-state-looking`,
`-waiting`, `-sending`, `-receiving`, `mac-state-sending`) do not show
this yet;** the app is ahead of them here. Nobody has approved this look:
it was built to fit the existing status area.

**While sends wait for their device (added in the app on 2026-12-03,
after this design).** When the other device does not answer, the status
area says "Waiting for iPad. Open File Syncer there." with the clock as
its sign, on phones and computers, and under it one small line: "about 9
min left", or "2 sends · about 9 min left" when more than one send
waits. **Cancel** stands beside it as it does beside a transfer. There is
no bar. A send that failed in the meantime stands under all of it in the
colour of a problem ("Sent 0 of 2. The connection was lost."), on a
computer with the warning triangle before it. **Send file**, **Send
text** and **Send to** stay usable. The
editable preview and its exported screens do not show this either; the
owner approved it from a sketch in words, not from a picture.

**The list and the two popups (added in the app on 2026-12-03, after
this design).** Built with the design's own pop-up (`Panel`: a sheet from
the bottom on a phone, a box in the middle of the window on a computer)
and its buttons.

- *The list.* Small line above ("To MacBook Pro"), headline "Send 3
  files?", under it "47.9 MB total", then one row for each file: its
  name, its size at the end, and a cross that takes it out. Buttons:
  **Send** (the main one, with the arrow) and **Cancel**. More than six
  files scroll inside the popup.
- *The send.* The same popup: headline "3 files · 47.9 MB", a line in
  bold that says where the send stands ("Sending 2 of 3…", "Waiting for
  iPad. Open File Syncer there." with "about 9 min left" under it,
  "Starts when the transfer under way is over."), and the rows: a file
  that waits shows its size; one on its way a thin bar in the accent
  colour and under it "55% · 2.1 MB of 3.8 MB · about 2 min left"; one that
  arrived a green check; one that did not "Could not be sent" in the
  colour of a problem. Buttons: **Close** (the main one) and **Stop
  sending**. When it is over and something did not go, the bold line is
  in the colour of a problem and only **Close** is left.
- *The arrival.* The same on the receiving device: "From Pixel 8", "3
  files · 47.9 MB", "Receiving file 2 of 3…", the rows, **Close** and
  **Stop**; at the end "Saved 1 of 3." and "Not received".
- *The question* ("Save incoming files?") has the same rows, with
  sizes, between its summary and the folder.

The editable preview and its exported screens show none of this. The
owner approved it from sketches in words, not from a picture; real
screens of 2026-12-03 from the iPhone simulator and a Mac window were
shown to the owner with the report, and are not in this folder.

**Sending to several devices (added in the app on 2026-12-10, after this
design).** The owner chose it from mockups in the browser; the design
with what they chose is
`docs/superpowers/specs/2026-12-10-send-to-several-devices-design.md`.

| | |
|---|---|
| ![](redesign/screens/app-several-list-phone.png) | **The Send to list** has a tick box in each row, **Done** and **Select all** (on a computer a link at the lower left). A tap ticks or unticks; nothing is chosen before **Done**. A chosen device that is not found now is listed with "not found". The dark card names every chosen device in smaller letters; when they do not fit, as many as fit and "+ 2". *The app on Android 15 in the emulator, with two play devices.* |
| ![](redesign/screens/app-several-popup-phone.png) | **The popup of a send to several devices.** Small line "To 2 devices", headline, the bold line, then a row for each device: its name, and at the end how it stands ("Sent" in green, "Now" in the accent colour with the bar and the line of a transfer under it, "Waits its turn", "Waiting · about 9 min left", or how it ended, in the colour of a problem). Under a small label ("Going to MacBook Pro now") the rows of the files, as in the popup of one send. *The same emulator.* |
| ![](redesign/screens/app-several-over-phone.png) | **Over, with a device that missed it.** One line says who has it and who does not; the device that missed it says why in its row; the files are a plain list, because which file missed which device is not shown. *The same emulator: the connection to the first play device broke.* |
| ![](redesign/screens/app-several-list-computer.png) ![](redesign/screens/app-several-popup-computer.png) | **The same on a computer.** *Painted by the app's own drawing code on the build Mac, not pictures of a window: the window's own parts around them are missing.* |

The list before sending, and the box a text is typed into, say "To
MacBook Pro, Windows laptop and iPad". The editable preview and its other
exported screens (`phone-02-choose-device`, `mac-state-devices`) still
show the list as it was, with one device and a check.

**Sending a text**

1. Choose **Send text**, type or paste, then send.
2. On the other device a box appears with the text and Copy / Save as file /
   Close. Nothing is saved or copied unless the user chooses it.

**When something is wrong**, the status line says what and what to do:
"MacBook Pro not found. Make sure both devices are on the same Wi-Fi, and
that File Syncer is open there.", "Declined on MacBook Pro", "MacBook Pro is
busy. Try again in a moment.", "Other devices can't find this Mac. Allow
File Syncer under System Settings › Privacy & Security › Local Network."
The full list is in the project's main `README.md`.

**The update (added in the app on 2026-12-07, after this design;
published in 1.3.0).** Built with the design's own pop-up (`Panel`) and its
buttons, on Android, Windows and the Mac. An iPhone or iPad has none of
it.

- *The question.* The download sign, a small line with the new version
  ("Version 1.3.0"), headline "Update File Syncer?", under it "Version
  1.3.0 is available. You have 1.2.0." Buttons: **Update** (the main
  one, with the download sign) and **Not now**. On a Mac the main button
  is **Download**, with a small grey line above the buttons: "The
  download page opens in your browser."
- *What is new* (added on 2026-12-09). When the version says so, under
  that sentence: the heading "What is new" in the sentence's size and a
  heavier weight, then at most five lines in the sentence's own style,
  each with a small dot before it and its further lines indented under
  its first word. On a Mac the grey line about the download page comes
  after the list. A version that says nothing has no heading.
- *The update under way.* The same pop-up with the headline "Updating
  File Syncer": a thin bar in the accent colour and under it "77% ·
  41.7 MB of 53.7 MB", with **Cancel**; while files are being sent or
  received, a sentence that the update waits for them, with **Cancel**;
  then a sentence about what the system does next, with **Close**; a
  failure in the colour of a problem, with **Close**.
- *The settings.* On the phone a group **Updates** at the foot of the
  page: a row with the small label "Version 1.2.0", the words **Update
  to the latest** and the download sign, and a switch **Check for
  updates automatically**. In a computer's window two rows in
  **General**: "Version 1.2.0" with the link **Update to the latest**,
  and the same switch. After a tap the row's words say how it went:
  "Checking…", "You have the latest version", "Can't check right now".

The editable preview and its exported screens show none of this, and
the owner approved it in words. Real screens of 2026-12-07 from the
Android emulator and a Mac window exist only with the report.

## What a redesign has to keep in mind

- **Three languages** (English, Russian, Serbian), chosen by the system or
  in the settings. Russian and Serbian labels are up to twice as long. The
  longest status sentence is about 170 characters.
- **Device names** are up to 30 characters and are the user's own words.
- **The phone is also used sideways.** The main screen scrolls then, and the
  Send text box shrinks to stay above the keyboard.
- **Light and dark.** The app follows the system’s setting. The preview supports both appearances.
- **What is ours to restyle:** everything in the phone app and in the Mac
  window (built with Flutter), the two floating Mac panels, the menu bar
  icon, the app icon, and the small one-colour icon of the phone's
  notifications (`app/android/app/src/main/res/drawable/ic_notice.xml`).
  The layout of a notification itself is Android's.
- **What belongs to the system:** file and folder choosers, notifications,
  permission prompts, the window's title bar.
- **Preview sizes.** Android opens at 390 × 844 logical pixels and Mac at
  460 × 760. Use **Size** in the interactive preview for a narrower or
  landscape phone and the minimum Mac layout.
- **The code** is always six digits, shown in two halves ("483 920").
  It is typed far more often on a phone than on a computer.

## Planned platform

A Windows app is planned with the same window layout as the Mac.
