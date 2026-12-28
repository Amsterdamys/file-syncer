# Publishing a version

How the ready-made apps get to people, and what must never change once
people have them. First done on 2026-12-02 (1.0.0), again on 2026-12-04
(1.1.0), twice on 2026-12-07 (1.2.0, then 1.3.0, the first whose
apps update themselves), on 2026-12-09 (1.4.0) and on 2026-12-10
(1.5.0, the first with lines of what is new) and on 2026-12-13
(2.0.0: encryption, sending to several, the new design; every device
must be updated and added again), and once more that day (2.1.0, build
9: the tutorial inside the app, Check connection, the pull down to
search; nothing to add again) and a third time (2.1.1, build 10: one
name for joining, **Join my devices**). Then 2.9.0 (build 23) on
2026-12-26, the second that day. The latest: 2.10.0 (build 25) on
2026-12-27, the Iris colours, after the test version 2.9.9 (build 24) on
all five of the owner's devices.

## What is published

(Google Play and the App Store are another road, not taken yet:
`docs/stores.md`. The Android file for Google Play,
`dist/FileSyncer-play.aab` from `tool/package_play.sh`, is never put on
the Releases page: it does not update itself.)

A version is a release on the repository's GitHub Releases page with
six files:

| File | For | Made by | On |
|---|---|---|---|
| `FileSyncer-windows-setup.exe` | Windows 10 and 11, 64-bit | `tool\package_windows.ps1` | a Windows PC |
| `FileSyncer-macos.dmg` | macOS 12 or newer, both kinds of Mac | `tool/package_mac.sh` | a Mac |
| `FileSyncer-android.apk` | Android 7 or newer | `tool/package_android.sh` | a Mac |
| `SHA256SUMS.txt` | people checking the three | `shasum -a 256` | a Mac |
| `update.json`, `update.json.sig` | the installed apps: which version this is, its three files with their sizes and sums, what is new in it in a few lines, and the signature that says so | `tool/make_update_file.sh` | the build Mac, which has the key |

**The last two are how the installed apps learn of the version**
(`docs/how-it-works.md`, "Updates"). The releases up to 1.2.0 have
none, and their apps look for none; the first release that has them is
the first whose apps look for them. Without them in a release, no app
is told of it, and nothing says so.

**The iPhone and iPad app is not published.** iOS installs an app only
from the App Store, from TestFlight or from Xcode, each with Apple's
signature; a downloaded file cannot be installed by tapping it, as on
Android. Publishing it would need a paid Apple developer account and
Apple's review. Until then it is built from the code (`README.md`, "An
iPhone or iPad"). One lesser way exists and the owner declined it on
2026-12-02: an unsigned file for people who sign it themselves with a
sideloading tool on a computer, every seven days. Do not add such a file
to a release without asking again. Its bundle id `dev.screensync.ios` joins the identifiers that
must not change once a device has the app.

The file names carry no version on purpose: the README links to
`releases/latest/download/<name>`, and those links then give the newest
version for ever. The installed apps ask the same address for
`update.json`.

## What must never change

Each of these would cut the people who have the app off from the next
version. None of them is in git.

- **The built-in key,** `protocol/lib/token.dart`. Every published app
  carries it. Up to 1.5 it talked only to apps that carry the same one;
  since 2.0 who may talk is decided by each person's own key (the
  circle's), and the built-in one is left with two jobs: only an app
  with it looks for updates, and only with it does a 2.0 app know the
  user's devices that still have 1.x. It is the
  key the owner's own devices had before the first release. A copy is on
  the build Mac and on the Windows build laptop. `tool/release_key_mark.txt`
  holds a mark of it (the first twelve letters of its SHA-256, which say
  nothing about the key), and the three packaging scripts refuse to build
  with any other key (they do since 2026-12-07; before, the check passed
  whatever the key: `docs/decisions.md`, "Public downloads"). The app
  knows the same mark (`kPublishedMark` in `app/lib/src/version.dart`):
  only an app with this key looks for updates. **If the file is lost, no
  later version looks for updates, and up to 1.5 none could talk to the
  installed ones.**
- **The key that signs the Android app.** Android updates an installed
  app only with a file signed by the same key. It is the build Mac's
  debug key, as the owner chose, so that the phones that already had the
  app update in place. A copy of it lies at
  `~/.config/file-syncer/android-signing.keystore`, and
  `app/android/key.properties` points the build at it:

  ```properties
  storeFile=<the full path of that file>
  storePassword=android
  keyAlias=androiddebugkey
  keyPassword=android
  ```

  Those are the values every Android debug key has; the key file itself
  is the secret. `tool/package_android.sh` refuses to build without
  `key.properties`. **If the key file is lost, everybody must uninstall
  the app once and set their phone up again.**
- **The key that signs updates,**
  `~/.config/file-syncer/update-signing.key` on the build Mac, made on
  2026-12-07 with `dart run tool/update_file.dart key` (in `app/`). Its
  public half is built into every app from the first version with the
  updater on (`kUpdateKey` in `app/lib/src/update_info.dart`), and an
  app installs only what is signed with it. `tool/make_update_file.sh`
  writes nothing with any other key, and the tool never makes a second
  key over the first. **If the file is lost, the installed apps can
  never be told of a later version:** everybody updates by hand once, to
  a version that trusts a new key. **If somebody else gets it,** and can
  also change what the apps download, they can make every app install
  what they like: it is never printed, never copied into the repository
  and never sent anywhere.
- **The identifiers** of rule 4 in `AGENTS.md`, and the installer's
  `AppId` in `tool/windows/installer.iss`: by it Windows knows that a
  later version is the same program.

The owner keeps a copy of the three key files somewhere safe.

## Steps

1. Set the version in `app/pubspec.yaml` (`version: 1.2.3+4`) and the
   same two values in `app/lib/src/version.dart` (a test holds them
   equal). The number after the `+` must grow with every release:
   Android installs a file only over one with a smaller number, and an
   installed app takes a version for newer only when that number is
   higher than its own.

   **Write what is new** in the version into `tool/whats_new.json`,
   under its number: at most five lines of at most 120 signs, in each
   language of the app (`en`, `ru`, `sr`). The installed apps show them
   in the question "Update File Syncer?" (the apps from 1.5.0 on). Say
   what a user gets, the most important first, as
   the README says it; no full stop at the end. **Show the lines to the
   owner before publishing** (their rule of 2026-12-09). A test fails
   while the version in the pubspec has no lines.
2. Run the three test suites and the analyzers (`AGENTS.md`). Commit.
3. On the Mac:

   ```sh
   tool/package_android.sh
   tool/package_mac.sh
   ```

4. On a Windows PC with the same commit, Flutter, Visual Studio's C++
   build tools and [Inno Setup 6](https://jrsoftware.org/isinfo.php):

   ```powershell
   powershell -ExecutionPolicy Bypass -File tool\package_windows.ps1
   ```

   Bring `dist\FileSyncer-windows-setup.exe` to the Mac's `dist/`.
5. On the Mac, in `dist/`:

   ```sh
   shasum -a 256 FileSyncer-android.apk FileSyncer-macos.dmg \
     FileSyncer-windows-setup.exe > SHA256SUMS.txt
   ```

6. On the Mac: `tool/make_update_file.sh`. It writes
   `dist/update.json` and `dist/update.json.sig` from the three files,
   the version in the pubspec and that version's lines in
   `tool/whats_new.json`, and prints the lines as the apps will show
   them. Look into `update.json`: the version, the lines, and the three
   sums are those of `SHA256SUMS.txt`. A file changed
   after this step makes every app refuse the update: run it again.
7. Check the three files before anybody gets them (done so for 1.1.0):

   - **Android:** `apksigner verify --print-certs` names the same
     certificate as for the file of the version before, and `aapt2 dump
     badging` the new version with a higher `versionCode`
     (`docs/lessons.md` says what the two tools need). Without Java
     `apksigner` names nothing, and nothing equals nothing: see that each
     digest has its 64 signs (2026-12-19). Then install the
     file in the emulator, type the sample code, and send and receive
     once (`docs/lessons.md`, "Try the phone app without the real
     phone"; for 1.2.0 against a device that announces nothing, which
     also shows the search by asking).
   - **Mac:** `hdiutil verify`; with the image attached, the app's
     `Info.plist` has the version, `lipo -archs` names both kinds of
     Mac, and `codesign --verify --deep --strict` passes.
   - **Windows:** run the installer without its windows inside the
     signed-in session, over an installed copy (`docs/lessons.md`, "An
     installer started over SSH cannot ask the app to quit"), then look
     at the app's window.
   - **Updating.** What is published now installs itself. Keep one of
     the owner's devices on the version before (or on the test version,
     below) until the release is out, and watch it find the release,
     fetch it and install it: done so for 1.3.0 on the laptop, minutes
     after publishing, and for 1.4.0 and 1.5.0 with the published
     version before in the Android emulator (`docs/lessons.md`, "Watch
     a real update on Android without a phone"). If the updater's own
     code was changed,
     try it before publishing too (`docs/lessons.md`, "Try the updater
     without publishing").

8. Push the commit and a tag `v1.2.3` on it, then make the release,
   signed in to `gh` as the repository's owner (a computer can hold
   several GitHub sign-ins; `gh api user -q .login` says which one is
   in use). The tag must be `v` and the version, exactly: the apps
   fetch their file from `releases/download/v1.2.3/`.

   ```sh
   gh release create v1.2.3 dist/FileSyncer-windows-setup.exe \
     dist/FileSyncer-macos.dmg dist/FileSyncer-android.apk \
     dist/SHA256SUMS.txt dist/update.json dist/update.json.sig \
     --verify-tag --title "File Syncer 1.2.3" --notes-file <notes>
   ```

   The notes say what is new, in the words of the README, and what a
   device with the version before does with a new one. They are the only
   list of changes there is.

9. Check that the README's three links download the new files and that
   their checksums are the ones in `SHA256SUMS.txt`, and that
   `releases/latest/download/update.json` is the file from `dist/`. Then
   open an installed app of the version before: it should offer the new
   one (**Check for updates** in its settings asks at once). From
   this moment every installed app does: one from 1.5.0 on within about
   two hours of running, an older one within a day. In the first
   minutes the answer can still be the version before: ask again
   (`docs/lessons.md`, "Right after publishing, "latest" can still be
   the version before"). The app's own
   code can be asked from the Mac as well: a throwaway script in
   `app/tool/` that calls `UpdateSource().latest()` and, for each file,
   `download(...)` says what an installed app would get (it takes a
   file only with the signed size and sum). Delete the script
   afterwards.

A release marked as a pre-release, or a draft, is not "latest": no app
is told of it.

A change to what travels between devices (rule 5) now reaches strangers:
say in the release notes that all devices must be updated together.

## A test version on the owner's devices

The owner tries a version on their own devices before it is published
(`docs/decisions.md`, "Public downloads"). Since the apps update
themselves, the test version is numbered **below** the coming release,
so that the release, once published, is newer to it and these devices
are the first to update themselves from GitHub. Done so on 2026-12-07
for 1.3.0 (test version 1.2.9, build 3; the release was 1.3.0+4) and
for 1.4.0 (test version 1.3.9, build 4, on the two phones only: that
version changed nothing on the other systems; the release was 1.4.0+5).
For 1.5.0 the test version was 1.4.9, build 5, on the laptop, the Mac
and one phone: the same number as the published 1.4.0, which is
allowed (a file installs over one with the same number), and below the
release's 6. It was built twice under that number, the second time with
more code; that is allowed too. For 1.6.0 the test version is 1.5.9,
build 6 (the same number as the published 1.5.0), on the two phones,
the Mac and the laptop since 2026-12-10; the release must be 1.6.0+7 or
higher. No 1.6.0 came: it all went out as 2.0.0, build 8, after the
test version 1.9.9, build 7 (2026-12-12, on the Mac, the HONOR and the
laptop).

Nothing is changed in the code or the pubspec for it; the version is
given to the build:

```sh
more=(--build-name=1.2.9 --build-number=3 --dart-define=FS_VERSION=1.2.9)
tool/release_key_check.sh                              # and app/android/key.properties must be there
(cd app && flutter build apk --release "${more[@]}")   # then adb install -r on each phone
(cd app && flutter build macos --release "${more[@]}") # then what tool/install_mac.sh does after its build
# on the laptop: tool\package_windows.ps1 -TryArgs "<the same arguments>", then dist\try\...setup.exe
```

The arguments are a list, not one string: zsh does not split `$more`
into words, and Flutter then takes all three as the build name and
keeps its digits and dots (2026-12-10: a Mac app of version
"1.5.961.5.9", and a phone file whose version was the whole string;
neither was installed). Read the version back before installing:
`aapt2 dump badging <file> | head -1` for the phone file,
`/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString'
"<app>/Contents/Info.plist"` for the Mac app (`defaults read` may hand
back what it read of that path before).

- **Not while something is open there.** Installing ends the app, and with
  it a transfer and a link that is shared (2026-12-19: the owner's own
  link on the HONOR was cut off so). The install has to depend on the
  answer, not only print it. A phone: `curl http://<phone>:8766/` answers
  while a link is open, and its notification says "Files are shared by
  link". A computer: the app listens on another port than 8765 then, and
  has connections while it sends or receives.
- On Android a file installs over the app (`adb install -r`) when its
  build number is the same as the installed one's or higher, not when
  it is lower. And **the release's number must be higher than the
  test's**, or the test version never takes the release for newer.
- These are builds with the real keys and the real address: unlike a
  try-out build they may stay on the devices. They are not published.
- Until the release is out, **Check for updates** finds nothing
  newer on them. (Before 1.3.0 was out it said "Can't check right
  now": GitHub had no `update.json` yet.)
- **On the laptop the release check installs the release over the test
  version.** Keep the test installer aside and put the test version
  back after the check, or the laptop no longer finds the release by
  itself (`docs/lessons.md`, "The laptop's test version and the release
  check get in each other's way").

## What the people who download see

None of the three files is signed with a paid developer certificate, so
each system warns once. The README says what to click.

- **Windows:** "Windows protected your PC" (SmartScreen) for the
  installer. The installer needs no administrator rights, installs into
  `%LOCALAPPDATA%\Programs\File Syncer` (where `tool\install_windows.ps1`
  also puts it), asks a running copy to quit as its own Quit does, and
  brings the three C++ runtime files along.
- **Mac:** macOS refuses to open the app until it is allowed under System
  Settings → Privacy & Security → Open Anyway. To be rid of that the app
  must be signed with an Apple Developer ID and checked by Apple
  ("notarised"); that needs a paid Apple developer account.
- **Android:** "install unknown apps" for the browser or the file app,
  and a warning from Play Protect.

Later versions come to them by themselves (README, "Updating"): on
Windows with one click, on Android with Android's own question (the
first time also "install unknown apps" for File Syncer itself), on a Mac
as a pop-up that opens the download page.

## Not there yet

- **No automatic builds on GitHub.** A workflow that builds the three
  files on every version tag would need the built-in key and the Android
  signing key stored with GitHub. Not asked of the owner yet. The key
  that signs updates stays on the Mac in any case: the owner decided so
  on 2026-12-07.
- What was and was not seen of the published files is in
  `docs/open-items.md`, "The downloads".
