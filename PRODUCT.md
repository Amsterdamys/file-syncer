# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

One Flutter project builds four apps: an Android phone app, an iPhone and
iPad app, a Mac app and a Windows app. The two computer apps are native
desktop windows, not web pages.

## Users

**Anyone with two devices** (owner's answer, 2026-12-24): an ordinary
person with a phone and a computer who wants to move photos and files
between them and has never seen the app. They have no technical
knowledge: the first start and every text must work without knowing what
a local network, a VPN or a firewall is.

They meet the app in a store (Google Play, the App Store) or on the
download page, install it on each device, and connect the devices once.
After that they use it in passing, in the middle of something else: a
screenshot to the computer, a document to the phone, a link from one to
the other.

## Product Purpose

File Syncer sends files and text between one person's own devices over
their home network, by Wi-Fi or by cable. It needs no internet, no
account and no cloud: the devices find each other on the same network
and talk directly.

It is being prepared for Google Play and the App Store (wanted since
2026-12-22). Until now it was published only as downloads on the
repository's Releases page.

## Positioning

The main promise, sending files between your own devices with no cloud,
is **not** unique: LocalSend and others make it too (owner's answer,
2026-12-24). File Syncer is told apart by particular things it does, not
by that promise.

The first of them is **auto-sync folders**: the user chooses folders,
and everything that lands in them goes to the chosen devices by itself
(a phone's screenshots or camera folder to the computer).

Others, each true of the app today:

- Only the user's own devices see each other. They share a key, what
  they send is encrypted, and nothing has to be confirmed each time.
- Every device sends and receives. The Mac receives from its menu bar
  with the window closed; the phone receives with the app closed and the
  screen off.
- The same app on Android, iPhone and iPad, Mac and Windows.
- To somebody without the app: share by link, opened in any browser on
  the same network.

## Operating Context

- All devices are on the same network: the same router, by Wi-Fi or by
  cable. A VPN on a device can hide the others from it.
- The devices are connected once: **Set up my first device** on one,
  then **Add another device** there and **Join my devices** on the
  other, with six digits.
- Received files go to a folder the user can see: the Documents folder
  on a computer at first, `Download/File Syncer` on an Android phone.
- Some phones stop apps in the background (seen on a HONOR, 2026-12-23).
  The user then has to change a setting of the phone once, or the app
  does not receive and auto-sync waits.
- When two devices do not see each other, the user opens **Check
  connection** on both.

## Capabilities and Constraints

**What it does today (version 2.7):** files, folders, text, photos and
videos from the system's picker (phone and tablet), **Recent files**
(computers only), to one device or to several, the devices in the user's
own order, auto-sync folders, **Activity** (the history of what was sent
and received, with sending again), sharing by link, **Check
connection**, logs to copy, updating itself from the download page.

**Rules that design work must keep** (from `AGENTS.md` and
`docs/decisions.md`):

- No internet, no account, no cloud. The one use of the internet is
  looking for a newer version.
- Every text a user sees exists in English, Russian and Serbian (Latin
  script). Russian and Serbian run up to twice as long as English, and
  layouts must hold them.
- Received files are never hidden and never replaced: a second file of
  the same name becomes `name (2).ext`.
- The Android app has no access to all files (since 2026-12-22). It
  reads what the user picks through Android's own chooser.
- The app has a security focus (owner's direction, 2026-12-06).
- The decisions in `docs/decisions.md` stand until the owner changes
  them.

**Words the app uses**, to be kept the same everywhere: Send to, Files,
Text, Media, Recent files, Review, Activity, Auto-sync folders, Share by
link, Check connection, Set up my first device, Add another device, Join
my devices.

**Systems:** Android 7 or newer, macOS 12 or newer, Windows 10 or 11
(64-bit), iOS and iPadOS 15 or newer.

**Money:** the app is free. There will be a **Buy Me a Coffee** button
(owner's answer, 2026-12-24; "at most a donate button", 2026-12-06). It
is not designed or built. No adverts and no paid features are planned.

**Not decided:**

- Where the Buy Me a Coffee button stands, and how it works on iPhone
  and iPad, where Apple has its own rules for taking money.
- Whether the Google Play version keeps updating itself, and the privacy
  policy: both are on hold.
- Whether auto-sync on Android stays without access to all files, if
  Android's folder service fails again as on 2026-12-24.

## Brand Commitments

- The name is **File Syncer**. (Package and bundle names still say
  `screensync`; that is on purpose and never shown to a user.)
- The icon and its drawings: `designs/redesign/assets/`.
- The approved look is **V03 Soft Colors** (14 and 15 December 2026),
  light and dark, with what the owner changed on 25 December 2026
  (every picture is a **line drawing** in one colour, Home's devices
  are a **list**, and the panels of transfers are quiet) and on
  27 December 2026: the colours are **Iris**, a violet without pink on
  plain greys (for the two days between they were Cobalt, a blue). `designs/README.md` says where
  both are kept.
- The tutorial film: `designs/video/`, with playback copies in
  `app/assets/tutorial/`.

## Evidence on Hand

- Pictures of every page of today's app, phone and Mac, light, in
  English: `designs/screenshots/` (38 pictures, painted with sample
  data on 2026-12-25 by `app/test_pictures/`).
- `README.md`: what the app does, written for users.
- `docs/open-items.md`: what is not built, not verified or imperfect,
  including small visual flaws seen while the pictures were made.
- Published versions: the repository's Releases page.

There is no store listing, no privacy policy, no user research, no
reviews or testimonials, and no usage numbers (the app reports nothing).
None of these may be made up.

## Product Principles

1. **It works with no explaining.** The main user knows nothing
   technical; a page that needs a word like "network" explained has
   failed them.
2. **The files are the user's.** Nothing received is hidden, replaced or
   sent anywhere but to their own devices.
3. **It works by itself once set up.** Receiving with the app closed and
   auto-sync folders are why somebody keeps it.
4. **Say what is happening and what was not done.** A device that does
   not answer or a folder that cannot be read is said in plain words,
   not shown as "all is well".
5. **Three languages are equal.** A layout that only fits English is not
   finished.
