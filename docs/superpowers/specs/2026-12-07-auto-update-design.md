# Updates from inside the app: design

Agreed with the owner on 2026-12-07, in conversation, and **built the
same day** (not published). This page is what was agreed, the builder's
calls, and the order of work, as written before the building; it is
left as it was. Where the building went another way (twenty hours
instead of twenty-four, the buttons' words, what the settings' button
does, who looks for updates at all, what Android really asks),
`docs/decisions.md` ("Public downloads") says so and wins; how it works
now is in `docs/how-it-works.md` ("Updates"), and what was seen of it
in `docs/open-items.md`.

## Why

The owner: "I don't want to ask users every time to download new app."
Today a user learns of a new version only by looking at GitHub, and
installs it by hand. Two devices must often both be updated (version
1.2.0's search by asking works only between two devices that have it).

## What the owner decided

- **The app checks by itself once a day** whether a newer version is
  published, and **at once when the user presses a button in the
  settings** ("automatically, yes, once a day, but if you just check it
  in the settings, then on the check").
- **A pop-up** asks whether to update, **Yes** or **No**. After **No**
  it comes back the next day ("once a day there is a pop-up").
- **Windows:** after **Yes** the user does nothing more: "it was just
  downloaded, installed … and everything would be working."
- **Android:** the same pop-up when the app is opened. After **Yes**
  the app downloads the file; Android's own question "Update this app?"
  cannot be taken away, and Android closes the app while it replaces it.
- **Settings:** "some button … like update to the latest so they can do
  it at any moment."
- **No internet, or the address does not answer: nothing happens,** "as
  if nothing was checked."
- **The app may contact GitHub once a day** for this (until now it
  contacted no server at all; the README says so and must change).
- **A new key file signs every update,** kept on the build Mac and not
  on GitHub ("Yes, let's do that"). It joins the two files that must
  never be lost (`docs/releasing.md`).
- **Mac:** the same pop-up, but **Yes** opens the download page: an
  update installed by the app would make macOS ask its permission
  questions again each time (no paid Apple account). **iPhone and iPad:**
  nothing, because nothing is published for them.

Told to the owner and not objected to: people who have 1.2.0 update by
hand one last time, to the first version that has this.

## How a newer version is recognised

Every release gets two more small files, under fixed names:

- `update.json`:

  ```json
  {
    "version": "1.3.0",
    "build": 4,
    "files": {
      "windows": {"name": "FileSyncer-windows-setup.exe", "bytes": 11256778, "sha256": "…"},
      "android": {"name": "FileSyncer-android.apk", "bytes": 53289473, "sha256": "…"},
      "macos": {"name": "FileSyncer-macos.dmg", "bytes": 22077141, "sha256": "…"}
    }
  }
  ```

- `update.json.sig`: the Ed25519 signature of exactly those bytes, in
  base64.

The app fetches both from
`https://github.com/Amsterdamys/file-syncer/releases/latest/download/`.
It accepts the file only when the signature fits the public key built
into the app. It offers an update only when `build` is higher than its
own: a lower number is never installed, so an old signed file cannot
push a device back. The big file is then fetched from
`…/releases/download/v<version>/<name>` (the release the signed file
names, so that a release published in between cannot mix in), and is
installed only when its size and SHA-256 are those of the signed file.

- **The number** says which is newer, **the hash** that the file is the
  published one, **the signature** that the small file is the owner's.
- **The private key** lies at `~/.config/file-syncer/update-signing.key`
  on the build Mac, beside the Android signing key. Never in git, never
  printed. The public key is in the app's code and may be in git.
- **The app's own version** is a constant in the Dart code
  (`version.dart`: `kAppVersion`, `kAppBuild`), and a test holds it
  equal to `app/pubspec.yaml`. No plugin is needed for it.

## What happens when

- **The automatic check:** at start, each time the app comes to the
  front (`SendController.cameToFront` shows where that is known), and on
  a computer also by a timer, because its app runs for days. It asks at
  most once in 24 hours, counted from the last check **that got an
  answer**. A check that got none (no internet, GitHub away, a bad
  signature, a file that makes no sense) leaves no trace and says
  nothing; the next occasion tries again, though not more often than
  once an hour.
- **A newer version found:** the pop-up. **No** closes it until the next
  check finds it again, a day later. On Windows the app opens its
  window for the pop-up when the window is closed, as it does for a
  question about incoming files (`WindowShell`, `_window.show()`).
- **Yes, on Windows:** download with a bar, check size and hash, start
  the installer detached with `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART
  /RELAUNCH=1`. The installer already asks the running copy to quit
  (`--quit`). It needs one new `[Run]` entry that starts the app again
  when `/RELAUNCH=1` was given (the existing one is `skipifsilent`).
- **Yes, on Android:** download with a bar, check, hand the file to
  Android through `PackageInstaller` from Kotlin, asking for no question
  where Android allows it (`setRequireUserAction`, Android 12 and
  newer; `UPDATE_PACKAGES_WITHOUT_USER_ACTION`). New in the manifest:
  `REQUEST_INSTALL_PACKAGES`. `BootReceiver` already starts the
  receiving again after `MY_PACKAGE_REPLACED`.
- **Yes, on a Mac:** the browser opens the page of the newest release.
- **The button in the settings:** checks at once, whatever the last
  check was. Newer: the update starts as after **Yes**. Nothing newer:
  "You have the latest version." No answer: one quiet line, "Can't
  check right now." (builder's call: a button that does nothing looks
  broken; the automatic check stays silent as the owner asked).
- **A switch in the settings** turns the automatic check off; the
  button still works. On by default.
- **A download that fails or does not fit** (connection lost, wrong
  size, wrong hash): nothing is installed, the pop-up says that it did
  not work, and the next day's check offers it again.

## Where it goes in the code

- `app/lib/src/version.dart`: the app's version and build.
- `app/lib/src/updater.dart` (plain Dart, everything handed in): the
  signed file (parse, verify), the rule "newer", the once-a-day rule,
  the download with its checks, and what to do with the file per system
  (`install`, handed in).
- `Settings`: `autoUpdate` (on), `updateCheckedAt` (when a check last
  got an answer).
- `AppController` or a controller of its own beside it: the state the
  screens draw (nothing, offered, downloading with progress, failed).
- The pop-up with the app's own `Panel` (`sheets.dart`); rows in the
  settings of the window (`window.dart`, group **General**) and of the
  phone (`phone_settings.dart`), made of `settings_parts.dart`.
- Every text in `l10n.dart`, in three languages; Russian and Serbian
  run long.
- Windows: `tool/windows/installer.iss` (the new `[Run]` entry).
- Android: Kotlin beside `MainActivity`, the manifest.
- `tool/`: a script that makes the key once (and prints only the public
  one), and one that writes and signs `update.json` from the three
  files in `dist/`; `docs/releasing.md` gets the steps and the third
  file that must never be lost.
- Signature: the package `cryptography` (plain Dart), for checking in
  the app and for signing in the tool. Check its API in the package's
  source before relying on memory.
- For trying it before anything is published: the address and the
  public key can be replaced when building (`--dart-define`), so that a
  test build looks at a server on the Mac and trusts a test key. The
  packaging scripts never set them.

## How it is checked

- **Tests first** (rule 9): the signed file and its refusals (wrong
  signature, lower or equal build, nonsense, too long), once a day, the
  silence without internet, the button's three answers, a download that
  breaks or does not fit, the right installer call per system, the
  settings, the pop-up and the rows in three languages.
- **Android, in the emulator:** a test build that looks at a server on
  the Mac (the emulator reaches the Mac's own address as `10.0.2.2`) and
  a second build with a higher number: pop-up, **Yes**, Android's
  question, the new version installed, settings kept, receiving again.
  Also **No**, and no server at all.
- **Windows, on the owner's laptop** (the owner signed in): the same
  with two test installers, then the real build put back. The laptop's
  clone gets the code as a git bundle while nothing is pushed.
- **Mac:** the pop-up and that **Yes** opens the page, as a second copy
  with a temporary home (`docs/lessons.md`).
- **What can only be seen later:** the first published version with the
  updater updating itself to the one after it.

## Not part of this

- An update without any question on Android before version 12, or on a
  Mac. The stores (Microsoft, Google, Apple), which update by
  themselves, were described to the owner and not asked for.
- Passing a new version from one of the owner's devices to another over
  the home network.
- Publishing: the version with the updater is published when the owner
  says so (rule 11).
