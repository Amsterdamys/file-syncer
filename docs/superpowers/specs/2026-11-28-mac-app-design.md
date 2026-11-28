# Screenshot Sync for Mac — design

Date: 2026-11-28 · Size: project · Approach A, picked in conversation

Extends `2026-11-20-screenshot-sync-design.md` (the base design). Anything not mentioned
here stays as the base design says. It replaces the unapproved draft
`2026-11-22-documents-and-notifications-design.md`, which is deleted.
"(my call)" marks decisions the user hasn't seen yet.

## Intent

The Mac side of Screenshot Sync is an invisible background service with a fixed folder.
The user wants a normal Mac application instead: it keeps receiving in the background,
and opening it shows a window where they choose the folder and choose whether
screenshots are saved automatically or only after they agree. They also reported that
the phone app seems to hang when the Mac can't be reached; that gets fixed here, because
the phone app changes anyway.

## Goals

1. A Mac app, "Screenshot Sync", that receives screenshots whether or not its window is
   open, and opens like any other app.
2. The window lets the user choose the folder screenshots are saved to. The default is
   `~/Documents/phone-screenshots`.
3. The window has a setting with two choices: **Save automatically**, or **Ask me first**.
   With "Ask me first", a pop-up on the Mac asks before anything is saved.
4. After each Sync that saved something, one notification. Clicking it opens Finder with
   exactly those files selected. (Asked for on 2026-11-22.)
5. On the phone, a Sync always says what it is doing and always ends with a result. When
   the Mac can't be reached it ends within about 10 seconds.

## Non-goals

- A list, gallery or history of received screenshots inside the app.
- Accepting some files of a request and refusing others. Thumbnails in the request.
- Moving files that are already saved: not when the folder changes, and not the one
  screenshot left in `~/Pictures/Phone Screenshots`.
- Several phones, several folders, sending from the Mac to the phone.
- App Store, notarization, Windows, Linux.

## Anti-goals

- **Hidden directories** (the user's rule). A screenshot is only ever in the chosen
  folder.
- With "Ask me first": a file saved before the user clicked **Save**.
- A file marked as sent on the phone that isn't fully on the Mac (base design).
- The phone screen showing nothing, or "Sending…", while nothing is happening.

## Constraints (checked on this Mac)

- macOS 27.0.1, Flutter 3.47.6, Xcode installed. Flutter lists macOS as a build target.
- **No code-signing certificate.** The app is signed "to run locally" (ad hoc).
- **Announcing the Mac on the Wi-Fi needs the Local Network permission** when an app
  does it. Apple's note TN3179 says that:
  - every Bonjour operation needs it, and background services started by the system are
    exempt, which is why the receiver is one today;
  - accepting incoming connections never needs it;
  - macOS remembers the choice by the app's code signature, and apps without an
    Apple-issued certificate are "a challenge".
- `~/Documents` is privacy-protected. An app can ask for access; today's service can't.
- Notifications need an app running in the user's login session.

## Approaches

- **A. One Flutter app that does the receiving itself — picked.** The receiving code and
  its tests move into the app unchanged, and the "ask first" change is made in one
  language on both sides. A few Mac-specific pieces need plugins or a little Swift.
- **B. One native Swift app — not picked.** Best fit with macOS, lighter in the
  background, but the receiving code is rewritten and retested in a second language.
- **C. Keep the service and put a window app in front of it — rejected.** The service
  can't write to Documents or show a pop-up, so every request would cross between two
  programs, and there would be two installs.
- Also considered: LocalSend's Mac app as the receiver. The user wants their own app.

## Design

### The app

- "Screenshot Sync", installed in `/Applications` (my call). Same artwork as the phone
  icon, in the Mac's rounded-square style.
- It does everything the service does today: listens on port 8765, announces
  `_screensync._tcp`, checks the token, writes files the same way.
- **Background.** Closing the window doesn't quit the app. While the window is closed,
  the app has no Dock icon; a menu bar icon shows it is running (my call). The menu has
  **Open Screenshot Sync**, **Show folder** and **Quit**.
- Opening the app again (Spotlight, Launchpad, Finder, the menu bar) shows the window.
- **Start at login** is a checkbox in the window, on by default (my call). Started at
  login, the app shows no window.
- The App Sandbox is off (my call): the app writes to any folder the user picks, and
  the App Store is a non-goal.
- When the app isn't running, the phone says "Mac not found".
- Today's background service is removed. Its files leave the repo unless the fallback
  in "Risks" needs them.

### The window

One small window, no tabs:

```
┌─ Screenshot Sync ─────────────────────────────────────┐
│                                                       │
│  Save to                                              │
│  ~/Documents/phone-screenshots                        │
│  [ Change… ]  [ Show in Finder ]                      │
│                                                       │
│  When the phone sends screenshots                     │
│   (•) Save automatically                              │
│   ( ) Ask me first                                    │
│                                                       │
│  [✓] Start at login                                   │
│                                                       │
│  Ready. Last received: 3 screenshots, today 14:09     │
└───────────────────────────────────────────────────────┘
```

- **Change…** opens the standard folder chooser. The choice takes effect at once and is
  remembered.
- **Save automatically** is the default (my call): it is what happens today.
- The last line is a status line (my call). It shows one of:
  - "Ready." plus the last arrival, if there was one;
  - "Receiving 2 of 5…";
  - a problem, with what to do about it:
    - the phone can't find the Mac because Local Network access is off;
    - the folder can't be written to;
    - port 8765 is taken.
- Settings are changed only here.

### Saving

- The folder is created if it's missing.
- Files are written as today: under a temporary name ending in `.part` in the same
  folder, renamed when complete, same-name files replaced, the date set to when the
  screenshot was taken.
- Leftover temporary files are cleaned up at startup, but only the app's own (my call).
  Today's receiver deletes every `.part` file in the folder, which would hit other apps'
  files in a folder like Downloads.
- A transfer where nothing has arrived for 10 seconds is dropped on the Mac too (my
  call), so a stuck upload can't leave "Receiving…" on screen or block the next request.
- If the folder can't be used (deleted and not creatable, drive unplugged, access
  refused), the Mac refuses the whole Sync before any file is sent. The phone shows
  "The Mac can't save files", the status line says why, and nothing is marked as sent.

### A Sync, step by step

The phone now asks before it sends. "The request" below is that question: how many
screenshots and their total size.

1. The phone finds the Mac, as today.
2. The phone sends the request.
3. The Mac answers:
   - **Save automatically:** yes, at once.
   - **Ask me first:** "asking", at once, and shows the pop-up. The phone waits and
     keeps checking. The Mac answers yes or no when the user clicks.
   - Folder unusable: no, with that reason.
4. On yes, the phone sends the files one by one, as today. A file goes on the sent list
   only after the Mac says "saved" (unchanged).
5. The phone tells the Mac the Sync is over. The Mac shows the notification.

The Mac accepts files only as part of a request it said yes to (my call). This holds in
both modes, so an out-of-date phone app can't get around "Ask me first".

### The pop-up ("Ask me first")

```
┌───────────────────────────────────────────┐
│  [icon]  Your phone wants to send         │
│          3 screenshots (4.2 MB)           │
│                                           │
│                  [ Decline ]  [ Save ]    │
└───────────────────────────────────────────┘
```

- It is the app's own small window, not a notification (my call). A notification can
  disappear after a few seconds or be silenced by Focus; this stays until answered.
- It appears above other windows, also when the main window is closed.
- **Save:** the files arrive in the chosen folder, then the usual notification.
- **Decline:** nothing is transferred. The phone shows "Declined on the Mac".
- Declined screenshots stay unsent on the phone, so the next Sync asks about them again,
  together with anything new (my call). There is no "never ask about these again".
- If nobody answers within 60 seconds (my call), the phone stops waiting and shows
  "No answer on the Mac"; the pop-up closes. Nothing is marked as sent.
- If the phone goes away while the pop-up is open, the pop-up closes.
- One request at a time. What a second request does while one is open is the builder's
  choice.

### The notification

- One per Sync that saved at least one file, in both modes:
  - 1 file: "Screenshot received", with the file name.
  - N files: "N screenshots received", with the folder's name.
- Click: Finder opens the folder with exactly those files selected. Files deleted or
  moved since are skipped. It works when the window is closed.
- A Sync cut off halfway still gets its notification, for the files that arrived.
- If notifications are turned off for the app, files are still saved and the status line
  still shows the last arrival.

### The phone app

**The reported hang.** Traced in the code and measured with the same network settings:

| The Mac is… | Today |
|---|---|
| not announcing itself | 3 s with an empty status line |
| silent at its last address | 3 s more showing "Sending 1 of N…", then "Mac not found" |
| answered for by something that accepts the connection and never replies | up to 60 s on "Sending 1 of N…", twice if two addresses are tried, then "Mac not found" |

Which of these the user hit is not known yet (asked). The changes below cover all three.

- The status line says "Looking for the Mac…" as soon as Sync is tapped.
- "Sending i of N…" appears only once the Mac has said yes to the request.
- The request must get its first answer within 5 seconds (my call). If not: "Mac not
  found".
- While sending, the limit is no longer 60 seconds per file. A transfer where nothing
  has moved for 10 seconds (my call) ends the run with "Sent i of N, stopped:
  connection lost". Large files on slow Wi-Fi are no longer cut off.
- New status lines:
  - "Looking for the Mac…"
  - "Waiting for an answer on the Mac…"
  - "Declined on the Mac"
  - "No answer on the Mac"
  - "The Mac can't save files"
- Everything else on the phone stays: one button, the sent list, the last address.
- The update is installed with `adb install -r`, which keeps the sent list.

### Permissions, first run

macOS asks three times, each once:

1. Local Network, when the app first announces itself.
2. Notifications, at first launch.
3. Access to Documents, when the app first uses a folder inside it.

Because the app is signed to run locally, macOS may ask for Local Network and Documents
again after the app is rebuilt.

### Install

`mac/install.sh` (my call):
- removes today's background service; this asks for the Mac password, for the last time;
- builds the app, puts it in `/Applications` and starts it.

Running it again updates the app.

### Code layout

- `protocol/` — what both sides agree on, now including the request.
- `receiver/` — stays a Dart library: the upload endpoint plus the request handling. Its
  command-line entry point and its install script go away.
- `mac/` — the new Flutter app for macOS (my call on the name).
- `app/` — the phone app.
- `README.md` — the Mac section is rewritten for the app.

## Left to the builder

- Flutter plugins versus a little Swift for the menu bar icon, the pop-up window, start
  at login, notifications, and selecting files in Finder.
- The exact messages of the request and its answers, and how the phone keeps checking.
- How Bonjour is announced from the app.
- Where the settings are stored (the standard place for app preferences).
- Exact layout, sizes and wording details of the window and pop-up beyond the sketches.

## Risks to check first

Before the real work, a throwaway app signed the same way checks, on this Mac:

1. **Local Network.** After "Allow", the phone finds the Mac; it still does after the
   app is quit and reopened, and when started at login. If not, in this order:
   - the user creates a free Apple Development certificate in Xcode (their decision),
     and the app is signed with it;
   - or today's service stays, reduced to announcing the Mac, while the app does the
     rest. Accepting connections needs no permission.
2. **Notifications** arrive from an app signed this way, and a click reaches the app.
   Same first fallback.
3. **Documents.** The app can write to `~/Documents/phone-screenshots` after one prompt.

If a check fails and no fallback is left, the work stops and goes back to the user.
