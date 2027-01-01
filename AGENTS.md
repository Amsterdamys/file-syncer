# File Syncer: start here

This page is for anyone, person or agent, who starts working on this
project. Read it before touching anything. It holds the rules, and it says
where everything else that was learned is written down.

## What this is

File Syncer sends files and text between one person's own devices over
Wi-Fi, with no internet and no account. (The one thing the app uses the
internet for is to look for a newer version of itself.) Today: an Android phone app, a Mac
app and a Windows app, built from one Flutter project. The Windows app was
built and tried on one laptop on 2026-12-02, and the owner received a text
and a photo on it that day: `docs/open-items.md` says where it stands.
The owner uses it daily; it is installed on their real phone and Mac.
An iPhone and iPad app was added to the same project on 2026-12-02. It is
on the owner's iPad since that day, installed with a free Apple ID, which
lasts seven days at a time (`docs/open-items.md` says until when); most
of it was seen only in Apple's simulator.

Since 2026-12-02 the three apps are also published for anybody to
download, on the repository's GitHub Releases page. What you change now
reaches strangers with the next release: `docs/releasing.md`.

`README.md` is written for people who want to use the app. This page and
`docs/` are for people who change it.

## Where things are written down

| Read this | When you need |
|---|---|
| `docs/how-it-works.md` | The parts, the wire protocol, where each thing lives in the code, where the apps keep their data. |
| `docs/decisions.md` | What was decided and why, including the owner's own rules. Read before changing behaviour. |
| `docs/lessons.md` | What went wrong before and how it was solved: macOS, Android, Flutter, the network, the shell. Also the recipes for checking a build on real devices. |
| `docs/open-items.md` | What is not built, not verified, or known to be imperfect. Read before promising that something works. |
| `docs/releasing.md` | How a version is published, and the three keys that must never change or be lost. Read before building anything that is given to people. |
| `docs/stores.md` | Google Play and the App Store: what the code does for them, what the owner does by hand in each console, the texts for the listings, and what was found about a coffee button. Nothing is in a store yet. |
| `PRODUCT.md` | Who the app is for, what sets it apart, the words it uses, and what is not decided. Read before changing a screen or a text. |
| [Designs](designs/README.md) | The look since 2026-12-25 (line icons, a list of devices; the colours are Iris, a violet, since 2026-12-27, after two days of the blue Cobalt: the page both were chosen from is `designs/cobalt/`), where the design before it (V03 Soft Colors, with the packages for Activity, auto-sync folders, the order of the devices, the check for duplicates and the tutorial) is kept, and the pictures of the apps as they are. |
| [File Syncer video skill](.agents/skills/file-syncer-video/SKILL.md) | Use `$file-syncer-video` when reviewing, changing, translating or exporting the animated tutorial. It covers the approved direction, source files, render commands and playback checks. |
| `docs/superpowers/` | The original designs and plans. History: later decisions in `docs/decisions.md` win over them. |

## Layout

- `protocol/`: pure Dart. What every device must agree on: port, addresses,
  field names, device ids and names, the key and what is made from it
  (`circle.dart`), the circle's certificate (`certificate.dart`), adding
  a device with SPAKE2 (`join.dart`, `spake2.dart`), the TLS sockets, and
  what a shared link is locked with (`link.dart`, `seal.dart`,
  `x25519.dart`). `lib/token.dart` is generated and not in git.
- `receiver/`: pure Dart. The receiving side: the HTTP server, saving files,
  asking, time limits. Also the server of a shared link
  (`link_server.dart`), which only gives.
- `app/`: the one Flutter app for Android, macOS and Windows.
  `lib/main.dart` starts `desktop_main.dart` (Mac, Windows) or
  `phone_main.dart`. Native parts: Swift under `app/macos/Runner/`, Kotlin
  under `app/android/app/src/main/kotlin/dev/screensync/screensync/`, C++
  under `app/windows/runner/`, Swift again under `app/ios/Runner/`
  (`iosMain` in `phone_main.dart` starts the phone's app there).
  `app/macos/Share/` is File Syncer in the Mac's Share menu, a program of
  its own inside the app.
  Auto-sync folders are the `sync_*.dart` files of `app/lib/src/`
  (engine, pages, what is done after files arrive):
  `docs/how-it-works.md`, "Auto-sync folders".
  Activity, the history of what was sent and received, is the
  `activity*.dart` files there (the records and their writing, its
  pages, and sending again from a record):
  `docs/how-it-works.md`, "Activity".
  Sharing by link, with somebody who has only a browser, is the `link_*`
  files there and the page in `app/assets/link/`; **Recent files** (on
  computers only) is the
  `recent_*` files, with `view_page.dart` (one file in full size) and
  `system_pictures.dart` (the small pictures the system makes).
  The Android app has no access to all files: what it cannot open by a
  path it reads through `content_file.dart` and Kotlin's `Documents.kt`
  (`docs/how-it-works.md`, "An Android phone's files").
  `app/third_party/` holds our own copies of other people's packages,
  each with what was changed and why (`app/third_party/README.md`).
- `tool/`: `install_mac.sh` and `install_windows.ps1` (build and install
  the app on that system), `allow_mac.sh` (lets macOS open a downloaded
  app: takes its quarantine mark away; `make allow` from the
  repository's `Makefile` runs it for the app in Applications), `package_android.sh`, `package_mac.sh` and
  `package_windows.ps1` with `windows/installer.iss` (build the files that
  are published, into `dist/`), `package_play.sh` (the Android app as
  Google Play takes it, which does not update itself: `docs/stores.md`), `make_update_file.sh` (signs the small
  file that tells the installed apps of the new version; the Dart behind
  it is `app/tool/update_file.dart`), `whats_new.json` (what is new in
  each version, in a few lines, for that file), `release_key_check.sh` (refuses
  another key than the published one), `make_token.sh` (create the token
  once),
  `check_link_page.mjs` (uses the page of a shared link in a real Chrome
  as a person would; `app/tool/link_page.dart` shares files from a
  terminal for it), `make_link_cipher.sh` (that page's cipher, out of two
  audited packages),
  `make_icons.sh` (every icon file from the approved drawings),
  `make_ico.py` (the Windows icon file), `make_ios_icon.sh` (the iPhone
  and iPad icon), `ios_drive/` (taps and types in the iOS simulator, to
  check the Swift part by running the app), `wireless_debug_tile/` (a
  small Android app of its own, not part of File Syncer: a quick
  settings tile that switches the phone's wireless debugging, so that
  builds go onto a phone without a cable).
- `designs/screenshots/` holds pictures of the apps as they are, with a
  page that says what each shows and how it was taken. The scripts that
  paint them are `app/test_pictures/` (`stage.dart` says how; they are not
  part of `flutter test`).
  `designs/redesign/assets/` holds the three drawings every icon is made
  from. `designs/cobalt/` is the page the look of 2026-12-25 was
  chosen from (line icons, a list of devices, and the colours: Cobalt
  that day, Iris since 2026-12-27). The
  design before it (V03 Soft Colors, 14 and 15 December 2026), which
  everything else still follows,
  is too large for git: [the designs' page](designs/README.md) says
  where it is. The designs before it were removed on 2026-12-24; the
  one of 11 December is in the history.
- [`designs/video/`](designs/video/README.md) holds the editable tutorial,
  Full HD masters and offline player. [`app/assets/tutorial/`](app/assets/tutorial/manifest.json)
  holds the smaller playback copies. When changing a demonstrated flow, flag
  any affected steps in the handoff. Check the target app revision before
  updating the film. Packaging and native playback are separate tasks.

The app was first called "Screenshot Sync". Package names, bundle ids and
file names still say `screensync`. That is on purpose: see rule 4.

## Commands

```sh
tool/make_token.sh                      # once: writes protocol/lib/token.dart
(cd protocol && dart test)
(cd receiver && dart test)
(cd app && flutter test)
(cd app && flutter analyze)             # must be clean; also `dart analyze` in protocol/ and receiver/
node tool/check_link_page.mjs           # after a change to the page of a shared link or its server
tool/install_mac.sh                     # build + install the Mac app into /Applications
make allow                              # a downloaded Mac app that macOS will not open: allow it
# on Windows: powershell -ExecutionPolicy Bypass -File tool\install_windows.ps1
(cd app && flutter build apk --release) # then: adb install -r build/app/outputs/flutter-apk/app-release.apk
tool/package_android.sh; tool/package_mac.sh   # the files that are published: docs/releasing.md
tool/package_play.sh                    # the Android app as Google Play takes it (no updater): docs/stores.md
(cd app && flutter build ios --simulator --debug)   # iPhone and iPad: then the simulator recipe in docs/lessons.md
```

All three test suites pass and all three analyzers are clean at every
commit. Keep it so. As of 2026-12-28: protocol 207 tests, receiver 335,
app 4984. They are judged on the Mac: several use Mac paths and tools.

## Rules

Each of these exists because breaking it cost something once, or would cost
the owner data.

1. **The token, the key and the six digits are secrets.**
   `protocol/lib/token.dart` is git-ignored: never commit it, print it,
   log it or paste it. The same for any `Authorization` header, for the
   circle's key in a device's settings (`key` in `settings.json`, since
   2.0: who has it is one of that person's devices), and for the six
   digits of an open **Add another device** while it is open (and a version 1
   user's six-digit code). A script
   that needs the token reads it inside the script and prints only status
   codes. Since the first release this token is inside every published
   app, by the owner's choice; it still stays out of git and out of sight,
   and it must never be replaced or lost: since 2.0 it no longer decides
   who may talk, but a published app built with another one does not look
   for updates and does not know the devices of version 1
   (`docs/releasing.md`).
   The key that signs updates
   (`~/.config/file-syncer/update-signing.key` on the build Mac) is a
   secret of the same kind: never printed, copied into the repository or
   replaced. Who has it can make every installed app install anything.
2. **The repository is public.** Nothing personal goes into commits,
   documents or pictures: no real device names, serial numbers, network
   addresses, home folder paths, email addresses, keys, codes or digits.
   Screenshots use the sample names "MacBook Pro" and "Pixel 8", and
   made-up digits (`418 205`; version 1's sample code was `483 920`).
   A test or a document that needs a person in a device's name uses the
   made-up "Jordan's MacBook Pro", never a name near a real one.
3. **Update the phone only with `adb install -r`.** Never `flutter install`,
   never uninstall: both wipe the phone's name, id, key and settings, and
   it must be added again as a new device. The same for the iPad: install
   over the app (`docs/lessons.md`, "Put the app on a real iPhone or
   iPad"), never uninstall; there the received files would go as well.
4. **Identifiers are frozen.** Mac bundle id `dev.screensync.mac` (its Share
   extension `dev.screensync.mac.share`), Android
   id `dev.screensync.screensync`, iPhone and iPad bundle id
   `dev.screensync.ios`, service type `_screensync._tcp`, port `8765`,
   the package names. Changing one loses granted permissions or
   settings, or cuts installed devices off from each other.
5. **A change to what travels between devices breaks installed devices.**
   There is no version negotiation. Every device must then be updated
   together. Tell the owner before, and do not update one device alone.
6. **Do not touch the owner's live settings or files while testing.** Test
   the Mac app as a second copy with a temporary home folder, the phone
   app on the emulator and the iPhone and iPad app in the simulator
   (`docs/lessons.md` has the recipes). Put back
   anything you changed. Look in the owner's folders only for an exact file
   you need.
7. **Every text a user sees lives in `app/lib/src/l10n.dart`, in English,
   Russian and Serbian (Latin script).** No text in widgets or controllers.
   Russian and Serbian run up to twice as long: check that layouts hold.
   One kind of text cannot stand there: the few lines of what is new in
   a version, which the apps of the version *before* show. They are in
   `tool/whats_new.json`, in the same three languages
   (`docs/releasing.md`). The titles of the tutorial film's steps are the
   other exception: they come with the film
   (`app/assets/tutorial/manifest.json`).
8. **Received files are never hidden and never replaced.** No hidden
   folders for the user's files. A second file of the same name becomes
   `name (2).ext`.
9. **Test first.** Dart code gets a failing test before the code. Swift,
   Kotlin and C++ have no tests: they are checked by running the real app
   (for iOS, in the simulator with `tool/ios_drive`),
   and the report says what was seen and what was not.
10. **Say what was not checked.** A report lists what was observed on which
    device (emulator, real phone, real Mac) and what nobody has seen yet.
    Unverified things then go into `docs/open-items.md`.
11. **Work on `main`, in the repository's own folder, and nowhere
    else.** The owner's rule since 2027-01-01: no other branches and no
    worktrees, everything is in `main` (`docs/decisions.md` says what
    was folded into it that day). **Do not push unless the owner
    asks.** Commit messages say what
    changed for the user, in plain words. Commits use the GitHub "noreply"
    address set in this repository's git settings; check `git config
    user.email` before the first commit on a new computer, and never
    commit with a personal address.
12. **Deleting needs care.** Delete with plain commands on literal paths.
    If a safety check refuses a deletion, leave it and tell the owner.

## Things that bite first

The full list is in `docs/lessons.md`. These six cost the most time:

- **A VPN on a device hides the others.** "Not found" with everything
  running is most often a VPN sending home-network traffic into its tunnel.
- **A new Mac build makes macOS ask again** about the Documents folder (the
  signature changed). Until it is answered, saving waits.
- **An unanswered notification banner on the Mac counts as "no"** and is
  remembered. The window shows a hint; the fix is in System Settings.
- **An APK built on another computer cannot update an installed app**
  unless it is signed with the same key (`docs/releasing.md` says where
  the key is; without `app/android/key.properties` the build signs with
  that computer's own debug key). And another
  computer has no `token.dart`: copy it by hand, or its builds will not talk
  to the existing devices.
- **Devices of 1.x and 2.0 cannot talk at all** (2.0 is a hard cut). All
  of the owner's devices are updated together, and each is added again
  once (**Set up my first device** on one, **Add another device** for the
  others). A 2.0 device lists a 1.x device as "update File Syncer there"
  only when the 1.x one had the same code and the same token.
- **zsh does not split `$VAR` into words.** `$ADB $DEVICE shell …` fails.
  Use a shell function or `ANDROID_SERIAL`.

## Keeping this alive

When you learn something that the next person would otherwise have to find
out again, write it down in the same change:

- a decision and its reason → `docs/decisions.md`
- a trap and its way out → `docs/lessons.md`
- something left unbuilt, unverified or imperfect → `docs/open-items.md`
- a change in how the parts fit → `docs/how-it-works.md`
- a change a user sees → `README.md`, and `designs/` if a screen changed

Working notes made during a task (plans, progress ledgers under
`.superpowers/`) are not in git. What matters from them must end up in the
files above before the task is called done.
