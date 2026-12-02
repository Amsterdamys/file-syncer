# File Syncer for Windows: the first version

Design, 2026-12-01. Not built yet, and not yet read or approved by the
owner, who chose the approach ("window only") and then put the work off.

## What the owner wants, and why

File Syncer running on the owner's Windows laptop, so that files and texts
go between it and the Mac and the phones exactly as they go between those
today: same Wi-Fi, same six-digit code, no account.

The app is one Flutter project. Today it compiles for Windows, but the
result is not an app: it starts the phone's screens in a window, because
the computer side is written for macOS only.

## Goals

- The same window as on the Mac, with the same look (the design of
  2026-12-01), in English, Russian and Serbian, light and dark.
- From the laptop: choose a device, **Send file**, **Send text**.
- To the laptop: files are saved to a folder the user can change; with
  **Ask me first** a question is asked; a received text is shown with
  **Copy**, **Save as file** and **Close**.
- The other devices find the laptop and it finds them, with the same code
  rule as everywhere.
- Name, code, language and **Start at login** work as on the Mac.
- One command on the laptop builds the app and installs it for the
  current user.

## Not in this version

- A tray icon, running with no window, and Windows notifications. The
  owner chose "window only" for the first version (see Approaches).
- An installer file, automatic updates, a guard against starting the app
  twice (the second copy says that the port is in use, as on the Mac).
- Noticing a VPN on Windows. Windows on ARM.

## Must not happen

- Nothing that travels between devices changes. The Mac and the phones
  are not updated for this and must keep working with the laptop as it
  comes.
- The Mac app and the phone app do not change in behaviour.
- No hidden folder for received files; no file replaced (`name (2).ext`).
- Frozen identifiers stay: service type, port, package names. The program
  file keeps the project's name `screensync.exe`; everything a user sees
  says "File Syncer".

## Approaches

Two were put to the owner on 2026-12-01:

1. **Window only.** Everything happens inside the window: choosing files
   and folders, the question about incoming files, a received text.
   Closing the window minimises it; the app runs as long as its window
   exists. Smallest; nothing new is added to the Mac and phone apps'
   native sides beyond one plugin they do not use.
2. **Like the Mac.** A tray icon near the clock, the app running hidden,
   Windows notifications, floating panels. Noticeably more work, more
   plugins or hand-written Windows code, more to check on a computer that
   is reached only over SSH.

**The owner picked 1.** Version 2 can be built on top of it later: the
question and the text already go through one door (`Shell`), which a
later version can answer differently.

## How it is built (builder's calls)

The computer side keeps one start-up path and gets a small description of
the system it runs on, so that nothing Mac-only is reached on Windows.

**Start.** `main.dart` starts the computer app on macOS and on Windows.
`desktop_main.dart` asks a per-system description for: where the settings
and the log live, the first folder for received files, how to announce,
the shell, and how to start at login. The Mac's description holds exactly
what the Mac does today.

**Where things live on Windows.**

| What | Where |
|---|---|
| Settings | `%APPDATA%\File Syncer\settings.json` |
| Log | `%LOCALAPPDATA%\File Syncer\file-syncer.log` |
| Received files, at first | `Documents\File Syncer` in the user's own folder |

In the window a folder inside the user's own folder is shown without that
start (`Documents\File Syncer`), as `~` is used on the Mac.

**The shell on Windows** (`WindowShell`, Dart). It answers the same
questions as the Mac's and the phone's shells:

- *Choosing files and a folder:* Windows' own dialogs, through the
  Flutter team's `file_selector` plugin. It is the one new package; it
  also gets linked into the Mac and phone apps, which do not use it.
- *The question about incoming files, and a received text:* the box that
  the design draws for a computer (`Panel`), inside the window, with the
  words and buttons the phone's sheets have. The code for these two boxes
  is shared with the phone's shell instead of written twice. When one
  opens, the window is restored if it was minimised and Windows is asked
  to bring it forward; Windows then lets its taskbar button flash when it
  will not hand over the keyboard. An unanswered question expires as
  everywhere.
- *Show in Explorer:* starts Explorer with the files selected.
- *This computer's name:* the computer's own name.
- *Notifications:* none. The status line says what arrived. The setting
  "After saving" offers "Only show it in the window" and "Show in
  Explorer" on Windows.
- *Menu bar items:* none.

**Words.** Every sentence that names the Mac or Finder gets a Windows
form in all three languages: "This PC", "Show in Explorer", "… wants to
send files to this PC", and whatever else turns up when the texts are
read through. No text outside `l10n.dart`.

**Finding and announcing.** The plugin the phone uses (`bonsoir`) has a
Windows side that uses Windows' own service discovery (Windows 10 from
2018 on); it is already built into the program. The laptop announces
through it and browses through it, as the phone does. **This is the one
thing nobody has seen work, so it is checked first, before anything else
is built:** does the Mac see the laptop's announcement, and does the
laptop see the Mac? If either fails, work stops there and the owner is
told what the alternatives cost.

**Start at login.** An entry under the current user's "Run" key in the
registry, written and removed with Windows' own `reg` command, starting
the app minimised. No administrator rights.

**The window.** 460 × 760, no smaller than 460 × 720, titled "File
Syncer", with the design's icon. The close button minimises. These are a
few lines in the Windows runner that Flutter generates (`app/windows/`),
which goes into git now.

**Installing.** `tool/install_windows.ps1`, the counterpart of
`tool/install_mac.sh`: builds, stops a running copy, copies the program
to the current user's programs folder, makes a Start menu entry, starts
it. At its first start Windows asks whether the app may be reached from
the network: the owner answers "Allow" for private networks. Until then
the laptop can send but cannot be found or receive.

**Tools.** The laptop's Flutter is newer than the Mac's. The three test
suites and analyzers stay judged on the Mac, as the project's rules say;
on the laptop the checks are: it builds, it starts, and what is seen.

## How it is checked

- Dart code: tests first, on the Mac, with fakes for the system
  (processes, paths), as for the Mac's own parts.
- On the laptop, over SSH: the build; then the app started on the
  laptop's own screen, and pictures taken of that screen to compare with
  the design. **The pictures show whatever is on the laptop's screen at
  that moment; the owner is asked before the first one.**
- From the Mac: the laptop's announcement is seen; it answers a status
  request made with the sample code; a text and files sent to it by the
  sender script (`docs/lessons.md`) arrive.
- By the owner's hand, because it needs clicks on the laptop: the code
  typed in, the file and folder dialogs, a send from the laptop to the
  Mac and to a phone.

## Left to whoever builds it

- The exact shape of the per-system description and of the shared boxes.
- How the Windows forms of the sentences are chosen (one more argument,
  or a table per system).
- Which Windows calls bring the window forward.
- Everything the first check of finding and announcing turns up.

## Open questions

From an independent read of this design (2026-12-02). None is answered
yet; each changes what gets built.

1. **How does the user quit?** Closing minimises and there is no tray or
   menu, so the only ways out would be Task Manager and signing out. And
   a click on the Start menu entry while the app is minimised starts a
   second copy, which says that the port is in use and cannot be quit
   either. Decide: a Quit control in the window, or one close path that
   really exits; whether a second start brings the first window forward;
   and how the install script stops a running copy without cutting a
   transfer.
2. **File names Windows cannot store.** A Mac or a phone can send a name
   with `? " * < > |`, a dot or space at its end, or a reserved name such
   as `NUL`; the receiver refuses none of these today, and Windows would
   fail on them. A name with `:` would be written into a hidden stream of
   another file, against the rule that nothing received is hidden. Decide:
   refuse (and what the sender is told, with nothing new on the wire) or
   save under a changed name (by which rule).
3. **Getting the app onto the laptop's screen from SSH.** Never tried. A
   scheduled task in the signed-in session is the likely way; it needs the
   owner signed in. The firewall question needs a click at the first
   start, and Windows may remember "blocked" for a program path that was
   started unseen; the build folder's copy and the installed copy have
   different paths. This decides what can be done unattended and what
   needs a sitting with the owner.
4. **The first folder.** `Documents` in the user's own folder, or the
   folder Windows itself calls Documents? With OneDrive backup on, those
   differ: the first is not where Explorer's "Documents" leads, the second
   sends received files to a cloud.
5. **Show in Explorer for several files.** Starting Explorer selects one
   file. Selecting a whole batch, as Finder does, needs a Windows call
   that cannot be tested on the Mac.

## What would be next

A tray icon and running hidden, Windows notifications, a guard against a
second copy, an installer file, the VPN notice.
