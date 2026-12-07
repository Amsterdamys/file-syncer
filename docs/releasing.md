# Publishing a version

How the ready-made apps get to people, and what must never change once
people have them. First done on 2026-12-02 (1.0.0), again on 2026-12-04
(1.1.0) and on 2026-12-07 (1.2.0).

## What is published

A version is a release on the repository's GitHub Releases page with
four files:

| File | For | Made by | On |
|---|---|---|---|
| `FileSyncer-windows-setup.exe` | Windows 10 and 11, 64-bit | `tool\package_windows.ps1` | a Windows PC |
| `FileSyncer-macos.dmg` | macOS 12 or newer, both kinds of Mac | `tool/package_mac.sh` | a Mac |
| `FileSyncer-android.apk` | Android 7 or newer | `tool/package_android.sh` | a Mac |
| `SHA256SUMS.txt` | checking the three | `shasum -a 256` | a Mac |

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
version for ever.

## What must never change

Each of these would cut the people who have the app off from the next
version. None of them is in git.

- **The built-in key,** `protocol/lib/token.dart`. Every published app
  carries it and talks only to apps that carry the same one. It is the
  key the owner's own devices had before the first release. A copy is on
  the build Mac and on the Windows build laptop. `tool/release_key_mark.txt`
  holds a mark of it (the first twelve letters of its SHA-256, which say
  nothing about the key), and the three packaging scripts refuse to build
  with any other key. **If the file is lost, no later version can talk to
  the installed ones.**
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
- **The identifiers** of rule 4 in `AGENTS.md`, and the installer's
  `AppId` in `tool/windows/installer.iss`: by it Windows knows that a
  later version is the same program.

The owner keeps a copy of the two key files somewhere safe.

## Steps

1. Set the version in `app/pubspec.yaml` (`version: 1.2.3+4`). The number
   after the `+` must grow with every release: Android installs a file
   only over one with a smaller number.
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

6. Check the three files before anybody gets them (done so for 1.1.0):

   - **Android:** `apksigner verify --print-certs` names the same
     certificate as for the file of the version before, and `aapt2 dump
     badging` the new version with a higher `versionCode`
     (`docs/lessons.md` says what the two tools need). Then install the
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

7. Push the commit and a tag `v1.2.3` on it, then make the release,
   signed in to `gh` as the repository's owner (a computer can hold
   several GitHub sign-ins; `gh api user -q .login` says which one is
   in use):

   ```sh
   gh release create v1.2.3 dist/FileSyncer-windows-setup.exe \
     dist/FileSyncer-macos.dmg dist/FileSyncer-android.apk \
     dist/SHA256SUMS.txt --verify-tag --title "File Syncer 1.2.3" \
     --notes-file <notes>
   ```

   The notes say what is new, in the words of the README, and what a
   device with the version before does with a new one. They are the only
   list of changes there is.

8. Check that the README's three links download the new files and that
   their checksums are the ones in `SHA256SUMS.txt`.

A change to what travels between devices (rule 5) now reaches strangers:
say in the release notes that all devices must be updated together.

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

## Not there yet

- **No automatic builds on GitHub.** A workflow that builds the three
  files on every version tag would need the built-in key and the Android
  signing key stored with GitHub. Not asked of the owner yet.
- What was and was not seen of the published files is in
  `docs/open-items.md`, "The downloads".
