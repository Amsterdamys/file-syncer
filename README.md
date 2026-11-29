# File Syncer

Sends files and text between your own devices over Wi-Fi: an Android phone
and a Mac today. Every device both sends and receives.

- **Send files…**: pick any files, they land in the other device's folder.
- **Send text…**: type or paste a text; the other device shows it in a window
  with **Copy** and **Save as file**.
- **Sync** (phone only): sends every screenshot the chosen device hasn't got
  yet. What was synced is remembered per device.

It needs no internet: the devices talk to each other directly and only have
to be on the same Wi-Fi.

The apps were called "Screenshot Sync" at first; file and package names
inside the project still say `screensync`.

## How it works for you

- **Your code.** Six digits that your devices share. Only devices with the
  same code see each other, so several people on one Wi-Fi each see just
  their own devices. A new device asks at first launch: **Create a new
  code** on your first device, **I have a code** on the others. The code is
  always shown in the settings and can be changed there.
- **Names.** Each device has a name, shown on the others. It starts as the
  system's name ("Xiaomi 11T Pro") and can be changed in the app: in the
  window on the Mac, behind the gear on the phone.
- **Send to.** The list shows the devices found on the Wi-Fi right now. The
  one you pick is remembered. With nothing picked and exactly one device
  around, that one is picked for you.
- **Receiving.** Files are saved under their own names; a file that is
  already there is never replaced, the new one becomes `name (2).ext`. Sync
  is the exception: a screenshot synced again replaces its older copy.
- **Ask me first.** With this on, a device asks before it saves files. A
  text is never asked about, because it is only shown.
- **A received text** is not saved and not copied by itself. The window
  offers **Copy**, **Save as file** (into the receiving folder) and
  **Close**. Texts can be up to 1 MB.
- **A text that couldn't be sent** is still in the **Send text…** box the
  next time you open it.
- **Languages.** English, Russian and Serbian (Latin script). The app follows
  the system's language; **Language** in the settings (the window on the Mac,
  the gear on the phone) sets another one.
- **The phone receives in the background too**, with the app closed or the
  screen off. A permanent notification, "Ready to receive", shows it. See
  **Phone** below for what that needs.

## Mac

- **Install or update:** `tool/install_mac.sh`. It builds the app, puts it
  into `/Applications` and opens it.
- **First run:** macOS asks to allow notifications in a banner at the top
  right; choose **Options → Allow**. If the banner goes away unanswered,
  macOS counts that as "no": turn notifications on under System Settings →
  Notifications → File Syncer. macOS also asks about devices on the local
  network (that is how devices find each other) and about the Documents
  folder; allow both.
- **The window:** where to send, **Send files…**, **Send text…**, this
  device's name, your code, the folder for received files, **Save automatically** or
  **Ask me first**, and what happens after files are saved: **Just notify
  me** or **Show them in Finder**.
- **In the background:** closing the window keeps the app running behind its
  menu bar icon. Open it again from the menu bar icon, Spotlight or
  `/Applications`. **Start at login** is a checkbox in the window.
- **Received files** go to the folder shown in the window; at first that is
  `~/Documents/phone-screenshots`. A notification appears; clicking it
  selects the new files in Finder.
- **Log:** `~/Library/Logs/screensync.log`
- **Uninstall:** quit the app from its menu bar icon, then
  ```sh
  rm -rf "/Applications/File Syncer.app"
  rm -f ~/Library/LaunchAgents/dev.screensync.mac.plist
  rm -rf ~/Library/Application\ Support/dev.screensync.mac
  ```

## Phone

- **Build and install** (phone plugged in over USB, with USB debugging and
  "Install via USB" turned on; `adb` is in the Android SDK's
  `platform-tools`):
  ```sh
  cd app
  flutter build apk --release
  adb install -r build/app/outputs/flutter-apk/app-release.apk
  ```
- **Never use `flutter install`.** It uninstalls the app first, and that
  wipes its name, its chosen device and the lists of what was synced.
- **First launch:** tap **Allow file access** and turn the access on, then
  create a code or enter the one your other devices have.
- **Received files** go to `Download/File Syncer` and show up in the gallery
  and the file apps.
- **Settings** (the gear): this device's name, your code, **Save
  automatically** or
  **Ask me first**, the language, and **Receive while File Syncer is
  closed**.
- **In the background.** With that switch on (it is at first), the phone
  receives whether the app is open or not, also after the phone was
  restarted or the app updated. Android shows a permanent notification for
  it. On first launch the app asks to allow notifications: say yes, or
  questions and received texts only show when you open the app.
  - While the app isn't on screen, what arrives is a notification: files
    ("3 files received from…"), a text ("Text from…", without its words;
    tap to read it), and with **Ask me first** the question, with
    **Decline** and **Save** right on the notification.
  - With the switch off, the phone receives only while the app is on its
    screen, and the permanent notification goes.
  - Some phones (Xiaomi, among others) stop apps in the background on their
    own. If the phone stops being found after a while: Settings → Apps →
    File Syncer → turn **Autostart** on and set **Battery saver** to **No
    restrictions**.
- **Uninstalling the app forgets what was synced.** After a reinstall the
  next Sync sends every screenshot again.

## What the status line means

`X` stands for the name of the device you send to. The lines are given here
in English; `app/lib/src/l10n.dart` has every text in all three languages.

| It says | What it means, and what to do |
|---|---|
| `X not found. Make sure both devices are on the same Wi-Fi, and that File Syncer is open there.` | The other app isn't running (on a phone with background receiving turned off: isn't on screen), the two aren't on the same Wi-Fi, or X now has another code. |
| `No devices found…` (in the **Send to** list) | Nothing with your code answered on this Wi-Fi. Compare the codes in the settings of both devices. A device still running a version from before there were codes isn't found either: update it. |
| `X not found. A VPN is on and may be hiding it…` | A VPN on this device sends home-network traffic into its tunnel. Turn it off, or exclude File Syncer in the VPN's split tunnelling settings. |
| `Waiting for an answer on X…` | X is set to "Ask me first" and is showing its question. |
| `Declined on X` / `No answer from X` | Someone tapped Decline there, or nobody answered within a minute. Nothing was sent. |
| `X is busy. Try again in a moment.` | X is receiving from another device right now. |
| `X can't save files` | The folder chosen on X can't be written to; open the app there to see why. |
| `Sent 3 of 5, stopped: connection lost` | The Wi-Fi dropped or X went away. Send again; Sync continues with what is missing. |
| `Sent 4, failed 1` | One file couldn't be read here or saved there; the others arrived. |
| `Text not sent` | The text didn't arrive. Open **Send text…** again: it is still in the box. |
| `Nothing to sync` / `Nothing to send` | Everything is already there, or no file was picked. |
| `Something went wrong. Try again.` | An error nobody planned for; the log on the Mac may say more. |
| `Text is too long to send` | A text can be up to 1 MB. Send it as a file instead. |
| `Other devices can't find this Mac…` | Allow File Syncer under System Settings › Privacy & Security › Local Network. |
| `Other devices can't find this phone. Check that Wi-Fi is on.` | The phone couldn't announce itself on the network. |
| `Can't save to this folder. Choose another one.` | The receiving folder can't be written to. |
| `Port 8765 is in use…` | Another program, or a second copy of File Syncer, holds the port. |

## Token and code

Two things decide which devices talk to each other:

- **The token** is a secret built into the app. Every copy of one build
  has it, and a device built with another token is refused. It lives in
  `protocol/lib/token.dart`, which is not in git. `tool/install_mac.sh`
  creates it on its first run, so install the Mac side before building the
  phone app. To change the token, delete that file, then rebuild and
  reinstall every device.
- **The code** is the six digits each person types. It keeps apart the
  people who use the same build: a device announces a tag made from token
  and code, shows only the devices with the same tag, and accepts only
  requests made with the same code. Neither the token nor the code is sent
  as it is.

A six-digit code is for telling people apart, not for keeping a determined
person out: someone who has your build and tries every code will find
yours. Give the build only to people you trust with that.

Devices that were set up before there were codes all take the same code
when they are updated, so they go on finding each other without a question.
A device that isn't updated yet is not found by the updated ones.

## Code

- `protocol/`: what all devices agree on (addresses, names of fields,
  device names and ids).
- `receiver/`: the receiving side, a plain Dart library.
- `app/`: the one Flutter app for Android and macOS. `lib/main.dart` starts
  `desktop_main.dart` or `phone_main.dart`; a little Swift (menu bar, pop-ups,
  notifications, file chooser) and Kotlin (file picker, device name, the
  service and notifications for receiving in the background) sit under
  `macos/` and `android/`.
- `tool/`: the Mac install script and the token maker.
- `docs/superpowers/`: the designs and plans this was built from.
