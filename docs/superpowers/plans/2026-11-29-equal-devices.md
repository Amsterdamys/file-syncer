# Equal Devices Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every device running File Syncer (today the Android phone and the Mac) has a name, can send any files or a piece of text to any other device and receive from it, and the phone's Sync remembers separately for each device.

**Architecture:** `app/` becomes the one Flutter project for Android and macOS; `mac/` is folded into it and deleted. `receiver/` stays a pure Dart library and learns who is asking, what kind of request it is, which device it is meant for, "busy", and names that don't replace. Each device makes its own id, announces it as the Bonjour instance name with its display name in a TXT attribute, and every answer carries the answering device's id, so a sender only uploads to the device it chose. Finding a device (`browse`) and announcing (`Announcer`) sit behind two small seams, apart from the send, ask and Sync logic.

**Tech Stack:** Dart 3.13.5, Flutter 3.47.6 (Android and macOS, Swift packages for macOS plugins, no CocoaPods), `dart:io` HTTP, `bonsoir` 7.1.6 for Bonjour, `/usr/bin/dns-sd` for announcing on the Mac, Swift/AppKit in the macOS runner, Kotlin in the Android activity.

**Spec:** `docs/superpowers/specs/2026-11-29-computers-files-text-design.md` (extends `2026-11-28-mac-app-design.md` and `2026-11-20-screenshot-sync-design.md`)

## Global Constraints

- Branch `first-version`. Every commit message ends with `Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>`. No push, no merge.
- Identities stay: Android `dev.screensync.screensync`, Mac bundle id `dev.screensync.mac`, Mac settings file `~/Library/Application Support/dev.screensync.mac/settings.json`, log `~/Library/Logs/screensync.log`, app name `File Syncer`.
- The token stays in the gitignored `protocol/lib/token.dart`. Never print or log it or any request header.
- No new Flutter plugins. `app/` depends on exactly: `flutter`, `bonsoir`, `path_provider`, `permission_handler`, `wakelock_plus`, `screensync_protocol`, `screensync_receiver`. File picking, the clipboard on the Mac and the device name go through the app's own channels (`screensync/shell` on macOS, `screensync/phone` on Android). The Android `file_picker` plugin copies every picked file into the app's cache, which the spec rules out for large files.
- Protocol values exist only in `protocol/lib/protocol.dart`. Port `8765` and service type `_screensync._tcp` stay. The Bonjour instance name is the device id.
- Plugins are called only where they exist: `permission_handler` and `wakelock_plus` on Android only; `path_provider` on Android only (the Mac uses `$HOME` paths as today).
- No hidden directories for received files. Temporary files are `<name>.screensync.part` in the destination folder.
- Device id: 16 lowercase hex characters from `Random.secure()`. Device name: at most 30 characters, whitespace runs collapsed, never empty.
- Timings (unchanged unless listed): search for devices 3 s; first answer 5 s (3 s each with two addresses); ask wait 60 s, checking every 1 s; receiver drops an unchecked request after 5 s and a silent one after 10 s. **New:** a sender gives up on a file when a chunk can't be handed to the network for 10 s; after the last chunk the answer must come within `10 s + 1 s per 50 kB of min(size, 4 MB)`.
- Exact copy, sending (`X` is the receiver's name):
  `Choose a device first` · `Looking for X…` · `Waiting for an answer on X…` · `Sending 2 of 5…` · `Sending text…` · `Sent 5` · `Sent 4, failed 1` · `Text sent` · `Text not sent` · `Sent 2 of 5, stopped: connection lost` · `Nothing to sync` · `Declined on X` · `No answer from X` · `X can't save files` · `X is busy. Try again in a moment.` ·
  `X not found. Make sure both devices are on the same Wi-Fi, and that File Syncer is open there.` ·
  `X not found. A VPN is on and may be hiding it. Turn it off, or exclude this app in the VPN's settings.` ·
  empty list: `No devices found. Make sure both devices are on the same Wi-Fi, and that File Syncer is open on the other one.`
- Exact copy, receiving (`S` is the sender's name): question `S wants to send 3 files (4.2 MB)` / `S wants to send 1 file (0.4 MB)` / `S wants to send a text`, buttons `Decline`, `Save`. Notification title `3 files received from S` / `File received from S` / `Text received from S`; body: `in <folder's last path part>` / the file name / the text's first line, cut to 80 characters. Status `Ready. Last received: 3 files from S, today 14:09` / `…: 1 file from S, …` / `…: a text from S, …`.
- Exact copy, labels: `Send to`, `Send files…`, `Send text…`, `This device's name`, `Save to`, `Change…`, `Show in Finder`, `When files arrive`, `Save automatically`, `Ask me first`, `After files are saved`, `Just notify me`, `Show them in Finder`, `Start at login`, `Screenshots folder`, `4 not synced`, `Sync`. Text box: title `Send text`, buttons `Cancel`, `Share`.
- Text file name: `Text 2026-11-29 12.30.05.txt` (local time), UTF-8.
- **Changed by the user on 2026-11-29, after Task 7:** a received text is not saved and not copied by itself. The receiver shows it in a window titled `Text from S` with the buttons `Close`, `Save as file`, `Copy`; each closes the window. `Copy` puts it on the clipboard; `Save as file` writes it into the receiving folder under the sent name (free name if taken), then `Text from S saved` as a notification. A text is never asked about ("Ask me first" doesn't apply) and may be at most 1 MB; a longer one is refused and the sender shows `Text is too long to send`. Texts are shown one at a time. The lines about a text's question, notification and clipboard elsewhere in this plan are replaced by this.
- Phone folder for received files: `/storage/emulated/0/Download/File Syncer`. Mac default folder stays `~/Documents/phone-screenshots`.
- Tests that open sockets use `test()`, never `testWidgets()` (the widget binding fakes `HttpClient`).
- `ADB=~/Library/Android/sdk/platform-tools/adb`. Phone serial `<phone serial>`. Phone updates only with `adb install -r`.
- **The installed apps stay usable while this is built.** After Task 2 (no change in behaviour) nothing is installed to `/Applications` or to the phone until Task 10, where both are replaced together: the old phone app and the new Mac app can't talk to each other.
- **Where the plan settles what the spec left open:** the request's `to` is optional on the wire, and a request that names another device is refused; "busy" applies only while the first sender's request is being asked about or its files are arriving.

## Review Focus

1. A different device answers at the chosen device's last address → nothing is uploaded, the result is "not found". Tests: Task 4 `a request for another device → other`, Task 6 `an answer from a different device counts as not found`.
2. Two senders at once → the second gets "busy" and the first is not disturbed. Tests: Task 4 `a second sender while one is asking → busy`, `…while files arrive → busy`; Task 6 `busy → X is busy`.
3. A sent file with the name of a file already there, or two picked files with the same name → all are kept. Tests: Task 4 `sent files never replace`, `two files of one name in one request both arrive`.
4. Sync memory: files synced to one device are still "not synced" for another; the old list is adopted once, by the first device chosen. Tests: Task 6 `the old list goes to the first device asked for`, `a second device starts empty`.
5. A stuck large file → the send ends about 10 s after the network stops taking data, whatever the size. Test: Task 6 `a peer that stops reading → networkError long before the size-based limit`.

---

## File Structure

```
protocol/lib/protocol.dart        + Peer, OfferKind, name helpers, new keys and states
protocol/test/protocol_test.dart  NEW
receiver/lib/src/receiver.dart    who, kind, to, busy, names that don't replace
receiver/lib/src/free_name.dart   NEW  name (2).ext
receiver/lib/src/bonjour.dart     advertise(name:, txt:)
app/                              the one Flutter app
app/macos/                        MOVED from mac/macos
app/lib/main.dart                 phone or desktop start
app/lib/src/desktop_main.dart     MOVED from mac/lib/main.dart
app/lib/src/phone_main.dart       NEW  phone wiring and lifecycle
app/lib/src/settings.dart         MOVED; + id, name, target (SavedDevice)
app/lib/src/controller.dart       MOVED; AppController: receiving, settings, name
app/lib/src/shell.dart            MOVED; Shell (was MacShell), ChannelShell, PickedFile
app/lib/src/phone_shell.dart      NEW  PhoneShell, pickedPath
app/lib/src/login_item.dart       MOVED
app/lib/src/text.dart             MOVED; + files, askText, receivedTitle, textFileName, statusLine
app/lib/src/announcer.dart        NEW  Announcer, DnsSdAnnouncer, BonsoirAnnouncer
app/lib/src/finder.dart           RENAMED from bonjour_finder.dart; FoundDevice, browse, collect, addressOf
app/lib/src/peer_client.dart      RENAMED from mac_client.dart; PeerClient
app/lib/src/send_runner.dart      NEW  SendRunner (replaces sync_runner.dart, deleted in Task 9)
app/lib/src/sent_lists.dart       NEW  SentLists (sent_list.dart stays)
app/lib/src/send_controller.dart  NEW  SendController
app/lib/src/widgets.dart          NEW  SendToButton, DeviceList, SendTextDialog, NameField
app/lib/src/window.dart           MOVED; the desktop window
app/lib/src/home_screen.dart      the phone screen, rewritten in Task 9
app/lib/src/phone_settings.dart   NEW  the phone's settings page
app/lib/src/last_address.dart     DELETED in Task 9
app/android/.../MainActivity.kt   channel screensync/phone
tool/install_mac.sh               MOVED from mac/install.sh
mac/                              DELETED in Task 2
README.md                         rewritten in Task 10
```

---

### Task 1: Throwaway checks (decision gate)

Nothing from this task is committed. It answers the spec's "Risks to check first". It needs the real phone connected with USB debugging; if `adb devices` doesn't list `<phone serial>`, ask the user to plug it in and wait.

**Files:** a scratch Flutter project in the session scratchpad, `flutter create --platforms=android,macos --org dev.screensync --project-name ssspike`, with the app's plugin set (`bonsoir ^7.1.6`, `path_provider`, `permission_handler`, `wakelock_plus`).

- [ ] **Step 1: Build for the Mac.** Both entitlements: sandbox off. `Info.plist`: `NSLocalNetworkUsageDescription`, `NSBonjourServices` = [`_ssspike._tcp`]. Run `flutter build macos --release`.
  Expected: the build succeeds and never mentions CocoaPods.
- [ ] **Step 2: The spike's Dart.** One `main` for both systems:
  - browse `_ssspike._tcp` with bonsoir, resolve every found service, and write each resolved service's name, attributes, addresses and port to the screen and to a log (`~/Library/Logs/filesyncer-spike.log` on the Mac, `print` on the phone);
  - on Android only: `HttpServer.bind(InternetAddress.anyIPv6, 8799)` answering `ok`, and a bonsoir broadcast of name `fedcba9876543210`, type `_ssspike._tcp`, port 8799, attributes `{name: Uri.encodeComponent("Eugene's Phone ü")}`.
- [ ] **Step 3: Mac finds a terminal announcement.** In a terminal: `dns-sd -R 0123456789abcdef _ssspike._tcp local 8799 "name=Eugene's%20MacBook%20Pro%20%C3%BC"`. Open the built Mac spike; ask the user to click Allow on the Local Network prompt.
  Expected: within 5 s the log has the service `0123456789abcdef` with attribute `name` exactly as announced. Quit, start it again with `open -gj -a <app> --args --background`: the log has it again, with no prompt.
- [ ] **Step 4: Phone announces and accepts.** `flutter build apk --release`, `adb install` the spike, start it, phone on the home Wi-Fi, VPN off.
  Expected, from the Mac: `dns-sd -B _ssspike._tcp` lists `fedcba9876543210`; `dns-sd -L fedcba9876543210 _ssspike._tcp` shows `name=Eugene's%20Phone%20%C3%BC`; `curl -m 3 http://<phone address>:8799` → `ok`; the Mac spike's log lists the phone's service with that attribute and an IPv4 address. From the phone (`adb logcat`): the terminal announcement with its attribute intact.
- [ ] **Step 5: Note, don't decide;** write both results in the ledger.
  - Press Home on the phone, wait 30 s, `curl` again.
  - No internet at all: ask the user to turn mobile data off, turn the phone's hotspot on and join it from the Mac. With the spike open on both: does each side list the other, and does `curl` to the phone's hotspot address answer `ok`? If the two don't find each other on the hotspot, say so to the user before Task 2: the spec's hotspot advice would need a way to type an address, which is not in this plan.
- [ ] **Step 6: Decide, and write each in the ledger as `Task 1: Ruling: …`.**
  - Everything as expected → the plan as written.
  - The Mac build needs CocoaPods → stop and ask the user (install CocoaPods with Homebrew, or keep two apps).
  - The Mac spike finds nothing after Allow → Task 5's `browse()` on the Mac runs `dns-sd -B`, `-L` and `-G` child processes instead of bonsoir; everything above `browse()` stays.
  - An attribute arrives changed in either direction → names are not announced; `collect` asks each found device for its name with a new `GET /who`; add that route in Task 4.
  - `curl` to the phone fails with the spike on screen → stop and ask the user: the phone can't be a receiver as designed.
- [ ] **Step 7: Clean up.** `adb uninstall dev.screensync.ssspike`, quit the Mac spike, `tccutil reset All dev.screensync.ssspike`, delete the spike log and stop the terminal announcement.

Task test command: `bash -c "cd receiver && dart test"` (baseline, 47 pass).

---

### Task 2: One project

No change in behaviour. `mac/` is folded into `app/`.

**Files:**
- Move: `mac/macos/` → `app/macos/`; `mac/lib/src/{controller,login_item,settings,shell,text,window}.dart` → `app/lib/src/`; `mac/lib/main.dart` → `app/lib/src/desktop_main.dart`; `mac/test/*` → `app/test/`; `mac/install.sh` → `tool/install_mac.sh`
- Create: `app/lib/src/phone_main.dart` (today's `ScreenshotSyncApp` from `app/lib/main.dart`)
- Modify: `app/lib/main.dart`, `app/pubspec.yaml` (`screensync_receiver` moves to `dependencies`; description `File Syncer: sends files between your devices.`)
- Delete: the rest of `mac/`

**Interfaces:**
- Produces: `Future<void> desktopMain()` in `desktop_main.dart` (the old Mac `main`, its app widget renamed `DesktopApp`); `void phoneMain()` in `phone_main.dart` (app widget `PhoneApp`); `main()` calls `desktopMain()` when `Platform.isMacOS`, else `phoneMain()`.

- [ ] **Step 1: Move** with `git mv`, change the moved tests' imports from `package:screensync_mac/` to `package:screensync/`, write `main.dart` and `phone_main.dart`, point `tool/install_mac.sh` at `../app` (it `cd`s to its own folder first).
- [ ] **Step 2: Run the tests.** `cd app && flutter test && flutter analyze`
  Expected: 127 pass (70 + 57), no issues.
- [ ] **Step 3: Build both.** `cd app && flutter build macos --release && flutter build apk --release`
  Expected: both succeed; the Mac product is `File Syncer.app` with bundle id `dev.screensync.mac` (`defaults read "<app>/Contents/Info" CFBundleIdentifier`).
- [ ] **Step 4: Install on the Mac and check it is the same app.** `tool/install_mac.sh`. Expected: `curl -m 3 -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8765/` → `404`; `dns-sd -B _screensync._tcp` lists `screensync`; `~/Library/Application Support/dev.screensync.mac/settings.json` is unchanged; no new permission prompt beyond those a rebuild always brings.
- [ ] **Step 5: The phone build starts.** Install the APK on `emulator-5584`, start it, and confirm the first screen appears (`adb shell dumpsys activity activities | grep ResumedActivity` names `dev.screensync.screensync`). Uninstall it from the emulator.
- [ ] **Step 6: Commit.** `git commit -m "one project: the Mac app moves into app/"`

Task test command: `bash -c "cd app && flutter test"`

---

### Task 3: A device's identity

**Files:**
- Modify: `protocol/lib/protocol.dart`, `protocol/pubspec.yaml` (dev dependency `test: ^1.33.0`), `app/lib/src/settings.dart`, `app/lib/src/controller.dart`, `app/lib/src/shell.dart`, `app/lib/src/desktop_main.dart`, `app/lib/src/window.dart`, `app/android/app/src/main/kotlin/dev/screensync/screensync/MainActivity.kt`
- Create: `protocol/test/protocol_test.dart`, `app/lib/src/phone_shell.dart`
- Test: `protocol/test/protocol_test.dart`, `app/test/settings_test.dart`, `app/test/controller_test.dart`, `app/test/window_test.dart`

**Interfaces:**
- Produces, in `protocol.dart`:
  ```dart
  const int kMaxNameLength = 30;
  const String kNameKey = 'name';
  class Peer {
    const Peer({required this.id, required this.name});
    final String id, name;
    Map<String, String> toJson();              // {id, name}
    static Peer? fromJson(Object? json);       // null unless a map with a string id of 1–64 chars and a string name of 1–200 chars
  }                                            // == and hashCode over id and name
  String newDeviceId([Random? random]);        // 16 lowercase hex chars
  String cleanName(String raw, {required String fallback}); // trim, whitespace runs → one space, cut to 30 characters; empty → fallback
  String encodeName(String name);              // Uri.encodeComponent
  String? decodeName(String? attribute);       // null when missing, empty or not decodable
  ```
- Produces, in `settings.dart`:
  ```dart
  class SavedDevice {
    const SavedDevice({required this.id, required this.name, this.address});
    final String id, name; final Uri? address;
    Map<String, Object?> toJson(); static SavedDevice? fromJson(Object? json);
  }
  class Settings {
    const Settings({required this.id, required this.name, required this.folder,
        this.askFirst = false, this.startAtLogin = true, this.showOnReceive = false, this.target});
    Peer get me;                               // Peer(id: id, name: name)
    Settings copyWith({String? name, String? folder, bool? askFirst, bool? startAtLogin, bool? showOnReceive, SavedDevice? target});
  }
  class SettingsStore {
    SettingsStore(this.file, {required this.defaultFolder, required this.defaultName, this.newId = newDeviceId});
    final Future<String> Function() defaultName;
    Future<Settings> load();                   // a missing id or name is made and saved at once
    Future<void> save(Settings s);
  }
  ```
- Produces: `Shell` (renamed from `MacShell`) gains `Future<String> deviceName()`. `ChannelShell.deviceName()` runs `/usr/sbin/scutil --get ComputerName`, falling back to `Platform.localHostname`. `phone_shell.dart` has `Future<String> phoneDeviceName()` over the channel `screensync/phone`, method `deviceName`; the Kotlin side answers `Settings.Global.getString(contentResolver, "device_name") ?: Build.MODEL`.
- Produces: `AppController.setName(String raw)` saves `cleanName(raw, fallback: <current name>)`.

- [ ] **Step 1: Write the failing tests.**
  - protocol: `newDeviceId is 16 hex chars and differs each time`; `cleanName trims, collapses whitespace and newlines, cuts to 30 characters` (`'  Eugene\'s \n MacBook  '` → `"Eugene's MacBook"`; 40 `ü` → 30 `ü`); `cleanName of blank → fallback`; `encodeName/decodeName round-trip "Eugene's MacBook Pro ü 📱"` and the encoded form is ASCII; `decodeName(null)`, `('')`, `('%E0%A4%A')` → null; `Peer.fromJson` accepts a good map and rejects a missing id, an empty name, a non-map.
  - settings: `first load makes an id and takes the default name, and saves them`; `a second load returns the same id`; `the old Mac file (folder, askFirst, startAtLogin, showOnReceive only) keeps its values and gains id and name`; `target round-trips with and without an address`; `a broken target is dropped`.
  - controller: `setName cleans and saves`; `a blank name keeps the old one`.
  - window: `the name field shows the name and saves on submit and on losing focus`.
- [ ] **Step 2: Run to verify they fail.** `cd protocol && dart pub get && dart test` → fails to compile; `cd app && flutter test test/settings_test.dart` → fails to compile.
- [ ] **Step 3: Implement** the protocol helpers, the settings, `deviceName`, `setName`, and a `This device's name` text field in `window.dart` above `Save to` (window height 490 → 550 in `MainFlutterWindow.swift` and in the window test's surface size). `desktop_main.dart` passes `defaultName: shell.deviceName`.
- [ ] **Step 4: Run the suites.** `cd protocol && dart test`; `cd app && flutter test && flutter analyze` → all pass, no issues.
- [ ] **Step 5: Build.** `cd app && flutter build macos --release && flutter build apk --release` → both succeed.
- [ ] **Step 6: Commit.** `git commit -m "each device has an id and a name"`

Task test command: `bash -c "cd protocol && dart test && cd ../app && flutter test"`

---

### Task 4: Requests say who, what kind and for whom

**Files:**
- Modify: `protocol/lib/protocol.dart`, `receiver/lib/src/receiver.dart`, `receiver/lib/screensync_receiver.dart`, `receiver/test/helpers.dart`, `app/lib/src/controller.dart`, `app/lib/src/shell.dart`, `app/lib/src/text.dart`, `app/lib/src/mac_client.dart`, `app/lib/src/sync_runner.dart`, `app/lib/src/home_screen.dart`, `app/macos/Runner/Shell.swift`, `app/test/fakes.dart`
- Create: `receiver/lib/src/free_name.dart`
- Test: `receiver/test/free_name_test.dart`, `receiver/test/receiver_test.dart`, `app/test/controller_test.dart`, `app/test/mac_client_test.dart`, `app/test/sync_runner_test.dart`, `app/test/channel_shell_test.dart`

**Interfaces:**
- Consumes: `Peer`, `Settings.me` (Task 3).
- Produces, in `protocol.dart`:
  ```dart
  enum OfferKind { sync, files, text }        // on the wire: its name
  const String kKindKey = 'kind', kFromKey = 'from', kToKey = 'to', kWhoKey = 'who';
  const String kStateBusy = 'busy';           // receiving from, or asking about, another sender
  const String kStateOther = 'other';         // the request names a different device
  ```
- Produces, in `receiver/`:
  ```dart
  String freeName(String name, bool Function(String candidate) taken);
  // 'a.png' → 'a (2).png' → 'a (3).png'; 'a.tar.gz' → 'a.tar (2).gz'; 'README' → 'README (2)'
  class Offer { const Offer({required this.id, required this.count, required this.bytes, required this.kind, required this.from}); }
  class BatchFinished { BatchFinished(this.folder, this.names, this.from, this.kind); }
  Receiver.start({..., required Peer Function() me, ...})
  ```
  Wire: `POST /offer` body `{"count","bytes","kind","from":{"id","name"},"to":"<id>"?}`. Every JSON answer carries `"who":{"id","name"}`.
- Produces, in `app/`: `Shell.ask(String question)` (was `ask(int count, int bytes)`), `Shell.copyText(String text)`; `text.dart`: `files(int)`, `askText(String from, OfferKind kind, int count, int bytes)`, `receivedTitle(String from, OfferKind kind, int count)`, `lastReceivedText(String from, OfferKind kind, int count)`, `firstLine(String text)` (80 characters, then `…`); `MacClient.offer(base, {required count, required bytes, required OfferKind kind, required Peer from, String? to, timeout})` returning `OfferReply(state, who, [id])` with `Peer who`; `OfferState` gains `busy`, `other`; `SyncRunner` takes `required Peer me`.

Receiver rules, in this order, for `POST /offer`:
1. `from` isn't a valid `Peer`, or `kind` isn't one of the three → `400 bad request`.
2. `to` is present and isn't this device's id → `{state: other, who}`. No event; an open request is untouched.
3. A request of a **different** sender is open in state asking or accepted → `{state: busy, who}`. No event; the open request is untouched.
4. Otherwise as today: an open request (the same sender's, or a declined one) ends, the folder is probed, `decide` is asked.

Uploads: for kind `files` and `text` the saved name is `freeName(name, taken)`, where taken means "exists in the folder, or is being written by this request"; for `sync` the name is kept and replaces, as today. `FileSaved.name` and `BatchFinished.names` carry the saved names.

- [ ] **Step 1: Write the failing receiver tests** (`Wire.offer` gains `kind`, `from`, `to` with defaults `sync`, `Peer(id: 'p1', name: 'Phone')`, none):
  - `freeName`: the three examples above, plus `taken` consulted until a free one is found
  - `a request without "from" → 400`; `a request with an unknown kind → 400`
  - `every answer says who is answering` (offer, check, done carry `who` = the receiver's current `me()`, also after the name changed)
  - `a request for another device → other; nothing asked, the open request stays`
  - `a second sender while one is asking → busy; the first is still asking and can be accepted`
  - `a second sender while files arrive → busy; the first finishes with all its files`
  - `the same sender asking again replaces its own request`
  - `a declined request doesn't keep another sender out`
  - `sent files never replace: a.png, then a (2).png, then a (3).png` (kind `files`, three requests)
  - `two files of one name in one request both arrive`
  - `synced files still replace`
  - `BatchFinished carries the sender and the kind`
- [ ] **Step 2: Run to verify they fail.** `cd receiver && dart test` → compile errors on `me:` and `freeName`.
- [ ] **Step 3: Implement** the protocol values, `freeName`, and the receiver rules.
- [ ] **Step 4: Run.** `cd receiver && dart test && dart analyze` → all pass, no issues.
- [ ] **Step 5: Write the failing app tests.**
  - controller: `the question names the sender: "Phone wants to send 3 files (4.2 MB)"`; `…a text: "Phone wants to send a text"`; `notification: "3 files received from Phone" / "in <folder>"`, `"File received from Phone" / the file name`, `"Text received from Phone" / the first line`; `a received text is copied to the clipboard, a text over 1 MB is not`; `status: "Ready. Last received: 3 files from Phone, today 14:09"`; `the receiver answers with this device's id and name`
  - mac_client: `offer sends kind, from and to`; `the reply's who is returned`; `a reply without who → null`; `busy and other are understood`
  - sync_runner: `the request is a sync request from this device`
  - channel_shell: `ask sends the question's text`, `copyText sends the text`
- [ ] **Step 6: Run to verify they fail.** `cd app && flutter test` → compile errors.
- [ ] **Step 7: Implement** in the app; `Shell.swift` gets `copyText` (`NSPasteboard.general`: `clearContents`, `setString(_, forType: .string)`); the phone's `home_screen.dart` loads its `Settings` (a `SettingsStore` at `<support dir>/settings.json` with `defaultName: phoneDeviceName`, folder unused) to pass `me`.
- [ ] **Step 8: Run both suites.** `cd receiver && dart test`; `cd app && flutter test && flutter analyze` → all pass, no issues.
- [ ] **Step 9: Commit.** `git commit -m "requests say who is asking, what kind and for whom; sent files never replace"`

Task test command: `bash -c "cd receiver && dart test && cd ../app && flutter test"`

---

### Task 5: Announce with id and name; find devices

**Files:**
- Modify: `receiver/lib/src/bonjour.dart`, `receiver/test/bonjour_test.dart`, `app/lib/src/controller.dart`, `app/lib/src/desktop_main.dart`, `app/test/fakes.dart`, `app/test/controller_test.dart`
- Create: `app/lib/src/announcer.dart`
- Rename: `app/lib/src/bonjour_finder.dart` → `app/lib/src/finder.dart`, `app/test/bonjour_finder_test.dart` → `app/test/finder_test.dart`
- Test: `app/test/announcer_test.dart`, `app/test/finder_test.dart`, `app/test/controller_test.dart`

**Interfaces:**
- Produces:
  ```dart
  // receiver/lib/src/bonjour.dart
  Future<Process> advertise({required int port, required String name, Map<String, String> txt = const {}});
  //   dns-sd -R <name> _screensync._tcp local <port> k=v…
  // app/lib/src/announcer.dart
  abstract class Announcer {
    /// Makes this device findable as [me] on [port]; a running announcement is replaced.
    /// [onState] gets true once it is findable and false when it stops being so.
    Future<void> start({required Peer me, required int port, required void Function(bool findable) onState});
    Future<void> stop();
  }
  class DnsSdAnnouncer implements Announcer {   // the Mac: a dns-sd child, restarted every [retryEvery] when it exits
    DnsSdAnnouncer({this.run = advertise, this.retryEvery = const Duration(seconds: 5), this.log = print});
  }
  class BonsoirAnnouncer implements Announcer;  // the phone: BonsoirService.ignoreNorms(name: me.id, type: kServiceType, port: port, attributes: {kNameKey: encodeName(me.name)})
  // app/lib/src/finder.dart
  class FoundDevice { const FoundDevice({required this.peer, required this.address}); final Peer peer; final Uri address; }
  FoundDevice? foundFrom({required String name, required Map<String, String> attributes, required List<String> hostAddresses, required int port});
  //   id = name; display name = decodeName(attributes[kNameKey]) ?? name; null without a usable address or with an empty name
  Stream<FoundDevice> browse();                 // bonsoir; one event per resolved service; cancelling stops it; never throws
  Future<List<FoundDevice>> collect(Stream<FoundDevice> found, {required String self, Duration timeout = const Duration(seconds: 3)});
  //   one per id (the latest), without [self], sorted by name then id
  Future<Uri?> addressOf(Stream<FoundDevice> found, String id, {Duration timeout = const Duration(seconds: 3)});
  ```
  `discoverMac` stays in `finder.dart` until Task 9.
- `AppController` takes `required Announcer announcer` instead of `announce`; the dns-sd line handling moves into `DnsSdAnnouncer`. `setName` announces again under the new name. `desktop_main.dart` kills stale children with `pkill -f 'dns-sd -R .* _screensync._tcp'`.

- [ ] **Step 1: Write the failing tests.**
  - bonjour: `advertise` test covers the new arguments only through `DnsSdAnnouncer` (no real process in tests).
  - announcer (with `FakeProcess`): `starts dns-sd with the id as the name and name=<encoded> as TXT`; `"Name now registered and active" → findable`; `a line with "failed" → not findable`; `the child exiting → not findable, started again after retryEvery`; `start again → the old child is killed, one child runs`; `stop kills the child and nothing restarts`; `dns-sd can't be started → not findable, tried again`
  - finder: `foundFrom` takes the id from the name and decodes the display name; falls back to the id when the attribute is missing; null with only link-local IPv6 addresses; `collect` drops self, keeps the latest per id, sorts by name; `collect` ends after the timeout with what it has; `addressOf` returns at the first match without waiting for the timeout, null after the timeout
  - controller (with a `FakeAnnouncer` recording `start`/`stop`): `announces its id and name once listening`; `not findable → the Local Network status`; `a new name is announced`; `close stops the announcement`
- [ ] **Step 2: Run to verify they fail.** `cd app && flutter test test/announcer_test.dart test/finder_test.dart` → compile errors.
- [ ] **Step 3: Implement.** (If Task 1 ruled for the dns-sd finder on the Mac, `browse()` takes that form on macOS.)
- [ ] **Step 4: Run.** `cd receiver && dart test`; `cd app && flutter test && flutter analyze` → all pass, no issues.
- [ ] **Step 5: Commit.** `git commit -m "devices announce their id and name; finding devices"`

Task test command: `bash -c "cd receiver && dart test && cd ../app && flutter test"`

---

### Task 6: The sending engine

**Files:**
- Rename: `app/lib/src/mac_client.dart` → `app/lib/src/peer_client.dart` (class `PeerClient`), `app/test/mac_client_test.dart` → `app/test/peer_client_test.dart`
- Create: `app/lib/src/send_runner.dart`, `app/lib/src/sent_lists.dart`
- Test: `app/test/peer_client_test.dart`, `app/test/send_runner_test.dart`, `app/test/sent_lists_test.dart`

**Interfaces:**
- Consumes: `PeerClient.offer/check/done` (Task 4), `SavedDevice` (Task 3), `SentList`.
- Produces:
  ```dart
  // peer_client.dart
  static Duration answerDeadline(int bytes, [Duration stall = const Duration(seconds: 10)]);
  //   stall + 1 s per 50 kB of min(bytes, 4 MB)
  Future<UploadOutcome> upload(Uri base, File file, String offerId);
  //   each chunk: request.add(chunk), then await request.flush() within stallTimeout;
  //   after the last chunk the answer must come within answerDeadline(length, stallTimeout)
  // sent_lists.dart
  class SentLists {
    SentLists(this.dir);
    Future<SentList> of(String deviceId);     // sent-<id>.txt, one instance per id
  }
  // send_runner.dart
  enum SendEnd { done, notFound, connectionLost, declined, noAnswer, cantSave, busy }
  class SendResult {
    const SendResult({required this.end, required this.kind, required this.target, required this.total, required this.sent, required this.failed, this.vpn = false});
    String get message;                        // the exact copy from Global Constraints, with target as X
  }
  class SendRunner {
    SendRunner({required this.me, required this.find, required this.offer, required this.check, required this.done, required this.upload,
        this.askWait = const Duration(seconds: 60), this.pollEvery = const Duration(seconds: 1),
        this.findTimeout = const Duration(seconds: 5), this.vpnOn});
    final Future<Uri?> Function(String id) find;
    Future<SendResult> run(List<File> files, {required OfferKind kind, required SavedDevice target,
        void Function(String status)? onStatus, Future<void> Function(File file)? onSaved, Future<void> Function(Uri address)? onReached});
  }
  ```
  `SentLists.of`: when `sent-<id>.txt` doesn't exist, `sent.txt` does, and no `sent-*.txt` exists, `sent.txt` is renamed to `sent-<id>.txt` first.
  `SendRunner.run`: addresses to try are the found one, then `target.address` if different; every request names `to: target.id`; an answer whose `who.id` isn't `target.id`, or state `other`, counts as no answer from that address; `onReached` is called once, with the address that answered; `onSaved` after each `saved`. With no files: `Nothing to sync` for kind sync.

- [ ] **Step 1: Write the failing tests.**
  - peer_client: `a peer that stops reading → networkError long before the size-based limit` (a raw `ServerSocket` that accepts and never reads, a 64 MB sparse file, `stallTimeout` 300 ms; the result comes within 5 s); `a large file to a working receiver arrives whole` (16 MB, compared by length and last bytes); `answerDeadline` is 10 s for 0 bytes, 50 s for 2 MB, and the same 90 s for 4 MB and 4 GB; the existing upload tests keep passing
  - sent_lists: `the old list goes to the first device asked for`; `a second device starts empty`; `the old list is not adopted when a per-device list already exists`; `the same id gives the same instance`; `adding to one device's list doesn't touch another's`
  - send_runner (fakes for all functions): `sends to the found address`; `falls back to the last address`; `an answer from a different device counts as not found` (nothing uploaded); `the right device at the second address is used and reported with onReached`; `state other → not found`; `busy → "Mac is busy. Try again in a moment."`; `declined`, `no answer after askWait`, `unavailable → "Mac can't save files"`; `not found with a VPN → the VPN message`; `files: "Sent 5"`, `"Sent 4, failed 1"`; `text: status "Sending text…", result "Text sent"`, a failed text `"Text not sent"`; `connection lost mid-run → "Sent 2 of 5, stopped: connection lost", done is called`; `onSaved is called only for saved files`; `sync with no files → "Nothing to sync"`; `status lines carry the device's name`
- [ ] **Step 2: Run to verify they fail.** `cd app && flutter test test/send_runner_test.dart test/sent_lists_test.dart test/peer_client_test.dart` → compile errors.
- [ ] **Step 3: Implement.** `sync_runner.dart` and its tests stay untouched and keep passing (the phone still uses it until Task 9); only its import of the client changes.
- [ ] **Step 4: Run.** `cd app && flutter test && flutter analyze` → all pass, no issues.
- [ ] **Step 5: Commit.** `git commit -m "sending engine: any files to a chosen device, per-device sync lists, real stall detection"`

Task test command: `bash -c "cd app && flutter test"`

---

### Task 7: Choosing a device and sending

**Files:**
- Create: `app/lib/src/send_controller.dart`
- Modify: `app/lib/src/controller.dart`, `app/lib/src/text.dart`
- Test: `app/test/send_controller_test.dart`, `app/test/text_test.dart`, `app/test/controller_test.dart`

**Interfaces:**
- Consumes: `SendRunner`, `SentLists`, `collect`, `addressOf`, `FoundDevice`, `PickedFile`, `filesToSend`.
- Produces:
  ```dart
  // shell.dart
  class PickedFile { const PickedFile(this.file, {this.temporary = false}); final File file; final bool temporary; }
  // text.dart
  String textFileName(DateTime now);           // 'Text 2026-11-29 12.30.05.txt'
  String statusLine({String? problem, String? sending, String? receiving,
      (String, DateTime)? sent, (String, DateTime)? received});
  //   problem, else sending, else receiving, else the newer of sent and "Ready. Last received: …", else 'Ready.'
  // controller.dart (AppController)
  String? get problem;                         // port busy, folder unusable, not findable
  String? get receiving;                       // 'Receiving 2 of 5…'
  (String, DateTime)? get lastReceived;        // ('3 files from Phone', when)
  Future<void> setTarget(SavedDevice device);
  // send_controller.dart
  class SendController extends ChangeNotifier {
    SendController({required this.app, required this.browse, required this.runner, required this.tempDir,
        this.sentLists, this.screenshots, this.now = DateTime.now, this.keepAwake});
    final Stream<FoundDevice> Function() browse;
    final Directory? screenshots;              // the phone only
    final void Function(bool on)? keepAwake;
    List<FoundDevice> get devices;  bool get searching;
    SavedDevice? get target;  bool get running;
    String? get sending;                       // the line while a send runs
    (String, DateTime)? get lastSent;          // the last result and when
    int? get notSynced;                        // the phone only
    Future<void> search();
    Future<void> choose(FoundDevice device);
    Future<void> sendFiles(List<PickedFile> files);
    Future<void> sendText(String text);
    Future<void> sync();
    Future<void> recount();
  }
  ```
  Rules: `search` lists what `collect` finds without this device; with no target and exactly one device found it is chosen; a found device with the target's id updates the saved name and address. `choose` saves the target and recounts. Every send without a target ends with `Choose a device first`. One send at a time: a second call while `running` does nothing. `sendText` writes `textFileName(now())` into `tempDir`, sends it as kind text, and deletes it; blank text does nothing. `sendFiles` deletes files marked `temporary` afterwards. `sync` sends `filesToSend(screenshots, list.contains, now())` as kind sync with `onSaved` adding to the target's list. `keepAwake(true)` at the start of a send and `(false)` at its end. Anything thrown ends as `Something went wrong. Try again.`

- [ ] **Step 1: Write the failing tests.**
  - text: `textFileName` pads every part; `statusLine` picks in the stated order, and the newer of sent and received
  - controller: `setTarget saves the device`; `problem`, `receiving`, `lastReceived` reflect port busy, a transfer under way and a finished one
  - send_controller: `search lists the found devices without this one`; `one device and nothing chosen → it is chosen and saved`; `two devices and nothing chosen → nothing is chosen`; `one device found while another is chosen → the choice stays`; `the chosen device found under a new name → the saved name follows`; `no target → "Choose a device first", nothing sent`; `sendFiles sends kind files to the target`; `temporary files are deleted after sending, others are not`; `sendText sends one file named like "Text 2026-11-29 12.30.05.txt" with the text in UTF-8, and leaves nothing in tempDir`; `blank text sends nothing`; `sync sends what the target hasn't got and marks only saved files`; `after choosing another device, notSynced counts everything again`; `a second send while one runs does nothing`; `keepAwake goes on and off around a send, also when it fails`; `onReached stores the address in the saved target`
- [ ] **Step 2: Run to verify they fail.** `cd app && flutter test test/send_controller_test.dart test/text_test.dart` → compile errors.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run.** `cd app && flutter test && flutter analyze` → all pass, no issues.
- [ ] **Step 5: Commit.** `git commit -m "choosing a device; sending files, text and the sync from one controller"`

Task test command: `bash -c "cd app && flutter test"`

---

### Task 8: The desktop window

**Files:**
- Create: `app/lib/src/widgets.dart`
- Modify: `app/lib/src/window.dart`, `app/lib/src/shell.dart`, `app/lib/src/desktop_main.dart`, `app/macos/Runner/Shell.swift`, `app/macos/Runner/MainFlutterWindow.swift`, `app/macos/Runner/Info.plist`, `app/test/fakes.dart`
- Test: `app/test/widgets_test.dart`, `app/test/window_test.dart`, `app/test/channel_shell_test.dart`

**Interfaces:**
- Consumes: `SendController`, `AppController`, `statusLine`.
- Produces:
  ```dart
  // shell.dart
  Future<List<PickedFile>> chooseFiles();      // on Shell; ChannelShell: channel method 'chooseFiles' → List<String> paths
  // widgets.dart
  class SendToButton extends StatelessWidget { const SendToButton({super.key, required this.send}); }
  //   shows the target's name, or 'Choose a device…'; a tap starts send.search() and opens DeviceList
  class DeviceList extends StatelessWidget;    // a dialog titled 'Send to': a progress line while searching, the devices by name, or the empty text
  Future<String?> showSendText(BuildContext context);   // the 'Send text' box; Share is off while the text is blank
  class NameField extends StatefulWidget { const NameField({super.key, required this.name, required this.onSubmit}); }
  // window.dart
  class DesktopWindow extends StatelessWidget { const DesktopWindow({super.key, required this.app, required this.send, required this.home}); }
  ```
  Swift `chooseFiles`: `NSOpenPanel` with `canChooseFiles = true`, `canChooseDirectories = false`, `allowsMultipleSelection = true`, prompt `Send`; returns the paths, or an empty list when cancelled. Window content size 460 × 640. The folder chooser's message becomes `Choose where received files are saved`. `Info.plist`: `NSLocalNetworkUsageDescription` = `Lets your devices find each other to send files.`, `NSDocumentsFolderUsageDescription` = `Saves the files you receive.`
  `desktop_main.dart` builds one `PeerClient`, a `SendRunner` whose `find` is `(id) => addressOf(browse(), id)`, and a `SendController` with `tempDir: Directory.systemTemp`; with no target it calls `send.search()` once at start.

- [ ] **Step 1: Write the failing tests.**
  - widgets: `SendToButton shows the target's name`, `…"Choose a device…" without one`; `opening it starts a search`; `DeviceList shows "Searching…" then the names; two devices of one name are both listed`; `an empty search shows the "No devices found…" text`; `tapping a device chooses it and closes the list`; `the text box: Share is off while blank, returns the text, Cancel returns null`; `NameField submits on Enter and on losing focus, not when unchanged`
  - window (surface 460 × 640, no overflow): `shows every label from Global Constraints in the sketch's order`; `Send files… and Send text… are off without a target and while a send runs`; `Send files… sends what chooseFiles returned, and nothing when it returned none`; `Send text… sends the typed text`; `the last line is statusLine of both controllers`
  - channel_shell: `chooseFiles turns paths into PickedFiles that are not temporary`
- [ ] **Step 2: Run to verify they fail.** `cd app && flutter test test/widgets_test.dart test/window_test.dart` → compile errors.
- [ ] **Step 3: Implement** the widgets, the window per the spec's sketch (send part on top, then name, folder, the two choices, start at login, status), the Swift and plist changes.
- [ ] **Step 4: Run.** `cd app && flutter test && flutter analyze` → all pass, no issues.
- [ ] **Step 5: Build and look.** `cd app && flutter build macos --release`. Quit the installed File Syncer, open the built app from the build folder, capture its window, and compare with the sketch: nothing cut off at 460 × 640, the file chooser opens and allows several files. Quit it, delete the build folder's copy, and open `/Applications/File Syncer.app` again.
- [ ] **Step 6: Commit.** `git commit -m "desktop: send to a chosen device, send files, send text, device name"`

Task test command: `bash -c "cd app && flutter test"`

---

### Task 9: The phone

**Files:**
- Modify: `app/lib/src/phone_main.dart`, `app/lib/src/home_screen.dart`, `app/lib/src/phone_shell.dart`, `app/lib/src/controller.dart`, `app/lib/src/finder.dart`, `app/android/app/src/main/kotlin/dev/screensync/screensync/MainActivity.kt`
- Create: `app/lib/src/phone_settings.dart`
- Delete: `app/lib/src/sync_runner.dart`, `app/lib/src/last_address.dart`, `discoverMac` from `finder.dart`, and their tests (`sync_runner_test.dart`, `last_address_test.dart`, the `discoverMac` parts of `end_to_end_test.dart`, which is rewritten on `SendRunner` + `Receiver`)
- Test: `app/test/phone_shell_test.dart`, `app/test/controller_test.dart`, `app/test/home_screen_test.dart`, `app/test/end_to_end_test.dart`

**Interfaces:**
- Consumes: everything above.
- Produces:
  ```dart
  // controller.dart (AppController)
  AppController({..., this.loginItem /* now LoginItem? */, this.notFindable = <the Mac text>, this.keepAwake})
  Future<void> suspend();                      // stops announcing and listening; an open request ends
  Future<void> resume();                       // listens and announces again; does nothing when not suspended
  // phone_shell.dart
  const String kPhoneFolder = '/storage/emulated/0/Download/File Syncer';
  String? pickedPath({required String authority, required String docId, String? data});
  //   com.android.externalstorage.documents: 'primary:a/b.pdf' → '/storage/emulated/0/a/b.pdf', 'XXXX-XXXX:a' → '/storage/XXXX-XXXX/a'
  //   com.android.providers.downloads.documents: 'raw:/storage/…' → that path
  //   anything else: [data] when it starts with '/', else null
  class PhoneShell implements Shell { PhoneShell(this.navigator); final GlobalKey<NavigatorState> navigator; }
  //   ask → an AlertDialog with the question, Decline and Save; closeAsk pops it; notify and allowNotifications → true;
  //   copyText → Clipboard.setData; chooseFolder → null; showInFinder → nothing;
  //   chooseFiles → channel 'pickFiles', then for each: pickedPath if that file is readable, else channel 'copyToCache' (temporary: true)
  ```
  Kotlin, channel `screensync/phone`: `pickFiles` starts `ACTION_OPEN_DOCUMENT` (`*/*`, `CATEGORY_OPENABLE`, `EXTRA_ALLOW_MULTIPLE`) and answers a list of `{uri, authority, docId, data, name}` (`data` from the `_data` column when the provider has one; empty list when cancelled); `copyToCache(uri, name)` streams the document into `cacheDir/picked/<time>/<name>` and answers the path.
  `phone_main.dart`: a `SettingsStore` at `<support dir>/settings.json` with `defaultFolder: kPhoneFolder`; `AppController` with `BonsoirAnnouncer`, `PhoneShell`, no login item, `notFindable: "Other devices can't find this phone. Check that Wi-Fi is on."`, `keepAwake` → `WakelockPlus.toggle`; a `SendController` with `screenshots: Directory(kScreenshotsDir)`, `sentLists: SentLists(<support dir>)`, `tempDir: <temporary dir>`; with no target it calls `send.search()` once at start. The app's lifecycle: `paused` → `app.suspend()`, `resumed` → `app.resume()` and `send.recount()`.
  `AppController` keeps the screen on (`keepAwake(true)`) while a request is being asked about or files are arriving, and lets go afterwards.
  The Mac's not-findable text becomes `Other devices can't find this Mac. Allow File Syncer under System Settings › Privacy & Security › Local Network.`

- [ ] **Step 1: Write the failing tests.**
  - phone_shell: `pickedPath` for the five cases above; `a document that can't be read by path is copied and marked temporary` (channel mocked); `a cancelled picker → no files`
  - controller: `suspend closes the port and stops the announcement; a request in the asking state is withdrawn`; `resume listens and announces again`; `resume without suspend does nothing`; `the screen is kept on while asking and while files arrive, and released after`; `without a login item, start and setStartAtLogin don't fail`
  - home_screen (fake controllers, surface 400 × 800): `shows Send to, Send files…, Send text…, Screenshots folder, "4 not synced", Sync and the status line`; `the three actions are off without a target`; `Sync calls send.sync`; `the gear opens the settings page with the name and "When files arrive"`; `without file access the screen offers "Allow file access"` (the permission check is passed in)
  - end_to_end (real sockets, `test()`): `files sent by SendRunner arrive through Receiver under free names`; `a text arrives as a .txt with the same content`; `a sync marks the files in the target's list`; `a receiver with another id at the address → not found, nothing written`
- [ ] **Step 2: Run to verify they fail.** `cd app && flutter test` → compile errors.
- [ ] **Step 3: Implement** the Kotlin channel, the shell, the screens per the spec's sketch, the lifecycle wiring, and the deletions.
- [ ] **Step 4: Run.** `cd app && flutter test && flutter analyze` → all pass, no issues.
- [ ] **Step 5: Build.** `cd app && flutter build apk --release && flutter build macos --release` → both succeed.
- [ ] **Step 6: Look on the emulator.** Install the APK on `emulator-5584`, grant all-files access (`adb shell appops set dev.screensync.screensync MANAGE_EXTERNAL_STORAGE allow`), start it, take a screenshot: the screen matches the sketch, nothing overflows; the gear opens the settings; `Send files…` opens the system picker. Uninstall it from the emulator.
- [ ] **Step 7: Commit.** `git commit -m "phone: receives while open, send to a chosen device, send files, send text, per-device sync"`

Task test command: `bash -c "cd app && flutter test"`

---

### Task 10: Install on both, README, the real run

Needs the phone connected; if it isn't, ask the user and wait.

**Files:**
- Modify: `README.md`, `tool/install_mac.sh` (its closing lines: where received files go, the log)

- [ ] **Step 1: README.** What File Syncer does now (equal devices, names, send files, send text, Sync per device), how to install on the Mac (`tool/install_mac.sh`) and on the phone, the statuses and what to do about each, that the phone receives only while the app is open, the code layout.
- [ ] **Step 2: Install both.** `tool/install_mac.sh`; `cd app && flutter build apk --release && $ADB -s <phone serial> install -r build/app/outputs/flutter-apk/app-release.apk`.
- [ ] **Step 3: Check what can be checked without the user.**
  - Mac: `settings.json` kept folder, askFirst, startAtLogin, showOnReceive and gained `id` and `name`; `dns-sd -B _screensync._tcp` lists the Mac's id and, with the phone app open, the phone's id; `dns-sd -L <id> _screensync._tcp` shows `name=`.
  - Phone: `run-as dev.screensync.screensync ls files` (or the app's support dir) still has `sent.txt` until a device is chosen.
- [ ] **Step 4: The real run, with the user.** Ask them to do each and say what they see; record each result in the ledger:
  1. Phone: the Mac appears under its name and is chosen by itself; "N not synced" is the same number as before the update; Sync sends only what is new.
  2. Phone → Mac: `Send files…` with two files, one of them picked twice in a row → the second copy arrives as `name (2).ext`.
  3. Phone → Mac: `Send text…` → a `Text ….txt` appears on the Mac and the text can be pasted there.
  4. Mac → phone, phone app open: `Send files…` → the file is in `Download/File Syncer`; `Send text…` → the text can be pasted on the phone.
  5. Mac → phone, phone app in the background → the Mac says the phone was not found.
  6. Rename the Mac in its window → the phone's list shows the new name, and "N not synced" hasn't changed.
  7. "Ask me first" on the phone → the dialog names the Mac; Decline → the Mac says `Declined on <phone>`.
  8. A file over 1 GB from the phone to the Mac → it arrives, and the phone's free space doesn't drop while it is sent.
  9. No internet: mobile data off, the phone's hotspot on, the Mac joined to it → each lists the other, and a file goes both ways.
- [ ] **Step 5: Commit.** `git commit -m "README for equal devices; install script"`

Task test command: `bash -c "cd protocol && dart test && cd ../receiver && dart test && cd ../app && flutter test"`
