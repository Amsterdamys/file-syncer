# File Syncer for Windows: the first version

Design, 2026-12-01, completed 2026-12-02. The owner chose the approach
("window only") and, after an independent read of this page, added two
things to it: a way to quit, and no second copy. With that the owner said
to build it. Everything marked "builder's call" was decided by the
builder and can be overruled.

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
- **Quit** in the window ends the app (owner, 2026-12-02).
- **Starting the app a second time brings the first window forward**
  instead of starting a second copy (owner, 2026-12-02).
- One command on the laptop builds the app and installs it for the
  current user.

## Not in this version

- A tray icon, running with no window, and Windows notifications. The
  owner chose "window only" for the first version (see Approaches).
- An installer file, automatic updates.
- Noticing a VPN on Windows. Windows on ARM.
- Anything about large files (progress, cancelling): that is its own
  piece of work for every device.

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

**The owner picked 1**, and kept it on 2026-12-02 after hearing what the
second costs besides time (a tray icon Windows hides by default,
notifications that focus assist silences, plugins linked into the Mac app
too, more that only a person at the screen can check). Version 2 can be
built on top of it later: the question and the text already go through
one door (`Shell`), which a later version can answer differently.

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
| Received files, at first | `Downloads\File Syncer` in the user's own folder |

`Downloads` and not `Documents`: Windows can move Documents into OneDrive,
and then received files would go to a cloud. Downloads stays on the
computer, and it is where the phone saves too (`Download/File Syncer`).

In the window a folder inside the user's own folder is shown without that
start (`Downloads\File Syncer`), as `~` is used on the Mac.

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
- *Show in Explorer:* starts Explorer with the file selected; of several
  files, the first. (Selecting all of them needs a Windows call that
  cannot be tested on the Mac; not in this version.)
- *This computer's name:* the computer's own name.
- *Notifications:* none. The status line says what arrived. The setting
  "After saving" offers "Do nothing" and "Show in Explorer" on Windows.
- *Menu bar items:* none.

**Words.** Every sentence that names the Mac or Finder gets a Windows
form in all three languages: "This PC", "Show in Explorer", "… will no
longer see this PC", and whatever else turns up when the texts are read
through. Each language is one table with two forms, chosen once at the
start. No text outside `l10n.dart`.

**File names Windows cannot store.** A Mac or a phone can send
`report: draft?.txt`, `notes.` or `NUL.txt`. On Windows the file is saved
under a changed name instead of being refused: each of `< > : " | ? *`
and every control character becomes `_`, dots and spaces at the end are
dropped, and a name Windows reserves (`CON`, `NUL`, `COM1` …) gets `_` in
front. The sender is told "saved" as always; nothing new travels. The Mac
and the phones keep names as they come.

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
Syncer", with the design's icon. The close button minimises, because an
app with no window would be an app nobody can find. This lives in the
Windows runner that Flutter generates (`app/windows/`, C++), which goes
into git now. C++ has no tests here: it is checked by running the app.

**Quit.** The last row of "General" says that the app keeps running when
its window is closed, with **Quit** beside it. Quit stops announcing
first, so the other devices stop offering this computer, then ends the
program.

**One copy.** A second start finds the first copy, restores its window,
brings it forward and ends. `screensync.exe --quit` asks a running copy
to quit the same way the button does; the install script uses it and
ends the program by force only when that got no answer.

**Installing.** `tool/install_windows.ps1`, the counterpart of
`tool/install_mac.sh`: builds, asks a running copy to quit, copies the
program to the current user's programs folder
(`%LOCALAPPDATA%\Programs\File Syncer`), makes a Start menu entry, starts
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

## What the independent read asked, and the answers

1. *How does the user quit, and what about a second copy?* The owner:
   a Quit button, and no second copy. See "Quit" and "One copy".
2. *File names Windows cannot store.* Builder's call: saved under a
   changed name. See above.
3. *Getting the app onto the laptop's screen from SSH.* Builder's call:
   whatever needs a person at the laptop is collected into one sitting
   with the owner: the firewall question at the first start, the code,
   the dialogs, a send in each direction. Only the installed copy is
   ever started, so that Windows asks about one program path only.
4. *The first folder.* Builder's call: `Downloads\File Syncer`.
5. *Show in Explorer for several files.* Builder's call: the first one
   is selected.

## What would be next

A tray icon and running hidden, Windows notifications, an installer file,
the VPN notice, selecting every received file in Explorer.
