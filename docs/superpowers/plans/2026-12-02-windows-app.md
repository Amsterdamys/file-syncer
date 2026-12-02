# File Syncer for Windows: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The computer window of File Syncer runs on Windows: sends,
receives, is found, quits, and is one copy only.

**Architecture:** One start-up path for computers (`desktop_main.dart`)
with a per-system part: places on disk, announcer, shell, start at login.
On Windows the shell is Dart (`WindowShell`): system dialogs through a
plugin, the question and a received text as boxes inside the window. What
only Windows itself can do (minimise on close, one copy, bring forward,
quit) is C++ in the generated runner behind one method channel.

**Tech stack:** Dart and Flutter as before; `file_selector_windows`
(the one new package, Windows only); C++ in `app/windows/runner`;
PowerShell for the install script.

**Spec:** `docs/superpowers/specs/2026-12-01-windows-app-design.md`

## Global constraints

- Nothing that travels between devices changes. Mac and phone behave as
  before; their tests pass unchanged except for renamed words.
- Every text a user sees lives in `app/lib/src/l10n.dart`, in English,
  Russian and Serbian (Latin).
- Received files are never hidden and never replaced.
- Frozen: `_screensync._tcp`, port `8765`, package names, the program file
  name `screensync.exe`.
- Dart: a failing test first. C++ and PowerShell: checked by running, and
  the report says what was seen.
- Tests and analyzers are judged on the Mac. Nothing personal in commits.
- Windows places: settings `%APPDATA%\File Syncer\settings.json`, log
  `%LOCALAPPDATA%\File Syncer\file-syncer.log`, first folder
  `%USERPROFILE%\Downloads\File Syncer`, installed program
  `%LOCALAPPDATA%\Programs\File Syncer`.
- Window: 460 × 760, no smaller than 460 × 720, title "File Syncer".

## Review focus

What the spec implies and a person would hit, each pinned by a test in the
task named:

1. A name Windows cannot store (`a:b?.txt`, `notes.`, `NUL.txt`, a name
   of spaces only) is saved under a changed name, and a second one of the
   same changed name becomes `… (2)`. Task 1.
2. A received text saved as a file whose name carries `:` gets a usable
   name too. Task 6.
3. A question arrives while another box (Send text, Change code) is open:
   the question lies over it and the box under it survives. Task 4.
4. The folder is outside the user's own folder (`D:\Films`): shown whole,
   not cut. Task 6.
5. Start at login with a program path that has spaces: the registry value
   keeps its quotes. Task 3.

---

### Task 1: Names Windows can store (receiver)

**Files:** `receiver/lib/src/filename.dart`, `receiver/lib/src/receiver.dart`,
`receiver/test/filename_test.dart`, `receiver/test/receiver_test.dart`

**Produces:** `String windowsFileName(String name)`;
`Receiver.start(..., bool? windowsNames)` (default `Platform.isWindows`).

- [x] Tests for `windowsFileName`: `a:b?.txt` → `a_b_.txt`; each of
  `< > : " | ? *` and a control character → `_`; `notes.` → `notes`;
  `notes. . ` → `notes`; `NUL.txt` → `_NUL.txt`; `com1` → `_com1`;
  `CONSOLE.txt` unchanged; three spaces → `_`; `photo.jpg` unchanged.
- [x] Test in `receiver_test.dart`: with `windowsNames: true` an upload
  named `a:b?.txt` is answered `200 saved`, the file `a_b_.txt` exists,
  the events carry that name, and a second one becomes `a_b_ (2).txt`.
  With the default on the Mac the name is kept.
- [x] Implement; `dart test` and `dart analyze` in `receiver/`; commit.

### Task 2: Two forms of every sentence that names the computer (l10n)

**Files:** `app/lib/src/l10n.dart`, `app/test/l10n_test.dart`, callers.

**Produces:** `Strings.windows`; `stringsOf(Lang lang, {bool windows = false})`;
renamed `thisMac` → `thisComputer`, `macNotFindable` → `computerNotFindable`;
new `keepsRunning`, `quit`.

| Getter | Windows form (en / ru / sr) |
|---|---|
| `thisComputer` | This PC / Этот компьютер / Ovaj računar |
| `computerNotFindable` | Other devices can't find this PC. Check that Wi-Fi is on. (ru, sr alike) |
| `showInFinder` | Show in Explorer / Показать в Проводнике / Prikaži u Exploreru |
| `showThemInFinder` | Show in Explorer / Показывать в Проводнике / Prikaži u Exploreru |
| `justNotify` | Do nothing / Ничего не делать / Ne radi ništa |
| `changeCodeHelpDesktop`, `codeCreatedTextDesktop` | "this Mac" → "this PC", "This Mac" → "This PC" |
| `keepsRunning` (both forms) | Closing the window keeps the app running |
| `quit` (both forms) | Quit / Выйти / Izađi |

- [x] Tests: the Mac forms are what they were; no Windows form in any
  language contains "Mac" or "Finder"; `stringsOf(lang, windows: true).windows`.
- [x] Implement; rename at the callers; `flutter test`, `flutter analyze`; commit.

### Task 3: Start at login through the registry

**Files:** `app/lib/src/login_item.dart`, `app/lib/src/controller.dart`,
`app/test/login_item_test.dart`

**Produces:** `abstract interface class StartAtLogin { Future<void> set(bool on); }`;
`LoginItem implements StartAtLogin`;
`RunKeyLoginItem({required String exePath, RunProcess run, void Function(String) log})`
with `typedef RunProcess = Future<ProcessResult> Function(String exe, List<String> args)`.
`AppController.loginItem` is a `StartAtLogin?`.

- [x] Tests: on → `reg add HKCU\Software\Microsoft\Windows\CurrentVersion\Run
  /v "File Syncer" /t REG_SZ /d "\"<exe>\" --minimized" /f` (as one argument
  list); off → `reg delete … /v "File Syncer" /f`; a failing `reg` is logged
  and does not throw.
- [x] Implement; tests; commit.

### Task 4: The question and a received text inside the app, shared

**Files:** new `app/lib/src/in_app.dart`; `app/lib/src/phone_shell.dart`;
new `app/test/in_app_test.dart`

**Produces:** `class InApp { InApp(this.navigator); Future<bool> ask(Incoming
request, Strings s, {required String folder}); void answer(bool save);
Future<TextAction> showText({required String from, required String text,
required Strings s}); }`. `PhoneShell` uses it and keeps its notices.

- [x] Tests (computer layout, `Device(phone: false)`): Save → `true`,
  Decline → `false`; `answer(false)` closes an open question; a second
  question answers the first with no; a question over another open box
  leaves that box in place; the three buttons of a text.
- [x] Move the code; the phone's tests pass unchanged; commit.

### Task 5: The Windows shell

**Files:** new `app/lib/src/window_shell.dart`, new
`app/test/window_shell_test.dart`, `app/pubspec.yaml`

**Produces:** `abstract interface class WindowControl { Future<void> show();
Future<void> quit(); }`; `ChannelWindow` on the channel `screensync/window`;
`WindowShell(navigator, {required String home, FileSelectorPlatform? picker,
RunProcess? run, WindowControl? window, String? Function(String)? environment})`.

- [x] `flutter pub add file_selector_windows file_selector_platform_interface`.
- [x] Tests with fakes: the folder chooser starts at the current folder
  and returns the pick or `null`; chosen files come back as `PickedFile`s;
  Explorer is started with `/select,<folder>\<first name>`, or with the
  folder alone when there are no names; `ask` and `showText` call
  `window.show()` first and show the box with the folder shortened;
  `notify` and `allowNotifications` answer `true` and do nothing;
  the name is `COMPUTERNAME`.
- [x] Implement; tests; commit.

### Task 6: Start the computer app on Windows

**Files:** new `app/lib/src/computer.dart`, `app/lib/main.dart`,
`app/lib/src/desktop_main.dart`, `app/lib/src/window.dart`,
`app/lib/src/controller.dart`, tests beside them.

**Produces:** `WindowsPlaces windowsPlaces(String? Function(String) env)`
(`home`, `settings`, `log`, `folder`); `String shortFolder(String folder,
String home, {required bool windows})`; `AppController(windows: …)`
(chooses the table of words; makes saved text names storable);
`DesktopWindow(windows: …, onQuit: …)`.

- [x] Tests: the places from a sample environment; `shortFolder` on both
  systems, inside and outside the home folder; the window on Windows says
  "This PC", "Show in Explorer", shows `Downloads\File Syncer` and has the
  row with Quit, which stops announcing and then calls `onQuit`; the Mac
  window has no such row; a text saved as `a:b.txt` on Windows becomes
  `a_b.txt`; monospace digits fall back to Consolas.
- [x] Implement; all three suites and analyzers; commit.

### Task 7: The Windows runner (C++)

All of it was written on 2026-12-02 without a compiler. No box is ticked:
a box here means "seen working on Windows".

**Files:** `app/windows/**` (generated by `flutter create --platforms=windows`
on the laptop, kept in the scratchpad copy), `app/analysis_options.yaml`,
`app/.metadata`

- [ ] Add the generated files to git with LF line ends.
- [ ] Title "File Syncer", size 460 × 760, minimum 460 × 720, own window
  class name, the design's icon, "File Syncer" in the version resource.
- [ ] Close minimises. `--minimized` starts minimised.
- [ ] One copy: a named mutex; a second start restores and raises the first
  window and ends; `--quit` asks the first to quit.
- [ ] Channel `screensync/window`: `show` (restore, raise, flash the
  taskbar button), `quit`.
- [ ] Build on the laptop; fix until it builds; commit. **Not done: the laptop was off. Everything above is written and has never been compiled.**

### Task 8: Install script

Written on 2026-12-02; never run.

**Files:** new `tool/install_windows.ps1`

- [ ] Build; `screensync.exe --quit`, wait, end by force if still there;
  copy `build\windows\x64\runner\Release` to
  `%LOCALAPPDATA%\Programs\File Syncer`; Start menu shortcut; start; say
  what Windows will ask.

### Task 9: On the laptop

- [ ] First: with the installed app and the sample code, does the Mac see
  the laptop's announcement (`dns-sd -B _screensync._tcp`) and does the
  laptop's log show the browse finding something? If not: stop, tell the
  owner what the alternatives cost.
- [ ] Sender script from the Mac (`docs/lessons.md`): a text and files
  arrive; names; `(2)`.
- [ ] With the owner at the laptop, in one sitting: the firewall question,
  the code, the dialogs, a send each way, minimise on close, a second
  start, Quit, start at login.

### Task 10: Write it down

- [ ] `docs/how-it-works.md` (parts, places, channel), `docs/lessons.md`
  (what bit), `docs/open-items.md` (what nobody saw), `README.md`,
  `AGENTS.md` (layout, commands, test counts).
