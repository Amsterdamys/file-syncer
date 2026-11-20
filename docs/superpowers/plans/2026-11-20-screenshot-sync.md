# Screenshot Sync Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One tap in an Android app copies every screenshot the phone hasn't sent yet into `~/Pictures/Phone Screenshots` on the Mac, over home Wi-Fi.

**Architecture:** Three Dart packages in one repo. `protocol/` holds the values both sides must agree on plus the generated secret token. `receiver/` is a `dart:io` HTTP server that runs on the Mac as a launchd daemon and advertises itself over Bonjour through `/usr/bin/dns-sd`. `app/` is a one-screen Flutter app (Android only) that lists the screenshots folder, finds the Mac with Bonjour (falling back to the last address that worked), PUTs each unsent file, and records it in `sent.txt` only after the Mac answers `200 saved`.

**Tech Stack:** Dart 3.13.5, Flutter 3.47.6 (Android), `dart:io` HTTP on both sides, bonsoir 7 (Android NSD), permission_handler, wakelock_plus, path_provider, launchd, dns-sd.

**Spec:** `docs/superpowers/specs/2026-11-20-screenshot-sync-design.md`

## Global Constraints

- Hand-written pubspecs: `environment: sdk: ^3.13.0`, `publish_to: none`.
- Android keeps Flutter 3.47's defaults: compileSdk 36, targetSdk 36, minSdk 24. Never raise targetSdk to 37: apps targeting Android 17 need a runtime local network permission.
- App runtime dependencies, exactly: `bonsoir: ^7.1.6`, `permission_handler: ^13.0.2`, `wakelock_plus: ^1.8.2`, `path_provider: ^2.1.6`, `screensync_protocol` (path). HTTP is `dart:io` on both sides; no `http`, `shelf` or `path` packages.
- Protocol values exist only in `protocol/lib/protocol.dart`: port `8765`; service type `_screensync._tcp`; service name `screensync`; `PUT /upload/<filename>`; headers `Authorization: Bearer <token>`, `Content-Length`, `x-taken-at` (file modified time, ms since epoch); success = status 200 with body `saved`.
- The token exists only in the gitignored `protocol/lib/token.dart` (`const String kToken`), written by `tool/make_token.sh`. Never log it or any request header.
- Phone: screenshots in `/storage/emulated/0/DCIM/Screenshots`; state in the app's files dir (`getApplicationSupportDirectory()`): `sent.txt` (one filename per line) and `last_mac.txt` (one URL, e.g. `http://192.168.1.23:8765`).
- Mac: files go to `~/Pictures/Phone Screenshots`; binary `~/.local/bin/screensync-receiver`; LaunchDaemon `/Library/LaunchDaemons/dev.screensync.receiver.plist` (label `dev.screensync.receiver`, `UserName` = the installing user); log `~/Library/Logs/screensync.log`.
- Android applicationId `dev.screensync.screensync`; app label `Screenshot Sync`.
- App updates only via `adb install -r`; `flutter install` uninstalls first and wipes `sent.txt`.
- In Flutter tests use `test()`, never `testWidgets()`: the widget test binding swaps `HttpClient` for a fake that answers 400.
- `ADB=~/Library/Android/sdk/platform-tools/adb` (it is not on PATH).
- All commits go on branch `first-version`; every commit message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. The `Phone Screenshots` folder is deleted in Finder while the receiver runs → the next upload recreates it and succeeds. Test: Task 1 `recreates a deleted destination folder`.
2. A screenshot is deleted on the phone after the list was taken → that file counts as failed and the run goes on. Test: Task 4 `missing local file → failed`.
3. Names with spaces, `#`, `%` or non-ASCII letters arrive with exactly the same name. Test: Task 4 `end_to_end_test.dart`.
4. The phone has no `DCIM/Screenshots` folder yet → `0 not synced`, then `Nothing to sync`, no crash. Tests: Task 3 `missing folder → empty list`, Task 5 `no files`.
5. Bonjour reports IPv6 addresses, or IPv6 before IPv4 → the app still builds a working URL, preferring IPv4. Test: Task 6 `macUri` tests.

---

## File Structure

```
.gitignore                            token file, .dart_tool/, build/
README.md                             install, update, uninstall, where things are
tool/make_token.sh                    writes protocol/lib/token.dart once
protocol/lib/protocol.dart            shared constants
protocol/lib/token.dart               generated, gitignored
receiver/lib/src/filename.dart        safeFileName
receiver/lib/src/server.dart          startReceiver: the PUT /upload endpoint
receiver/lib/src/bonjour.dart         advertise: dns-sd -R child process
receiver/lib/screensync_receiver.dart exports the three above
receiver/bin/receiver.dart            entry point run by the daemon
receiver/install.sh                   build, install and (re)start the daemon
app/lib/main.dart                     runApp
app/lib/src/sent_list.dart            sent.txt
app/lib/src/last_address.dart         last_mac.txt
app/lib/src/scanner.dart              fileName, filesToSend
app/lib/src/uploader.dart             one file → UploadOutcome
app/lib/src/sync_runner.dart          one Sync run → SyncResult
app/lib/src/bonjour_finder.dart       macUri, discoverMac
app/lib/src/home_screen.dart          the screen
```

---

### Task 1: Receiver — safe names and the upload endpoint

**Files:**
- Create: `.gitignore`, `protocol/pubspec.yaml`, `protocol/lib/protocol.dart`, `receiver/pubspec.yaml`, `receiver/analysis_options.yaml`, `receiver/lib/screensync_receiver.dart`, `receiver/lib/src/filename.dart`, `receiver/lib/src/server.dart`
- Test: `receiver/test/filename_test.dart`, `receiver/test/server_test.dart`

**Interfaces:**
- Produces:
  - `protocol.dart` (all `const`): `kPort = 8765`, `kServiceType = '_screensync._tcp'`, `kServiceName = 'screensync'`, `kUploadSegment = 'upload'`, `kTakenAtHeader = 'x-taken-at'`, `kSavedBody = 'saved'`
  - `String? safeFileName(String raw)`
  - `Future<HttpServer> startReceiver({required Directory destDir, required String token, int port = kPort, InternetAddress? address, void Function(String line) log = print})` — `address` defaults to `InternetAddress.anyIPv4`

- [ ] **Step 1: Scaffold the repo and packages**

```bash
cd <project folder> && git init -b main && git checkout -b first-version
```
`.gitignore`: `protocol/lib/token.dart`, `.dart_tool/`, `build/`. `protocol/pubspec.yaml`: name `screensync_protocol`. `receiver/pubspec.yaml`: name `screensync_receiver`; dependency `screensync_protocol: {path: ../protocol}`; dev_dependencies `test: ^1.33.0`, `lints: ^6.1.0`. `receiver/analysis_options.yaml`: `include: package:lints/recommended.yaml`.

- [ ] **Step 2: Write the failing tests**

`filename_test.dart`:
```dart
test('keeps a screenshot name', () {
  const n = 'Screenshot_2026-11-20-18-30-12-123_com.android.chrome.jpg';
  expect(safeFileName(n), n);
});
test('keeps spaces, #, % and non-ASCII', () => expect(safeFileName('Shot 1 #ä%.png'), 'Shot 1 #ä%.png'));
test('rejects unsafe names', () {
  for (final bad in ['', '.', '..', '.pending-1-a.jpg', 'a/b.jpg', '../x.jpg', r'a\b.jpg', 'a\u0000b.jpg']) {
    expect(safeFileName(bad), isNull, reason: bad);
  }
});
```

`server_test.dart`. In `setUp`: `dest = Directory('${tmp.path}/Phone Screenshots')` (not created), `server = await startReceiver(destDir: dest, token: 't0k', port: 0, address: InternetAddress.loopbackIPv4, log: (_) {})`. A helper `send(method, rawPath, body, {token = 't0k', takenAt, chunked = false})` returns `(status, body)` and builds the URL with `Uri.parse('http://127.0.0.1:${server.port}$rawPath')` so a raw `%2F` reaches the server.
```dart
test('saves the file, sets its date, replies 200 saved')
  // PUT /upload/a.jpg, 1000 bytes (i % 256), takenAt 1700000000000
  expect(res, (200, 'saved'));
  expect(File('${dest.path}/a.jpg').readAsBytesSync(), bytes);
  expect(File('${dest.path}/a.jpg').lastModifiedSync().millisecondsSinceEpoch, 1700000000000);
  expect(File('${dest.path}/a.jpg.part').existsSync(), isFalse);
test('creates the destination folder on start')      // dest.existsSync() is true
test('recreates a deleted destination folder')        // dest.deleteSync(recursive: true); PUT → 200; file exists
test('overwrites a file with the same name')          // PUT [1,2,3], then [4,5] → bytes [4,5]
test('saves without x-taken-at')                      // → (200, 'saved')
test('wrong or missing token → 401, nothing written') // token 'nope' and token null → 401; dest.listSync() is empty
test('unsafe name → 400')                             // /upload/.hidden.jpg and /upload/..%2Fevil.jpg → 400; no tmp/evil.jpg
test('other routes → 404')                            // GET /upload/a.jpg, PUT /other/a.jpg, PUT /upload/a/b.jpg → 404
test('no Content-Length → 411')                       // chunked body → 411
test('connection dropped mid-file leaves nothing')    // raw Socket: request line, Host, Authorization, Content-Length: 1000,
                                                      // 10 body bytes, destroy(); poll ≤ 2 s until dest.listSync() is empty
test('removes stale .part files on start')            // old.jpg.part in an existing folder; start a 2nd receiver (port 0) → gone
```

- [ ] **Step 3: Run them and watch them fail**

Run: `cd receiver && dart pub get && dart test`
Expected: compile errors, `safeFileName` and `startReceiver` not defined.

- [ ] **Step 4: Implement the constants, `safeFileName` and `startReceiver`**

`safeFileName` returns `raw` when it is non-empty, doesn't start with `.`, and contains no `/`, `\` or NUL; otherwise `null`.

`startReceiver`: on start, create `destDir` (recursive) and delete every `*.part` directly inside it. Per request, in this order:
1. Route: method PUT, exactly two path segments, the first is `kUploadSegment`. Otherwise 404.
2. Token: `Authorization` equals `Bearer <token>`. Otherwise 401.
3. Name: `safeFileName(second segment)`. Otherwise 400.
4. `contentLength >= 0`. Otherwise 411.
5. Create `destDir` again (recursive), then stream the body into `<name>.part`.
6. If the part's length equals `contentLength`: rename it to `<name>` (replacing any existing file), set the modified time when `x-taken-at` parses as an int, reply 200 `saved`. Otherwise delete the part and reply 400 `size mismatch`.

On any exception while receiving: delete the part file, try to reply 500, and ignore errors from that reply. Log one line per request: `saved <name> (<n> bytes)` or `<status> <reason>: <method> <path>`.

- [ ] **Step 5: Run the tests**

Run: `dart test && dart analyze`
Expected: all pass; `No issues found!`

- [ ] **Step 6: Commit**

```bash
cd .. && git add .gitignore docs protocol receiver && git commit -m "receiver: PUT /upload endpoint with safe names and atomic writes"
```

---

### Task 2: Receiver — Bonjour, entry point, daemon install

**Files:**
- Create: `tool/make_token.sh`, `receiver/lib/src/bonjour.dart`, `receiver/bin/receiver.dart`, `receiver/install.sh`, `README.md`
- Modify: `receiver/lib/screensync_receiver.dart` (also export `src/bonjour.dart`)
- Test: `receiver/test/bonjour_test.dart`

**Interfaces:**
- Consumes: `startReceiver` and the protocol constants (Task 1).
- Produces:
  - `Future<Process> advertise({required int port, String name = kServiceName})`: starts `/usr/bin/dns-sd -R <name> _screensync._tcp local <port>`
  - `protocol/lib/token.dart`: `const String kToken = '<64 lowercase hex chars>';`
  - A running daemon on port 8765, used by Tasks 6 and 7

- [ ] **Step 1: Write the failing test** (`bonjour_test.dart`, annotated `@TestOn('mac-os')`)

```dart
test('advertise registers the service with dns-sd', () async {
  final name = 'screensync-test-$pid';
  final reg = await advertise(port: 45678, name: name);
  addTearDown(reg.kill);
  final lookup = await Process.start('/usr/bin/dns-sd', ['-L', name, kServiceType, 'local']);
  addTearDown(lookup.kill);
  final hit = await lookup.stdout
      .transform(utf8.decoder)
      .firstWhere((s) => s.contains('can be reached at') && s.contains(':45678'))
      .timeout(const Duration(seconds: 5));
  expect(hit, contains(':45678'));
});
```

- [ ] **Step 2: Run it and watch it fail.** `dart test test/bonjour_test.dart` → compile error, `advertise` not defined.

- [ ] **Step 3: Implement `advertise`** in `receiver/lib/src/bonjour.dart` with `Process.start`; export it.

- [ ] **Step 4: Run the tests.** `dart test` → all pass.

- [ ] **Step 5: Token script.** `tool/make_token.sh` (`#!/bin/sh`, `set -eu`, executable, paths relative to its own location). If `protocol/lib/token.dart` exists, print `token exists` and exit 0. Otherwise write:
```dart
// Generated by tool/make_token.sh. Do not commit.
const String kToken = '<output of: openssl rand -hex 32>';
```
Check: run it twice; the second run prints `token exists`. `grep -cE "^const String kToken = '[0-9a-f]{64}';$" protocol/lib/token.dart` → `1`. `git status --short` doesn't list the file.

- [ ] **Step 6: Entry point** `receiver/bin/receiver.dart`, `main(List<String> args)`:
  - `args.single` is the destination folder.
  - Start `startReceiver(destDir: Directory(args.single), token: kToken, log: log)`, where `log` writes `<DateTime.now().toIso8601String()> <message>` to stdout.
  - Then call `advertise(port: server.port)` and forward each line of its stdout and stderr as `dns-sd: <line>`.
  - When dns-sd exits, log its exit code and `exit(1)` so launchd restarts the job.
  - On SIGTERM, kill dns-sd and `exit(0)`.

  Check:
  1. Run `dart run bin/receiver.dart <scratchpad dir>` in the background.
  2. `curl -sS -X PUT --data-binary @<any file> -H "Authorization: Bearer <token>" http://127.0.0.1:8765/upload/check.jpg` → `saved`.
  3. The output shows `dns-sd: … Name now registered and active` and `saved check.jpg (<n> bytes)`.
  4. Stop the receiver.

- [ ] **Step 7: `receiver/install.sh`** (`#!/bin/bash`, `set -euo pipefail`, executable; exits with a message when run as root):
  1. `../tool/make_token.sh`, `dart pub get`, `mkdir -p ~/.local/bin ~/Library/Logs`, `dart compile exe bin/receiver.dart -o ~/.local/bin/screensync-receiver`.
  2. Write the plist to a temp file, with absolute paths:
     - Label `dev.screensync.receiver`
     - ProgramArguments `[$HOME/.local/bin/screensync-receiver, $HOME/Pictures/Phone Screenshots]`
     - UserName `$(id -un)`
     - RunAtLoad and KeepAlive `true`
     - StandardOutPath and StandardErrorPath `$HOME/Library/Logs/screensync.log`

     Check it with `plutil -lint`.
  3. `sudo install -m 644 -o root -g wheel <tmp> /Library/LaunchDaemons/dev.screensync.receiver.plist`, then `sudo launchctl bootout system/dev.screensync.receiver 2>/dev/null || true`, `sleep 1`, `sudo launchctl bootstrap system /Library/LaunchDaemons/dev.screensync.receiver.plist`.

  Re-running the script is how the receiver gets updated.

- [ ] **Step 8: Install and verify.** Ask the user to run `receiver/install.sh` in their own Terminal window; sudo asks for the Mac password. Then check:
  - `launchctl print system/dev.screensync.receiver | grep -m1 'state ='` → `state = running`
  - `grep 'Name now registered and active' ~/Library/Logs/screensync.log` → a match, and the log contains no `-65570`
  - The Step 6 `curl`, now against the daemon → `saved`. `cmp <file> ~/Pictures/Phone\ Screenshots/check.jpg` → no output. Then delete `check.jpg`.

  If the write fails with `Operation not permitted`, stop and report it: macOS privacy controls are blocking the folder.

- [ ] **Step 9: README.md:**
  - what this is, in two lines
  - Mac install and update: `receiver/install.sh`
  - Mac uninstall: `sudo launchctl bootout system/dev.screensync.receiver; sudo rm /Library/LaunchDaemons/dev.screensync.receiver.plist; rm ~/.local/bin/screensync-receiver`
  - files land in `~/Pictures/Phone Screenshots`; the log is `~/Library/Logs/screensync.log`

- [ ] **Step 10: Commit.** `git add tool receiver README.md && git commit -m "receiver: Bonjour, entry point and launchd daemon install"`

---

### Task 3: App — project, sent list, last address, files to send

**Files:**
- Create: `app/` via `flutter create --org dev.screensync --project-name screensync --platforms android app`; then `app/lib/src/sent_list.dart`, `app/lib/src/last_address.dart`, `app/lib/src/scanner.dart`
- Modify: `app/pubspec.yaml`
- Delete: `app/test/widget_test.dart`
- Test: `app/test/sent_list_test.dart`, `app/test/last_address_test.dart`, `app/test/scanner_test.dart`

**Interfaces:**
- Produces:
  - `class SentList { static Future<SentList> load(File file); bool contains(String name); int get length; Future<void> add(String name); }`
  - `class LastAddress { LastAddress(this.file); final File file; Future<Uri?> read(); Future<void> write(Uri base); }`
  - `String fileName(File f)`: the part after the last `/`
  - `const Duration kMinAge = Duration(seconds: 2);`
  - `Future<List<File>> filesToSend(Directory dir, bool Function(String name) isSent, DateTime now)`

- [ ] **Step 1: Create the project and set its dependencies.**
  - Run the `flutter create` command above from the repo root.
  - In `app/pubspec.yaml`, set the runtime dependencies from Global Constraints (`screensync_protocol: {path: ../protocol}`), and the dev_dependencies `flutter_test` (sdk), `flutter_lints: ^6.0.0` and `screensync_receiver: {path: ../receiver}`.
  - Delete `test/widget_test.dart`.
  - Check: `cd app && flutter pub get` succeeds.

- [ ] **Step 2: Write the failing tests** (a temp dir per test)

```dart
// sent_list_test.dart
test('missing file → empty')       // length 0; contains('a.jpg') false
test('add persists across loads')  // add('a.jpg'), add('Shot 1 #ä.png'); reload → both contained, length 2;
                                   // file text == 'a.jpg\nShot 1 #ä.png\n'
test('ignores blank lines')        // file 'a.jpg\n\n\nb.jpg\n' → length 2

// last_address_test.dart
test('missing file → null')
test('round-trips')                // write(Uri.parse('http://192.168.1.23:8765')); read() == that Uri
test('garbage → null')             // 'not a url' → null; 'http://:8765' → null

// scanner_test.dart — helper touch(name, age) creates the file with lastModified = now - age
test('missing folder → empty list')
test('oldest first; skips dotfiles, fresh files, sent names, folders')
  // old.jpg 3 d, mid.jpg 1 h, sent.jpg 2 h, .pending-1-x.jpg 1 h, .trashed-1-y.jpg 1 h, fresh.jpg 1 s, folder sub/
  // isSent: (n) => n == 'sent.jpg'
  expect(result.map(fileName), ['old.jpg', 'mid.jpg']);
test('same modified time → by name')  // b.jpg and a.jpg, same mtime → ['a.jpg', 'b.jpg']
test('fileName')                      // fileName(File('/x/y/Shot 1.png')) == 'Shot 1.png'
```

- [ ] **Step 3: Run them and watch them fail.** `flutter test` → compile errors.

- [ ] **Step 4: Implement the three files.**
  - `SentList.add` appends `"$name\n"` with `FileMode.append, flush: true` and updates its in-memory set.
  - `LastAddress.read` returns the Uri only when the scheme is `http`, the host is non-empty and a port is present.
  - `filesToSend` lists the folder without following links and keeps only `File` entities. It applies the skips, then sorts by modified time and then by name. A missing folder returns `[]`.

- [ ] **Step 5: Run.** `flutter test && flutter analyze` → all pass; `No issues found!`

- [ ] **Step 6: Commit.** `git add app && git commit -m "app: sent list, last address and the files-to-send scan"`

---

### Task 4: App — uploader

**Files:**
- Create: `app/lib/src/uploader.dart`
- Test: `app/test/uploader_test.dart`, `app/test/end_to_end_test.dart`

**Interfaces:**
- Consumes: the protocol constants; `fileName` (Task 3); `startReceiver` (Task 1, in tests only).
- Produces:
  - `enum UploadOutcome { saved, failed, networkError }`
  - `class Uploader { Uploader({required String token, Duration connectTimeout = const Duration(seconds: 3), Duration fileTimeout = const Duration(seconds: 60)}); Future<UploadOutcome> upload(Uri base, File file); void close(); }`

- [ ] **Step 1: Write the failing tests**

`uploader_test.dart` uses a stub `HttpServer` on loopback (port 0). It records the method, `uri.pathSegments`, the headers and the body, and answers with a configurable status and body.
```dart
test('sends name, token, size and date; 200 saved → saved')
  // file 'Shot 1 #ä%.png', 500 bytes, lastModified 1700000000000
  expect(outcome, UploadOutcome.saved);
  expect(seen.method, 'PUT');
  expect(seen.segments, ['upload', 'Shot 1 #ä%.png']);
  expect(seen.headers['authorization'], 'Bearer t0k');
  expect(seen.headers['content-length'], '500');
  expect(seen.headers['x-taken-at'], '1700000000000');
  expect(seen.body, bytes);
test('401 → failed')
test('200 without "saved" → failed')
test('nothing listening → networkError')            // bind, note the port, close, then upload
test('connection dropped mid-body → networkError')  // ServerSocket that destroys the socket after its first chunk; 2 MB file
test('missing local file → failed')                 // File('<tmp>/gone.jpg'); the stub received no request
```

`end_to_end_test.dart` runs against the real receiver: `startReceiver(destDir: <tmp>/dest, token: 't0k', port: 0, address: InternetAddress.loopbackIPv4, log: (_) {})`.
```dart
test('files arrive byte-identical, with the same name and date')
  // 'Screenshot_2026-11-20-18-30-12-123_com.android.chrome.jpg' and 'Shot 1 #ä%.png', 200 KB of random bytes each,
  // lastModified 1700000000000 and 1700000100000 → every upload is saved; bytes equal; dest lastModified ms equal
test('wrong token → failed, nothing written')
```

- [ ] **Step 2: Run them and watch them fail.** `flutter test test/uploader_test.dart test/end_to_end_test.dart` → compile errors.

- [ ] **Step 3: Implement `Uploader`.**
  - URL: `base.replace(pathSegments: [kUploadSegment, fileName(file)])`. Set `contentLength` to the file's length and stream `file.openRead()`.
  - Outcomes: `saved` only for status 200 with body `saved`. Any other response → `failed`. A `FileSystemException` → `failed`. `SocketException`, `HttpException` or `TimeoutException` → `networkError`.
  - Timeouts: `connectTimeout` goes on `HttpClient.connectionTimeout`; the whole upload is wrapped in `.timeout(fileTimeout)`.

- [ ] **Step 4: Run.** `flutter test && flutter analyze` → all pass.

- [ ] **Step 5: Commit.** `git add app && git commit -m "app: uploader, tested against the real receiver"`

---

### Task 5: App — sync runner

**Files:**
- Create: `app/lib/src/sync_runner.dart`
- Test: `app/test/sync_runner_test.dart`

**Interfaces:**
- Consumes: `SentList`, `LastAddress`, `fileName` (Task 3); `UploadOutcome` (Task 4).
- Produces:
```dart
enum SyncEnd { done, macNotFound, connectionLost }

class SyncResult {
  const SyncResult({required this.end, required this.total, required this.sent, required this.failed});
  final SyncEnd end;
  final int total, sent, failed;
  String get message;
}

class SyncRunner {
  SyncRunner({required Future<Uri?> Function() discover,
              required Future<UploadOutcome> Function(Uri base, File file) upload,
              required SentList sentList,
              required LastAddress lastAddress});
  Future<SyncResult> run(List<File> files, {void Function(int current, int total)? onProgress});
}
```
`message`, exact copy:
- total 0 → `Nothing to sync`
- `macNotFound` → `Mac not found`
- `connectionLost` → `Sent $sent of $total, stopped: connection lost`
- `done` → `Sent $sent`, or `Sent $sent, failed $failed` when `failed > 0`

- [ ] **Step 1: Write the failing tests.** Fakes and fixtures:
  - `discover` returns a fixed `Uri?` and counts its calls.
  - `upload` returns outcomes from a list, in order, and records each `(base, fileName)`.
  - `SentList` and `LastAddress` are the real ones, on temp files.
  - Files are `File('<tmp>/<name>')` and don't need to exist.
```dart
test('no files → Nothing to sync; discover not called')
test('all saved → marked, address remembered, progress reported')
  // 3 files → message 'Sent 3'; all in sentList; lastAddress.read() == base; progress == [(1, 3), (2, 3), (3, 3)]
test('Bonjour finds nothing → the last address is used')   // discover → null, lastAddress holds X → uploads went to X
test('nothing found, no last address → Mac not found')      // no upload calls
test('a failed file is skipped and stays unsent')           // [saved, failed, saved] → 'Sent 2, failed 1'; 2nd not in sentList
test('connection lost mid-run stops, keeps earlier marks')  // [saved, networkError, saved]
                                                            // → 'Sent 1 of 3, stopped: connection lost'; exactly 2 upload calls
test('unreachable from the first file → Mac not found')     // [networkError] → 'Mac not found'; lastAddress not written
```

- [ ] **Step 2: Run them and watch them fail.** `flutter test test/sync_runner_test.dart` → compile errors.

- [ ] **Step 3: Implement `SyncRunner.run`:**
```
if files is empty → done (total 0), without calling discover
base = await discover() ?? await lastAddress.read();   null → macNotFound
for i in 0 until n:
  onProgress(i + 1, n); outcome = await upload(base, files[i])
  saved        → await sentList.add(fileName(files[i])); sent++; after the first saved file: await lastAddress.write(base)
  failed       → failed++
  networkError → return (sent == 0 && failed == 0) ? macNotFound : connectionLost
return done
```

- [ ] **Step 4: Run.** `flutter test && flutter analyze` → all pass.

- [ ] **Step 5: Commit.** `git add app && git commit -m "app: sync runner"`

---

### Task 6: App — Bonjour finder, the screen, Android setup (checked on the emulator)

**Files:**
- Create: `app/lib/src/bonjour_finder.dart`, `app/lib/src/home_screen.dart`
- Modify: `app/lib/main.dart`, `app/android/app/src/main/AndroidManifest.xml`
- Test: `app/test/bonjour_finder_test.dart`

**Interfaces:**
- Consumes: Tasks 3–5; `kToken` (Task 2); `kServiceType`.
- Produces:
  - `Uri? macUri(List<String> hostAddresses, int port)`: `http` with the first IPv4 address, else the first IPv6 one, else `null`; entries that don't parse are skipped
  - `Future<Uri?> discoverMac({Duration timeout = const Duration(seconds: 3)})`: never throws
  - `const String kScreenshotsDir = '/storage/emulated/0/DCIM/Screenshots';` in `home_screen.dart`

- [ ] **Step 1: Write the failing tests** (`bonjour_finder_test.dart`)

```dart
test('prefers IPv4', () => expect(macUri(['fe80::1', '192.168.1.23'], 8765), Uri.parse('http://192.168.1.23:8765')));
test('IPv6 only', () => expect(macUri(['fd00::5'], 8765).toString(), 'http://[fd00::5]:8765'));
test('skips garbage', () => expect(macUri(['', 'nonsense', '10.0.0.7'], 8765), Uri.parse('http://10.0.0.7:8765')));
test('nothing → null', () => expect(macUri([], 8765), isNull));
```

- [ ] **Step 2: Run them and watch them fail.** `flutter test test/bonjour_finder_test.dart` → compile errors.

- [ ] **Step 3: Implement `macUri` and `discoverMac`.** `discoverMac` uses bonsoir 7:
  1. Create `BonsoirDiscovery(type: kServiceType)`, `await initialize()`, and listen to `eventStream`.
  2. On `BonsoirDiscoveryServiceFoundEvent`, call `event.service.resolve(discovery.serviceResolver)`.
  3. On `BonsoirDiscoveryServiceResolvedEvent`, finish with `macUri(event.service.hostAddresses, event.service.port)` when it isn't null.
  4. `await start()`, then return the first result, or `null` after `timeout`.

  Always call `stop()`. Any exception returns `null`.

- [ ] **Step 4: Run.** `flutter test` → all pass.

- [ ] **Step 5: The screen.** `main.dart` runs a `MaterialApp` titled `Screenshot Sync` with `HomeScreen`. `HomeScreen` is a stateful widget that observes the app lifecycle:
  - **Without all-files access** (`Permission.manageExternalStorage.isGranted` is false): the text `Needs access to all files` and a button `Allow file access`. The button calls `Permission.manageExternalStorage.request()`, then refreshes.
  - **With access:** large text `$n not synced`, a `Sync` button (disabled during a run), and a status line under it (empty at first). If listing the folder throws, the status reads `Can't read $kScreenshotsDir`.
  - **Refresh** (recount with `filesToSend`): at start, on `AppLifecycleState.resumed`, and after each run.
  - **Sync:**
    1. Call `WakelockPlus.enable()`.
    2. Run `SyncRunner(discover: discoverMac, upload: uploader.upload, …).run(await filesToSend(Directory(kScreenshotsDir), sentList.contains, DateTime.now()), onProgress: …)`. On progress, the status reads `Sending $current of $total…`.
    3. When it finishes, the status is `result.message`.
    4. Finally, call `WakelockPlus.disable()` and `uploader.close()`.
  - **State files:** `sent.txt` and `last_mac.txt` in `getApplicationSupportDirectory()`.

- [ ] **Step 6: Manifest.**
  - Add the `INTERNET` permission; Flutter's template only has it in the debug and profile manifests.
  - Add `MANAGE_EXTERNAL_STORAGE` with `tools:ignore="ScopedStorage"`, and declare `xmlns:tools`.
  - On `<application>`, set `android:label="Screenshot Sync"` and `android:usesCleartextTraffic="true"`.

- [ ] **Step 7: Build.** `flutter analyze && flutter test && flutter build apk --debug` → no issues, all tests pass, `✓ Built build/app/outputs/flutter-apk/app-debug.apk`.

- [ ] **Step 8: Check on the emulator.** The daemon from Task 2 must be running. Use `-s <id>` from `$ADB devices`. The emulator can't see Bonjour through its NAT, so this check exercises the last-address fallback; `10.0.2.2` is the Mac.
```bash
$ADB install -r build/app/outputs/flutter-apk/app-debug.apk
$ADB shell appops set --uid dev.screensync.screensync MANAGE_EXTERNAL_STORAGE allow
$ADB shell mkdir -p /sdcard/DCIM/Screenshots
$ADB shell screencap -p /sdcard/DCIM/Screenshots/Screenshot_e2e_1.png
$ADB shell run-as dev.screensync.screensync sh -c 'mkdir -p files && echo http://10.0.2.2:8765 > files/last_mac.txt'
$ADB shell am start -n dev.screensync.screensync/.MainActivity
```
  Read the screen with `$ADB exec-out screencap -p > <scratchpad>/screen.png`. Then:
  1. The screen shows `1 not synced`.
  2. Tap `Sync`; find its bounds with `$ADB shell uiautomator dump /sdcard/ui.xml && $ADB shell cat /sdcard/ui.xml`. About 5 s later it shows `Sent 1`.
  3. `cmp <($ADB exec-out cat /sdcard/DCIM/Screenshots/Screenshot_e2e_1.png) ~/Pictures/Phone\ Screenshots/Screenshot_e2e_1.png` → no output.
  4. Tap `Sync` again → `Nothing to sync`.
  5. `$ADB shell run-as dev.screensync.screensync cat files/sent.txt` → `Screenshot_e2e_1.png`.
  6. Delete the test file from `~/Pictures/Phone Screenshots`.

- [ ] **Step 9: Commit.** `git add app && git commit -m "app: Bonjour finder, sync screen and Android setup"`

---

### Task 7: On the real phone

**Files:**
- Modify: `README.md` (phone section). Change `app/lib/src/home_screen.dart` and the spec only if the folder turns out to be different.

- [ ] **Step 1: Connect.** Ask the user to plug in the Xiaomi with USB debugging and "Install via USB" turned on. `$ADB devices -l` → the phone is listed.

- [ ] **Step 2: Check the folder.**
  - `$ADB -s <phone> shell getprop ro.build.version.release`.
  - `$ADB -s <phone> shell ls /sdcard/DCIM/Screenshots | tail -3` → screenshot files.
  - If that folder is empty or missing, look in `/sdcard/Pictures/Screenshots`. If they're there, change `kScreenshotsDir` and the spec, rerun `flutter test`, and commit.

- [ ] **Step 3: Install the release build.** `flutter build apk --release && $ADB -s <phone> install -r build/app/outputs/flutter-apk/app-release.apk` → `Success`.

- [ ] **Step 4: First sync (the user, on home Wi-Fi).**
  1. The user opens Screenshot Sync, taps `Allow file access`, turns the access on and goes back.
  2. The screen shows `N not synced`, where N = `$ADB -s <phone> shell ls /sdcard/DCIM/Screenshots | wc -l`.
  3. The user taps `Sync`. A fresh install has no `last_mac.txt`, so `Sent N` proves Bonjour works on the real network.
  4. `ls ~/Pictures/Phone\ Screenshots | wc -l` → N.

  If it says `Mac not found`, use superpowers:systematic-debugging. Check first:
  - the log contains `Name now registered and active`
  - phone and Mac are on the same network, not a guest network
  - `dns-sd -B _screensync._tcp` on the Mac lists `screensync`

- [ ] **Step 5: Everyday cases (the user).**
  1. New screenshot → Sync → `Sent 1`.
  2. Wi-Fi off, new screenshot → Sync → `Mac not found`.
  3. Wi-Fi back on → Sync → `Sent 1`.

- [ ] **Step 6: README phone section.**
  - Build and install with `flutter build apk --release` and `adb install -r …/app-release.apk`.
  - Never use `flutter install`: it uninstalls first and wipes the sent list.
  - On first launch, allow file access.
  - Uninstalling the app forgets what was sent.

- [ ] **Step 7: Commit.** `git add README.md app docs && git commit -m "docs: phone setup"`
