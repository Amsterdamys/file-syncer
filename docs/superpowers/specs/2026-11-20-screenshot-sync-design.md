# Screenshot Sync — design

Date: 2026-11-20 · Size: small · Approach A, approved in conversation

## Intent

One tap on the phone copies every screenshot the Mac hasn't received yet from the
Xiaomi (Android) to the MacBook (M1, macOS) over home Wi-Fi. A personal tool for one
person: one button, no settings, hardcoded paths.

## Goals

- An Android app (Flutter) with one screen: how many screenshots are unsent, a **Sync**
  button, and a status line.
- Sync sends every file in `/storage/emulated/0/DCIM/Screenshots` that is not on the
  phone's sent list.
- The phone's sent list is the only truth. A file goes on it only after the Mac replies
  "saved", and is never sent again. What the Mac folder holds doesn't matter.
- Anything unsent (Mac unreachable, transfer cut, file rejected) goes out on the next tap.
- No IP address anywhere in code or config: the phone finds the Mac on the Wi-Fi itself.

## Non-goals

- Background or automatic sync, watching for new files, streaming.
- Sync over mobile data or the internet; any cloud service.
- Two-way sync, deletions on either side, mirroring Mac-side deletions.
- Settings screen, several Macs or folders, iOS.
- HTTPS (see Security).

## Anti-goals

- A file marked as sent that isn't fully on the Mac.
- The user's Mac password stored on the phone.
- Anything that has to be reconfigured when the router gives the Mac a new IP.

## Constraints

- Phone: Xiaomi, Android (version not checked yet), app sideloaded over USB.
- Mac: M1, macOS 27.0.1, application firewall off. Flutter 3.47.6, Dart 3.13.5,
  Android SDK (platforms 33–36), JDK 21. Port 8765 free; `/usr/bin/dns-sd` present.
- Both devices on the same home Wi-Fi when syncing.

## Approaches

- **A. Small Dart receiver on the Mac, phone uploads over HTTP, Mac found via Bonjour —
  picked.** Clear "saved" reply for the sent rule, Mac password stays off the phone,
  independent of the Mac's IP.
- **B. Upload through macOS's built-in SFTP (Remote Login) — rejected.** Mac login stored
  in the app, SSH open on every network the Mac joins, success has to be inferred from
  file size.
- Dropped earlier: continuous background sync (the user switched to a button; Xiaomi's
  battery manager kills background apps anyway), Syncthing (continuous folder mirror,
  not phone-remembered one-tap), Mac pulling over ADB (wireless debugging is fragile, no
  button on the phone), cloud folders (accounts, slower, not needed on one Wi-Fi).

## Design

### Finding the Mac

- The receiver registers service type `_screensync._tcp` on port 8765 with macOS Bonjour
  by running `/usr/bin/dns-sd -R screensync _screensync._tcp local 8765` as a child
  process for as long as it runs.
- On Sync, the app browses for `_screensync._tcp` with Android's built-in service
  discovery (NsdManager, through a Flutter plugin) and resolves it to IP + port, with a
  timeout of about 3 s.
- The app keeps the last address that worked. If discovery finds nothing, it tries that
  address. If both fail, it shows "Mac not found" and marks nothing.

### Sending one file

- `PUT http://<ip>:8765/upload/<filename>`, body = the raw file bytes streamed from disk.
- Headers: `Authorization: Bearer <token>`, `Content-Length: <size>`,
  `X-Taken-At: <file modified time, ms since epoch>`.
- The receiver:
  1. replies 401 without the right token;
  2. keeps only a bare filename (rejects `/`, `\`, `..`, a leading dot, empty names);
  3. writes the bytes to `<name>.part` in the destination folder;
  4. if the byte count equals `Content-Length`: renames to `<name>` (overwriting a file of
     the same name), sets its modified time to `X-Taken-At`, replies `200 saved`;
  5. otherwise deletes the `.part` file and replies with an error.
- The app: on `200` with body `saved` it appends the filename and a newline to the sent
  list and flushes it. Any other outcome leaves the file unsent (a stray HTTP server at
  an old address answering 200 must not count).

### One Sync run

- List the regular files in the screenshots folder. Skip:
  - names starting with `.` (Android writes in-progress screenshots as `.pending-…` and
    trashed ones as `.trashed-…`);
  - files modified less than 2 s ago (may still be being written);
  - names already on the sent list.
- Send the rest one at a time, oldest first.
- Connection-level failure (can't connect, connection drops mid-file): stop the run.
  A per-file failure (the Mac rejects it, or the file vanished from the phone after the
  list was taken): count it as failed and go on with the next file.
- The screen stays on while a run is in progress.
- Status line: "N not synced" on open and on return to the app, "Sending i of N…",
  "Sent N", "Nothing to sync", "Mac not found", "Sent i of N, stopped: connection lost",
  "Sent i, failed k".

### Phone storage

- Read access through "All files access" (`MANAGE_EXTERNAL_STORAGE`), granted once on
  first launch. Fine for a sideloaded app, and lets plain `dart:io` list the folder.
- Sent list: `sent.txt` in the app's private storage, one filename per line.
- Updates must be installed with `adb install -r`, which keeps the app's data.
  `flutter install` uninstalls first and would wipe the list. Uninstalling or clearing
  the app's data wipes it too; the next tap then re-sends everything, and the Mac
  overwrites files with the same names.

### Mac side

- Destination: `~/Pictures/Phone Screenshots`, created if missing.
- Receiver: Dart, built with `dart compile exe` into a single binary.
- Runs as a launchd **daemon** (`/Library/LaunchDaemons`, `UserName` = the user so the
  files belong to them, `RunAtLoad`, `KeepAlive`), logging to
  `~/Library/Logs/screensync.log`. Not a login agent: registering a Bonjour service
  needs Local Network access, which macOS grants launchd daemons automatically but not
  agents (Apple TN3179). Installing it asks for the Mac password once. When the job
  stops, launchd also stops the `dns-sd` child (same process group).

### Security

- Plain HTTP on the home network: Wi-Fi encryption protects the traffic.
- One random token, generated once, compiled into both programs and kept out of version
  control. It stops other devices on the same network (including public Wi-Fi the Mac
  joins) from writing into the folder.

### Code layout

- `protocol/` — constants both sides must agree on, plus the generated token.
- `receiver/` — the Dart receiver and its install script (writes the launchd plist).
- `app/` — the Flutter app (Android only).
- `tool/` — the token generator.
- `docs/` — this design and the plan.

## Check first during the build

- The Xiaomi's screenshot folder really is `DCIM/Screenshots` (look over adb once the
  phone is plugged in).
- macOS local network privacy: settled by running as a daemon (accepting TCP is never
  gated; Bonjour registration is, except for daemons). Confirm the log shows `dns-sd`'s
  "Name now registered and active".
- Android local network permission: required only for apps targeting Android 17
  (API 37) and later. The app keeps Flutter's default targetSdk 36.
- The phone sees the Bonjour service on the home router; if not, the last-address
  fallback covers it once one sync has worked.

## Left to the builder

- Which Flutter plugins (discovery, permission, keep-screen-on), exact timeouts, screen
  layout details, package name, how the token file is generated.
