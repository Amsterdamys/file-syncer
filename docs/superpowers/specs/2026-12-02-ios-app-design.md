# File Syncer for iPhone and iPad: the first version

Design, 2026-12-02. The owner asked for the app on their iPad, then said to
build it "for iOS, iPad and iPhone, probably the same one". The first
version below was put to the owner the same day and they said to build.
Everything marked "builder's call" was decided by the builder and can be
overruled.

## What the owner wants, and why

File Syncer on the owner's iPad, so that files and texts go between it and
the Mac, the phones and the Windows laptop as they go between those today:
same Wi-Fi, same six-digit code, no account. One app serves iPhone and
iPad: Apple builds them from one project and installs the same app on
both.

## Goals

- The phone's screens (the design of 2026-12-01): first start with the
  code, **Send to**, **Send file**, **Send text**, the status, the
  settings. English, Russian, Serbian; light and dark; upright and
  sideways; an iPad's wide screen.
- From the iPad: choose a device, send files from the Files app, send
  photos and videos from the photo library, send text.
- To the iPad: files are saved where the Files app shows them; with **Ask
  me first** a question is asked; a received text is shown with **Copy**,
  **Save as file** and **Close**.
- The other devices find it and it finds them, by the same code rule.
- Nothing changes in what travels between devices: the installed Mac,
  phones and laptop keep working unchanged.

## What iOS sets, whatever we want

- **The app receives only while it is on the screen.** iOS stops an app a
  few seconds after it leaves the screen; there is no service that keeps
  it listening, as on Android.
- **Received files live in the app's own folder.** It is shown in the
  Files app as "On My iPad › File Syncer". The folder's real path changes
  between installs, so it is asked for at every start and never stored.
- **The first start asks "find devices on your local network?"** Without a
  yes, nothing is found and nothing can be sent or received.
- **Installing needs Apple's signature.** From this Mac onto the owner's
  own device, with the owner's Apple ID in Xcode: with a free Apple ID the
  app stops opening after 7 days, with a paid developer account after a
  year. It cannot be put on the GitHub downloads page: iOS installs only
  from the App Store, TestFlight or Xcode.
- **The device's own name is not given to apps** (since iOS 16): the app
  starts as "iPad" or "iPhone" and the user renames it in the settings.

## Not in this version

- Receiving while the app is closed or in the background (not possible as
  the app is built; see above).
- Choosing another folder for received files.
- Saving received photos straight into the Photos library.
- "Share → File Syncer" from other apps.
- Notifications (there is nothing to notify about while the app is on the
  screen, and off the screen it does not run).
- The App Store, TestFlight, a download for other people.

## Approaches

1. **The same Flutter app, with an iOS part (chosen).** `app/ios/` is
   added to the project; the phone's Dart screens and logic are used as
   they are; Swift does what Kotlin does on Android (pickers, the device's
   name). Cost: iOS differs from Android in a handful of places (below),
   each of which needs its own code and its own test.
2. A separate native Swift app speaking the same protocol. Every screen,
   text and rule would exist twice and drift apart. No.
3. Run the Android build some other way: there is none on iOS.

## How it is built

- **Start:** `main.dart` starts `iosMain()` (new `ios_main.dart`) on iOS.
  It builds the same `AppController`, `SendController` and `PhoneApp` as
  the phone, with an `IosShell` and a settings store for iOS.
- **`IosShell` (new, `ios_shell.dart`)** implements `Shell` over the
  channel `screensync/phone`, answered by Swift in
  `app/ios/Runner/Phone.swift`:
  - `model` → "iPad" or "iPhone"; `deviceName` → the system's name for it.
  - `pickFiles` with `from: photos | files` → the paths of copies made for
    sending (`temporary`, deleted after the send). Photos come from the
    system's photo picker, which needs no permission; files from the
    system's document picker, which hands over copies.
  - `hold` → asks iOS for its short extra time when the app leaves the
    screen during a transfer.
  - `openFolder` → opens the Files app at the app's folder.
  - Questions and received texts are the same in-app sheets as on the
    phone (`InApp`). No notifications, no background, no folder chooser.
- **Send file** on iOS first shows a sheet with two rows, **Photos and
  videos** and **Files** (builder's call: the document picker alone does
  not show the photo library, and photos are what a phone or tablet
  sends most). While the picked photos are copied out of the library, a
  sheet says so.
- **Settings store:** on iOS the folder is always the app's Documents
  folder of this start, and "receive in the background" is always off, so
  the existing rule "off the screen means not receiving" applies as it is.
- **Words:** the sentences that say "this phone" say "this iPad" or "this
  iPhone"; the "can't be found" hint names Settings › Privacy & Security ›
  Local Network. The settings show **Saved to: Files › File Syncer**,
  which opens that folder on a tap, and no background switch.
- **Wide screens:** the home page and the settings keep a readable width
  in the middle of an iPad's screen.
- **Identifier (frozen from now on):** bundle id `dev.screensync.ios`
  (builder's call). The signing team is not in git: it is read from an
  untracked file, like the Android key.
- **Plugins** build through Swift Package Manager; CocoaPods is not
  needed. The token is the same one as in every other build.

## How it is checked

- Dart parts: tests first, as everywhere (rule 9).
- Swift: by running the app in the simulated iPad and iPhone on this Mac,
  with the sample code, against a played sender and a played receiver
  (`docs/lessons.md`), driven by a throwaway UI test outside the project.
  The owner's Mac app must be stopped for those minutes: the simulator
  shares the Mac's port 8765.
- **What only a real device can show:** the local-network question and
  what happens after a "no"; real Wi-Fi between the iPad and the other
  devices; leaving the app during a transfer; a large video from the
  library; installing with the owner's Apple ID. These go into
  `docs/open-items.md` until seen.

## Left to the builder

The exact wording in three languages, the icon and launch screen made from
the existing artwork, the width limits on an iPad, the lowest iOS version
(as low as the tools and the pickers allow).
