# Approved Transfer Design Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the owner-approved design of 11 December 2026 for Android, iPhone, iPad, macOS and Windows: devices ticked right on home, full pages for review, sending and receiving, an Activity area that reopens what runs and the last result, and on a computer a home for sending with the settings on their own page.

**Architecture:** Interface and app-side behaviour only; nothing that travels between devices changes. `SendController` gets a home row model (stable order, immediate ticks) and keeps its last result; `AppController` keeps its last arrival and what was done with a received text. New widget files hold the new screens (`recipients.dart`, `activity.dart`, `transfer_parts.dart`, `send_page.dart`, `compose_page.dart`, `arrival_page.dart`, `desk_home.dart`, `desk_settings.dart`); the old popups, cards and the one-column window shrink away. Native work is limited to the Mac panels, the window sizes and title bar, the Settings menu item and the icons.

**Tech Stack:** Flutter/Dart (one app), Swift (macOS panels and window), C++ (Windows window size), existing tools `tool/make_ico.py` and `tool/make_ios_icon.sh`, rsvg-convert and ImageMagick for icons.

**Spec:** read-only, in the main checkout (never write there). `<main checkout>` stands for the repository's main folder on the build Mac, the one that holds `.worktrees/`; the controller gives each implementer its absolute path. The repository is public, so this plan names no home folder.
- `<main checkout>/designs/FEATURES.md` — the 16 features and their checks. This is the spec.
- `<main checkout>/designs/README.md`, `<main checkout>/designs/mobile/GUIDE.md`, `<main checkout>/designs/desktop/GUIDE.md`
- Screens: `<main checkout>/designs/mobile/screens/*.png` (android-, iphone-, ipad-), `<main checkout>/designs/desktop/screens/*.png` (mac-, windows-), with `screens.json` beside each.
- Prototypes (words in three languages, sizes, rules): `<main checkout>/designs/mobile/{send,transfers,settings,symbols,preview}.js`, `{mobile,send,transfers,settings}.css`; `<main checkout>/designs/desktop/{home,preferences,desktop}.js`, `{desktop,home,preferences}.css`.
- `<main checkout>/designs/review/features.json` — which screens belong to which feature.
- Icon masters: `designs/redesign/assets/app-icon.svg`, `app-icon-ios.svg`, `status-symbol.svg` (in git; `designs/mobile/assets/app-icon.svg` is byte-identical to the first).

## Global Constraints

**Safety (the user's words, verbatim, with the home folder path written as `<main checkout>`):**
- "**The design sources are read-only**, in the main checkout. Never write anything under `<main checkout>/` except inside your own worktree." Your worktree: `<main checkout>/.worktrees/transfer-design` (branch `transfer-design`). The design files there are not committed; another session made them.
- "Implementers must never install anything on the owner's devices."
- "Never run `tool/install_mac.sh`: it replaces the owner's app in /Applications."
- "Never touch the owner's settings."
- "On the emulator, use the AVD named `fs_redesign`, found by name, never by serial. Another emulator may be running." Find it: for each `emulator-NNNN` in `adb devices`, `adb -s emulator-NNNN emu avd name` prints the name; export `ANDROID_SERIAL` to the one that prints `fs_redesign`. If none does, start it with `$ANDROID_HOME/emulator/emulator -avd fs_redesign -no-window` (needs `JAVA_HOME`, `docs/lessons.md`). Do not shut down an emulator you did not start. Install only with `adb install -r`; leave the app installed there.

**Project rules (AGENTS.md):**
- The token, codes and signing keys are secrets: never print, log, paste or commit them. Scripts read the token inside and print status only.
- The repository is public: samples only — "Pixel 8", "MacBook Pro", "iPad", "Windows laptop", code `483 920`, "Jordan's MacBook Pro" where a person's name is needed. Pictures go into the session scratchpad, never into the repository (Task 14 lists the pictures; the controller takes them).
- Identifiers are frozen (`dev.screensync.*`, `_screensync._tcp`, port 8765, package names).
- Nothing that travels between devices changes. Do not edit `protocol/`, `receiver/`, `app/lib/src/peer_client.dart`, `finder.dart`, `direct_search.dart`, `announcer.dart`, `settings.dart`, `desktop_main.dart`, `phone_main.dart`. If a task seems to need one, stop and report it as a question.
- Test first: every Dart change starts with a failing test. Swift and C++ have no tests: the task's native check runs the app and the report says what was seen and what was not, under the headings **Seen** and **Not seen** (Task 14 copies every "Not seen" into `docs/open-items.md`).
- After every task: `(cd app && flutter test)`, `(cd app && flutter analyze)` clean, `(cd protocol && dart test && dart analyze)`, `(cd receiver && dart test && dart analyze)` all green. Baseline 2026-12-10: protocol 22, receiver 129, app 1402; the app count changes as widgets are replaced — the report states the new count and which old tests were deleted and why (each deletion must test only behaviour this plan removes).
- Never use bare `git stash`. Use absolute paths (the shell's directory resets). Delete only with plain commands on literal paths. Do not push or merge. Check `git config user.email` ends in `users.noreply.github.com` before committing. One commit per task, message in plain words about what changed for the user (each task gives one).
- Every text a user sees lives in `app/lib/src/l10n.dart` in English, Russian and Serbian (Latin script). Each task lists its new keys with their English; take Russian and Serbian from the prototypes' own dictionaries where they exist (`words` in `designs/mobile/transfers.js`, the `c.t(en, ru, sr)` calls in `send.js`, `settings.js`, `designs/desktop/home.js`, `preferences.js`), adapted to the app's existing terms, else write them. Add every new key to `phrases()` in `app/test/l10n_test.dart`. Where a task changes an existing English text, update Russian and Serbian and every test that pins the old words (`redesign_words_test.dart` among them). Layouts must hold text twice as long.
- Encryption is built at the same time on branch `encryption` (plan: `<main checkout>/.worktrees/encryption/docs/superpowers/plans/2026-12-11-encryption.md`, read-only). Merge points this plan cannot avoid: `send_controller.dart` (never edit `cameToFront`), `controller.dart` (Task 8 only, as few lines as it can), `widgets.dart`, `popups.dart`, `phone_settings.dart`, `window.dart`, `home_screen.dart`, `l10n.dart`, `test/fakes.dart`. Keep the constructors of `HomeScreen`, `DesktopWindow`, `PhoneApp`, `DesktopApp`, `LocalizedApp` unchanged. Until Task 15, move the code and first-start widgets only as whole, unchanged units: `IntroPage`, `CodeSetup`, `CodeFormatter`, `showCodeBox`, `changeCode`, `_CodeBox`, `_Code`, `CodeTicket`, `PairArt`, `Schematic`.

**Native check recipes** (`docs/lessons.md`, "Recipes"):
- **Mac:** a throwaway copy exactly as "Take pictures for `designs/`" describes: a throwaway `main` outside the repository that starts the app like `_macMain` with a `port:` other than 8765 and no `pkill` of announcements, a temporary `HOME` with a sample `settings.json` (`code` `483920`, `codeChosen` true, sample name and folder), built with `flutter build macos --profile -t <that file>`. The owner's app keeps running untouched. Pictures only of the copy's own windows (`screencapture -l <window id>`), never of the whole screen, the Dock or the menu bar. Never send key presses or clicks from a script. Afterwards quit the copy, stop exactly the announcements you started, delete the temporary home and the throwaway files by literal path.
- **Android:** the emulator `fs_redesign` (above), the sample code, played devices on the Mac ("Try the phone app without the real phone", "Play the sender from the terminal", "Make a transfer slow enough to look at" in the iOS section).
- **iPhone and iPad:** the simulator with `tool/ios_drive` ("Try the iPhone and iPad app in the simulator"). Sending checks only: port 8765 belongs to the owner's Mac app, and it must not be stopped.
- **Windows** cannot be run here. Tasks that change Windows behaviour list what the controller checks later on the laptop.

**Sizes and breakpoints:** phone transfer pages use two panes from 600 logical pixels of page width; desktop home uses two columns from 680 of content width (window width minus 2 × 28); desktop Settings uses a sidebar from 760 of content width; window: start 810 × 620, minimum 420 × 540 (content), also checked at 1060 × 675 and maximized; desktop content at most 1300 wide, centred; phone pages at most 720 wide on tablets (`kPageWidth`), transfer pages at most 740.

**Builder's calls** (where the design and today's app or decisions disagree; every task follows them):
1. Ticks apply at once and stay usable while a send runs (supersedes "Ticks apply with Done" and "While a send runs, the actions and the destination are off"). **Send file** and **Send text** are off with no device ticked and while a send is in front (`send.running`); on while sends only wait.
2. On a phone every step is a full page; on a computer it fills the whole window (on a Mac under the native title bar; the Flutter bar of call 13 is on home and Settings only): review, sending, receiving, the text composer, the incoming question (phone and Windows), a received text (phone), the update offer (phone), the iPhone's file sources and preparing. Boxes stay for: the name (computer), the update offer (computer), a received text (Windows), the code boxes (until Task 15). The Mac keeps its native question and text panels.
3. One route carries a send from review to its end ("the list turns into the send in place"); the 600 ms `Steady` guard (`kPopupSettle`) is unchanged.
4. Sizes and times keep the app's rules (`Strings.size`: one decimal, GB from 1000 MB; `timeLeft`: "about N min left", "less than a minute left"), not the prototype's "42 MB" and "~7s left".
5. "Not found" still says what to check: a page or card about a device that was not found carries `notFound`/`notFoundVpn` (one device) or `werentFound` + `notFoundCheck`/`vpnMayHide` (several).
6. Problems (`app.problem`) stand above the Activity card, never hidden by a transfer. On a computer the notifications hint (`app.hint`) stands there too, as today; a phone keeps showing it in its settings only, as today.
7. Text receipts ("Text copied", "Text saved to …") replace the 2026-12-01 call "no status for a saved text".
8. The Mac question panel lists the files and the destination (supersedes "the Mac Swift question says only count and size"). Asked of the owner; build it unless told otherwise.
9. An approval wait shows no countdown (the sender does not know when the question appeared); device waits show their time left.
10. The wait hint names the device ("Open File Syncer on iPad.") instead of the design's ambiguous "this device".
11. Two listed devices with the same name each show "ID ending XXXX" (the last four characters of the id, upper-case).
12. On a wide transfer page the files pane always shows the selected device's files.
13. Computer bar: a Flutter bar 44 high. On a Mac the native title text is hidden and the title bar takes the bar's colour, so both read as one bar; the bar shows the mark and "File Syncer". Windows keeps its native title; its bar holds only **Settings**, on home only.
14. Android notifications stay as they are (the design's extra **Open** button repeats the tap; not added).
15. Existing words stay where the meaning is the same ("Ready to send and receive.", "Choose a device to start sending.", "Searching your Wi-Fi…", "Type or paste text…").

## Review Focus

1. A ticked device reinstalled elsewhere (new id, same name) while home is on screen: one row, in its old place, still ticked. Test in Task 2.
2. Ticks changed while a batch runs or waits: that batch keeps its devices; the next send uses the new ticks. Tests in Tasks 2 and 3.
3. Long names (30 characters), Russian and Serbian, enlarged text, at 320 × 568 and in a 420 × 540 window: nothing overflows; the actions and every footer stay reachable. Tests in Tasks 2, 3, 4, 6, 8, 10, 11, 12.
4. A second tap at the moment Send turns into progress must not stop the send. Test in Task 6.
5. Receiving while sending: Activity shows the send, its Stop stops only the send, and stopping the arrival stays with the arrival's own page. Test in Task 7.

## File Map

New files, each with one job (all under `app/lib/src/` unless said):
- `recipients.dart` (Task 2): home's device rows, their list and the two send actions, for both kinds of device.
- `desk_home.dart` (Task 4): the computer's bar and its home.
- `desk_settings.dart` (Task 4): the computer's Settings page and its three sections.
- `transfer_parts.dart` (Tasks 5, 6, 8): the frame of every transfer page and its pieces: headings, file tiles, name chips, meters, status rows, file lists, `folderShown`.
- `send_page.dart` (Tasks 5, 6): one send from review to its end, with `sendHeading`, `rowState` and `notFoundAdvice`.
- `compose_page.dart` (Task 5): writing a text.
- `activity.dart` (Tasks 7, 8): what home says about transfers: `activityOf`, the card, the phone's foot, the computer's column.
- `arrival_page.dart` (Task 8): files arriving, and how they ended.
- `tool/make_icons.sh` (Task 13): every icon file from the masters.

Files that shrink: `widgets.dart` loses the device list, the text box and the status helpers; `parts.dart` loses the dark card, the action tiles and `StatusView`; `popups.dart` keeps `Steady` and `PopupHost`; `window.dart` keeps only the window's frame (bar, page switch, shortcuts).

---

### Task 1: Colours, symbols and buttons of the approved design

**Files:**
- Modify: `app/lib/src/design.dart` (`Palette`, `appTheme`)
- Modify: `app/lib/src/symbols.dart` (nine new symbols; `photo` becomes `image`), `app/lib/src/ios_shell.dart` (its one use of `Symbol.photo`)
- Modify: `app/lib/src/sheets.dart` (`AppButton`, `Panel` width)
- Modify: `app/lib/src/widgets.dart` (`LocalizedApp` passes `desktop: !phone`)
- Test: `app/test/design_test.dart`, `app/test/symbols_test.dart`, `app/test/sheets_test.dart`

**Interfaces:**
- Produces:
  - `Palette` fields `paper` (page), `bar` (top bars and footers), `surface` (cards), `soft`, `ink`, `muted`, `line`, `accent`, `onAccent`, `tint`, `good`, `warning`, `danger`, `goodSoft`, `warningSoft`, `dangerSoft`, and `night`, `onNight`, `orange` (only the pairing art uses them, until Task 15). `soft` and `tint` turn from getters into fields; `wash(of, [share])` and `Palette.of(context)` stay.
  - `static const Palette mobileLight, mobileDark, desktopLight, desktopDark`.
  - `ThemeData appTheme(Brightness brightness, {bool desktop = false})`.
  - New: `Symbol.chevronRight, chevronUp, film, checkCircle, stop, send, minus, refresh, activity`.
  - `Symbol.image`: today's `Symbol.photo`, renamed and given the design's shape, so the app has one symbol for a picture, not two.
  - `AppButtonKind.stop` (outlined: danger words, `dangerSoft` ground, border danger at 45 % over `surface`) and `AppButtonKind.stopLink` (words only, danger).

| Field | Mobile light | Mobile dark | Desktop light | Desktop dark |
|---|---|---|---|---|
| paper | F7F7F4 | 181A21 | F7F7F5 | 191A21 |
| bar | FFFFFF | 21242D | FFFFFF | 252630 |
| surface | FFFFFF | 21242D | FFFFFF | 22242E |
| soft | F1F1F5 | 2B2E38 | F1F1F5 | 2B2E38 |
| ink | 181C26 | F3F2F8 | 181C26 | F3F2F8 |
| muted | 596172 | B3B6C6 | 596172 | B3B6C6 |
| line | D9DCE2 | 424550 | D9DCE2 | 424550 |
| accent | 5046BD | B0A6FF | 4D43AC | B2A7FF |
| onAccent | FFFFFF | 211C3B | FFFFFF | 211C3B |
| tint | EEEDFF | 35314F | EFEDFC | 312E47 |
| good | 097256 | 83DBB9 | 097256 | 83DBB9 |
| warning | 87500B | F1C278 | 87500B | F1C278 |
| danger | AF323C | FF9CA6 | AF323C | FF9CA6 |
| goodSoft | E7F4EF | 203B34 | E7F4EF | 203B34 |
| warningSoft | FFF2D9 | 423621 | FFF2D9 | 423621 |
| dangerSoft | FFF0F0 | 432A31 | FFF0F0 | 432A31 |
| night / onNight / orange | today's light values | today's dark values | as mobile | as mobile |

Symbol paths, 24-unit grid (from `designs/mobile/symbols.js`): chevronRight `m9 5 7 7-7 7`; chevronUp `m6 15 6-6 6 6`; film rect(3,4,18,16, r2) + `M7 4v16M17 4v16M3 9h4m-4 6h4m10-6h4m-4 6h4`; image rect(3,3,18,18, r2.5) + oval(8,8, 1.2) + `m4 18 5-5 3 3 4.5-6 4 5`; checkCircle oval(12,12, 9) + `m7.5 12 3 3L17 8.8`; stop rect(5,5,14,14, r2.5); send `m3 10 18-7-7 18-3.5-7.5Z` + `M10.5 13.5 21 3`; minus `M5 12h14`; refresh `M20 10a8 8 0 1 0-.5 6m.5-6v-6m0 6h-6`; activity `M2 12h5l3-7 4 14 2.8-7H22`.

- [ ] **Step 1: Write the failing tests**

```dart
// design_test.dart
test('the four palettes are the design\'s', () {
  expect(Palette.mobileLight.paper, const Color(0xFFF7F7F4));
  expect(Palette.desktopDark.bar, const Color(0xFF252630));
  expect(Palette.desktopLight.accent, const Color(0xFF4D43AC));
  // … every field of the table, for all four palettes
});
test('appTheme picks the desktop palette only when asked', () {
  expect(appTheme(Brightness.light).extension<Palette>(), Palette.mobileLight);
  expect(appTheme(Brightness.dark, desktop: true).extension<Palette>(), Palette.desktopDark);
});
// replaces 'text can be read on every background it sits on', for each palette:
// ink and muted on paper, bar, surface, soft; accent on paper, surface, tint;
// good on surface and goodSoft; warning on surface and warningSoft;
// danger on surface and dangerSoft; onAccent on accent — all >= 4.5.

// symbols_test.dart (the loops over Symbol.values cover painting and the 24 box)
test('the new symbols have the design\'s shapes', () {
  expect(boundsOf(Symbol.minus), const Rect.fromLTRB(5, 12, 19, 12));
  expect(boundsOf(Symbol.stop), const Rect.fromLTWH(5, 5, 14, 14));
  expect(boundsOf(Symbol.chevronRight), const Rect.fromLTRB(9, 5, 16, 19));
});

// sheets_test.dart
testWidgets('a primary button is the accent colour on a phone and on a computer', …);
  // fill == Palette.of(context).accent, words == onAccent, for Device(phone: true) and (phone: false)
testWidgets('a stop button has danger words on a soft danger ground', …);
  // AppButtonKind.stop: words danger, fill dangerSoft; stopLink: words danger, no fill
testWidgets('on a computer a panel is a box at most 458 wide', …); // was 354
```

- [ ] **Step 2: Run them and see them fail**

Run: `cd <main checkout>/.worktrees/transfer-design/app && flutter test test/design_test.dart test/symbols_test.dart test/sheets_test.dart`
Expected: FAIL (`mobileLight` not defined, wrong colours, 354 width).

- [ ] **Step 3: Implement** the palette table, `appTheme(brightness, {desktop})` (scaffold background `paper`; `ColorScheme` primary `accent`, onPrimary `onAccent`, surface `surface`, onSurface `ink`, outline `line`, error `danger`), the symbols, the two button kinds, primary = accent on every device, and `LocalizedApp` choosing `appTheme(…, desktop: !phone)` for theme and darkTheme. A button or row that gets keyboard focus on a computer shows a 2-px accent ring when `FocusManager.instance.highlightMode == FocusHighlightMode.traditional`.

- [ ] **Step 4: Run the whole suite and the analyzers** — the commands in Global Constraints. Expected: PASS, analyzers clean. Update any test that pinned an old colour to the new table.

- [ ] **Step 5: Commit** — `git add` the changed files and tests; message: `The app takes the approved colours, icons and buttons`.

---

### Task 2: Recipients: the home rows and their list

**Files:**
- Modify: `app/lib/src/send_controller.dart` (`recipients`, `toggle`, `selectAll`; the heir keeps its row in `_doSearch`; `_touched` cleared when `search()` completes)
- Create: `app/lib/src/recipients.dart` (`RecipientList`, `RecipientRow`, `SendActions`)
- Modify: `app/lib/src/l10n.dart`, `app/test/l10n_test.dart`, `app/test/fakes.dart`
- Test: `app/test/send_controller_test.dart`, create `app/test/recipients_test.dart`

**Interfaces:**
- Consumes: Task 1 `Palette`, `Symbol.refresh`, `Symbol.check`, `Symbol.clock`, `BrandMark`, `AppButtonKind.link`, `IconAction`.
- Produces:
  - `List<DeviceChoice> get recipients` — home's rows in their kept order.
  - `Future<void> toggle(String id)` — ticks or unticks one listed row and saves at once.
  - `Future<void> selectAll()` — ticks every listed row and saves at once.
  - `RecipientList({required SendController send, required Strings s, bool desktop = false})`
  - `RecipientRow({required DeviceChoice choice, required Strings s, required VoidCallback onTap, bool sameName = false, bool desktop = false})`, keyed `ValueKey(choice.device.id)`.
  - `SendActions({required Strings s, VoidCallback? onFile, VoidCallback? onText, bool desktop = false})` — a null callback means off.
  - FakeSend: `List<DeviceChoice> rows` returned by `recipients`; `toggle` records `'toggle $id'`, `selectAll` records `'selectAll'`.
  - l10n: `String selectedCount(int count)` → `'$count selected'`; `notFoundInLastSearch` → `'Not found in last search'`; `waitsForSelected` → `'File Syncer waits up to 10 minutes for a selected device to return.'`; `searchForDevices` → `'Search for devices'`; `String sameNameId(String tail)` → `'ID ending $tail'`. Changed English: `noDevicesHelp` → `'Open File Syncer on the other device. Check that both devices use the same Wi-Fi and code. A VPN can hide devices.'`

**The row rules** (from `designs/mobile/send.js` `visibleDevices`):
- Listed ids = found by the last search (its order) ∪ `targets` ∪ `_touched`.
- `_order` (in memory only) keeps ids in the order first listed: ids no longer listed leave it, new ones are appended (found first, then targets, then touched).
- A row's device is the found one when found (fresh name and address), else the saved target, else the last known `SavedDevice` of that id (kept in a private map).
- `found` = in the last search; `chosen` = in `targets`.
- `_touched` = ids toggled or ticked by `selectAll` since the last search ended.
- When `_doSearch` takes a device with a new id and the same name as a chosen one (the existing heir rule), the heir's id takes the old id's place in `_order`.
- `toggle`/`selectAll` save `app.setTargets` in row order. An empty list is saved and stays empty (`targetsChosen`); the lone-device auto-choice only happens before the first choice. Sends that exist keep the devices captured when they were made.

**Look:**
- Phone header:
  - "Send to" (`s.sendTo`), size `(width * 0.075).clamp(28, 35)`, weight 700, letter spacing −0.6.
  - Under it `selectedCount(n)`, 13, muted, `Semantics(liveRegion: true)`.
  - On the right, **Select all** (`AppButtonKind.link`), shown with two rows or more, off when all are ticked.
- Phone card: `surface`, radius 16, 1-px `line` border, padding 0 × 13. Rows are separated by a 1-px line.
- Phone row:
  - Minimum height 64: 58 when the screen is narrower than 345, 71 on a tablet (`shortestSide >= 600`).
  - Icon box 39, radius 11: `soft` with a muted `BrandMark` 22; ticked: `tint` with an accent mark.
  - Name `(width * 0.046).clamp(17, 20)`, weight 630, at most 2 lines.
  - Under the name when not found: clock 14 + `notFoundInLastSearch`, 12, `warning`.
  - Under the name when `sameName`: `sameNameId(tail)`, 12, muted.
  - Checkbox 23, radius 7. Ticked: accent fill and check 15 `onAccent`. Else: a 1.5-px muted border.
- Phone, under the card:
  - While searching: a 16 spinner + `s.searching`.
  - No rows: an empty card with a search icon box, `s.noDevices` (17, weight 650), `noDevicesHelp`, and **Search again** → `send.search`.
  - Some row not found: `waitsForSelected` (only when a ticked row is not found), with **Search again** on the right.
- Desktop (`desktop: true`) header: "Send to" 30, weight 700, and a refresh `IconAction` labelled `searchForDevices`. While searching it is off and the symbol turns once a second.
- Desktop box: `surface`, radius 13. Rows 57 high, 62 when the content is at least 955 wide, 49 when the window is under 600 high. Icon 34 radius 9, name 15 weight 610, tick 19 radius 5.
- Desktop box footer (`soft` ground):
  - Left: `selectedCount(n)`, or `s.searching` while searching.
  - Right: **Select all**, only with two rows or more and something unticked.
- The desktop list scrolls inside the box, at most 320 high. With no rows the box holds `s.noDevices` and `noDevicesHelp`.
- `RecipientRow` is one control: `MergeSemantics` + `Semantics(checked: chosen, label: [name, if !found notFoundInLastSearch, if sameName sameNameId(tail)].join(', '))`. It toggles on tap, Enter and Space (`InkWell`).
- `sameName` is true when another listed row has the same name.
- `SendActions` on a phone:
  - Two cards, gap 10, 108 high (84 when the screen is narrower than 345), radius 15.
  - Border: `Color.lerp(line, accent, .22)`.
  - Top: icon box 38 × 36, radius 10, `tint`, with `Symbol.file` or `Symbol.text` 24 in accent; `arrowRight` 16 muted on the right.
  - Bottom: the label (`s.sendFiles`, `s.sendTextButton`), 17, weight 650.
  - Off: opacity .48.
- `SendActions` on a computer: gap 9, 58 high (65 from 955, 48 under 600 high). Icon box 34, label 15 weight 620, the arrow at the end; the arrow is hidden when a card is 205 wide or less.

- [ ] **Step 1: Write the failing tests**

```dart
// send_controller_test.dart — group('home rows'); found lists are by name, as collect() gives them
test('rows keep their places and newcomers go last, unticked', …);
  // search 1 finds [MacBook Pro, Windows laptop]; search 2 finds [iPad, MacBook Pro, Windows laptop]
  // expect names [MacBook Pro, Windows laptop, iPad]; iPad.chosen false
test('a ticked device that a search misses keeps its row, not found', …);
  // targets [iPad]; search finds [MacBook Pro] → rows MacBook Pro(found, !chosen), iPad(!found, chosen)
test('an unticked row that is not found stays until the next search ends', …);
  // toggle('ipad') → iPad still listed, chosen false; await search() → iPad gone
test('a tick is saved at once, in row order', …);
  // toggle Windows laptop, then MacBook Pro → app.settings.targets ids [MacBook Pro, Windows laptop]
test('unticking the last device is remembered: a search chooses nothing', …);
  // lone MacBook Pro auto-chosen; toggle it → targets []; search finds only it → targets stay []
test('Select all ticks every listed row, a missing one too', …);
test('a device back under a new id takes its old row and its tick', …);   // Review Focus 1
  // targets [Pixel 8 id p1]; rows [MacBook Pro, Pixel 8]; search finds MacBook Pro + Pixel 8 id p9
  // → 2 rows, second id p9, chosen, found
test('ticks changed while a send waits leave that send\'s devices alone', …); // Review Focus 2
  // sendFiles to [MacBook Pro] not found (waits); toggle MacBook Pro off, iPad on
  // → send.waiting!.targets == ['MacBook Pro']; app.settings.targets ids == [iPad]

// recipients_test.dart
testWidgets('a row is one checkbox control with its name and note', …);
  // matchesSemantics(hasCheckedState: true, isChecked: true, hasTapAction: true,
  //                  label: 'Pixel 8, Not found in last search')
testWidgets('tapping a row toggles it once', …);            // calls == ['toggle p1']
testWidgets('Space on a focused row toggles it', …);         // desktop: focus, Space → ['toggle p1']
testWidgets('a row keeps its focus when a search adds another', …);
testWidgets('Select all: from two rows, off when all are ticked', …);
testWidgets('no rows: the empty card offers another search', …); // tap 'Search again' → calls contains 'search'
testWidgets('while searching the list says so and the refresh button is off', …); // desktop
testWidgets('two rows of one name say which is which', …);  // 'ID ending A1B2', 'ID ending C3D4'
testWidgets('the count says how many are ticked', …);        // '2 selected'
testWidgets('the actions are off without a callback', …);    // semantics enabled false, tap does nothing
testWidgets('a long Russian name in a 320-wide list wraps instead of overflowing', …);
  // 30-character name, ru strings, textScaler 1.3 → tester.takeException() isNull
```

- [ ] **Step 2: Run them and see them fail**

Run: `cd <main checkout>/.worktrees/transfer-design/app && flutter test test/send_controller_test.dart test/recipients_test.dart`
Expected: FAIL (`recipients`, `toggle`, `RecipientList` undefined).

- [ ] **Step 3: Implement** the model rules and the three widgets as described, the l10n keys (with `phrases()`), and the FakeSend overrides.

- [ ] **Step 4: Run the whole suite and the analyzer.** Expected: PASS, clean.

- [ ] **Step 5: Commit** — message: `Devices to send to are ticked in a list that keeps its order`.

### Task 3: Phone home with the devices inline

**Files:**
- Modify: `app/lib/src/home_screen.dart` (`_home`, `_content`; the constructor stays)
- Modify: `app/lib/src/parts.dart` (`Masthead` look)
- Test: `app/test/home_screen_test.dart` (rewrite the tests of `SendToButton`, `TargetPanel` and `ActionTile` on the phone)

**Interfaces:**
- Consumes: Task 2 `RecipientList`, `SendActions`, `send.recipients`, `send.toggle`; Task 1 palette.
- Produces: the phone home; `statusView(widget.app, send)` stays at its foot, as today, until Task 7.

**Layout** (`designs/mobile/screens/android-home.png`, `android-hidden-wait.png`, `send.css`):
- Scaffold `paper`, SafeArea, then a Column: `Masthead` above the body.
- `Masthead` on home:
  - 62 high, a 1-px `line` under it.
  - `BrandMark` 30 in accent and "File Syncer" 22, weight 700.
  - On the right, a 44 square settings button: 1-px `line`, radius 12, `Symbol.settings`, labelled `s.settings`.
- `Masthead` with `onBack` (the settings): a back arrow and "File Syncer" 16, weight 650.
- Body: padding `pageGutter(context)`, 22 at the top.
- Portrait and tablet body, in this order:
  1. `RecipientList`: its rows scroll inside their card (`Flexible`, at least two rows high).
  2. A 14 gap, then `SendActions`.
  3. The status area, pinned at the foot: a 1-px line above, at most a third of the body's height, scrolling inside.
- Body shorter than 430: the whole body scrolls, and the rows do not scroll inside.
- Landscape phone (width ≥ 620, `shortestSide` < 600): a Row of `RecipientList` (flex 125), a 22 gap and `SendActions` (flex 100, 56 from the top). The status area stays below.
- `SendActions` callbacks are null unless `send.targets.isNotEmpty && !send.running`. The rows stay usable while a send runs (builder's call 1).

- [ ] **Step 1: Write the failing tests**

```dart
// home_screen_test.dart
testWidgets('home lists the devices with ticks under Send to', …);
  // FakeSend.rows [MacBook Pro ✓, iPad, Windows laptop ✓] → 'Send to', '2 selected', 3 × RecipientRow
testWidgets('both actions are off with no device ticked', …);
testWidgets('while a send runs the actions are off and the ticks still work', …); // Review Focus 2
  // send.set(running: true) → actions disabled; tap iPad → calls contains 'toggle ipad'
testWidgets('while sends only wait the actions are on', …);
testWidgets('Send file asks the shell for files and lists them', …);   // existing, adapted
testWidgets('Send text opens the box with the ticked names', …);       // existing, adapted
testWidgets('the gear opens the settings', …);                         // existing
testWidgets('on a 320 × 568 phone in Russian with long names nothing overflows and the actions stay on screen', …);
  // 6 rows of 30 characters, textScaler 1.3 → no exception; SendActions rect bottom <= 568
testWidgets('a landscape phone puts the actions beside the list', …);  // 800 × 380: actions.left > list.right
testWidgets('a tablet keeps the page 720 wide', …);                    // 1024 × 1366: RecipientList width 660
```

- [ ] **Step 2: Run them and see them fail** — `flutter test test/home_screen_test.dart` in `app/`. Expected: FAIL (still the dark card).

- [ ] **Step 3: Implement** the layout above.

- [ ] **Step 4: Run the whole suite and the analyzer.** Expected: PASS, clean.

- [ ] **Step 5: Native check on the emulator** — a debug build installed on `fs_redesign` with the sample code, and two played receivers on the Mac. Expected:
  - Both rows appear.
  - Ticking survives `adb shell am force-stop dev.screensync.screensync` and a restart; unticking all does too.
  - A stopped played device shows **Not found in last search** after **Search again**.
  - Pictures in light, dark (`adb shell cmd uimode night yes`, then `no`) and Russian (`cmd locale set-app-locales … --locales ru`, then `en`), saved to the scratchpad.
  - The report lists **Seen** / **Not seen**.

- [ ] **Step 6: Commit** — message: `Phone: devices are ticked right on the home screen`.

---

### Task 4: Computer: a home for sending, the settings on their own page

**Files:**
- Create: `app/lib/src/desk_home.dart` (`DeskBar`, `DeskHome`)
- Create: `app/lib/src/desk_settings.dart` (`DeskSection`, `DeskSettings`; `_Code` and `_Folder` move here unchanged from `window.dart`)
- Modify: `app/lib/src/window.dart`:
  - `DesktopWindow` becomes a `StatefulWidget` with the same constructor.
  - It keeps `OnFront` and `PopupHost` as today and shows `CodeSetup` while `!codeChosen`, as today.
- Remove (no longer used):
  - `SendToButton`, `DeviceList`, `DeviceOption`, `_Searching`, `_NoDevices` (`widgets.dart`).
  - `TargetPanel`, `_NameWithArrow`, `ActionTile` (`parts.dart`).
  - `SendController.chooseDevices` and `FakeSend.chooseDevices`.
  - Their tests in `widgets_test.dart`, `parts_test.dart` and `send_controller_test.dart`.
- Modify: `app/lib/src/l10n.dart`, `app/test/l10n_test.dart`
- Test: `app/test/window_test.dart` (constants `usual = Size(810, 620)`, `smallest = Size(420, 540)`; a helper `openSettings(tester, DeskSection)`)

**Interfaces:**
- Consumes: Task 2 `RecipientList(desktop: true)`, `SendActions(desktop: true)`.
- Produces:
  - `DeskBar({required Strings s, required bool windows, VoidCallback? onSettings, FocusNode? settingsFocus})`
  - `DeskHome({required AppController app, required SendController send, required String home, required VoidCallback? onSendFiles, required VoidCallback? onSendText})` (`home` is passed on to `ActivityPane` from Task 8)
  - `enum DeskSection { device, receiving, general }`
  - `DeskSettings({required AppController app, required String home, required bool windows, required DeskSection section, required ValueChanged<DeskSection> onSection, required VoidCallback onBack, Updater? updater, VoidCallback? onQuit})`
  - l10n: `activity` → `'Activity'`; `backToHome` → `'Back to home'`; `noTransfersYet` → `'No transfers yet'`. The sections take today's group names (builder's call 15): `thisComputer` ('This Mac', 'This PC'), `receivingGroup` ('Receiving'), `general` ('General').

**Layout** (`designs/desktop/screens/mac-home.png`, `mac-compact.png`, `mac-settings.png`, `home.css`, `preferences.css`):
- `DeskBar` (builder's call 13):
  - 44 high, `bar` colour, a 1-px line under it.
  - Mac: `BrandMark` 20 in accent and "File Syncer" 14, weight 650, on the left.
  - **Settings** (quiet button, `Symbol.settings` + `s.settings`) on the right when `onSettings` is set.
  - Windows: no mark or name; the bar is shown on home only, and only for that button.
- `DeskHome`:
  - The content is at most 1300 wide, centred, with a 28 gutter and 26 at the top.
  - At 680 or more of content width: Row of the send column (flex 116), a 1-px vertical line with 28 on each side, and the Activity column (flex 100). Each column scrolls on its own.
  - Below 680: one scrolling column — the send column, a 26 gap, then Activity.
  - Send column: `RecipientList(desktop: true)`, a 12 gap, then `SendActions(desktop: true)`.
  - Activity column: "Activity" 30, weight 700, a 14 gap, then `statusView(app, send, warning: app.hint)` until Task 7.
  - Actions are on as in Task 3.
- `DeskSettings`:
  - At most 900 wide, centred.
  - Top: **Back to home** (link with `arrowLeft`), then "Settings" 30, weight 700.
  - Navigation: `thisComputer` (`laptop`), `receivingGroup` (`download`), `general` (`settings`).
    - Below 760: a row of three tabs; the chosen one has a `tint` ground, accent words, radius 8.
    - From 760: a 165-wide sidebar beside the section.
  - Sections hold today's groups unchanged (Task 11 restyles them):
    - device: `NameField`, `_Code`;
    - receiving: `_Folder`, the two `DeskSelect`s;
    - general: start at login, language, `DeskUpdateRow` and the auto-update switch, the Quit row (Windows).
- `DesktopWindow`:
  - A Column of `DeskBar` above the page. `onSettings` is set on home only.
  - **Escape** on Settings returns home (`CallbackShortcuts`).
  - Opening Settings focuses the chosen nav item; coming back focuses the Settings button.
  - Its `_sendFiles` and `_sendText` stay and are passed to `DeskHome`.

- [ ] **Step 1: Write the failing tests**

```dart
// window_test.dart
testWidgets('home shows Send to, the two actions and Activity', …);
testWidgets('at 810 wide Activity stands beside the sending controls', …); // 'Activity'.left > 'Send to'.right
testWidgets('at 600 wide Activity is under them', …);                      // 'Activity'.top > SendActions.bottom
testWidgets('Settings opens its own page and Back to home returns', …);
testWidgets('Escape leaves the settings', …);
testWidgets('below 760 the sections are tabs, from 760 a sidebar', …);     // 700: same top; 900: same left
testWidgets('each section holds what it held before', …);
  // device: name field and code; receiving: folder and two selects; general: login, language,
  // update row (with FakeUpdater), Quit on Windows only
testWidgets('the Settings button is on home only', …);
testWidgets('nothing overflows at 420 × 540 in English and in Russian, on home and in each section', …);
// existing tests of name, code, folder, selects and switches: open the section first, then as before
```

- [ ] **Step 2: Run them and see them fail** — `flutter test test/window_test.dart`. Expected: FAIL.

- [ ] **Step 3: Implement** the two files, the window, the removals and the keys.

- [ ] **Step 4: Run the whole suite and the analyzer.** Expected: PASS, clean.

- [ ] **Step 5: Look without a device** — `docs/lessons.md` "Look at a screen without a device":
  - Paint `DesktopWindow` at 420 × 540 and 810 × 620, light and dark, into the scratchpad.
  - Compare with `designs/desktop/screens/mac-compact.png` and `mac-home.png`.
  - Do not commit the preview test.

- [ ] **Step 6: Commit** — message: `Computer: home is for sending, the settings have their own page`.

---

### Task 5: Review and composer pages

**Files:**
- Modify: `app/lib/src/sheets.dart` (`pageRoute`, `showPage`)
- Create: `app/lib/src/transfer_parts.dart` (`TransferScaffold`, `SectionHead`, `FileKind`, `fileKind`, `FileTile`, `NameChip`)
- Create: `app/lib/src/send_page.dart` (`SendPage`)
- Create: `app/lib/src/compose_page.dart` (`ComposePage`, `showComposer`)
- Modify: `app/lib/src/popups.dart`:
  - `_put` takes `required Route<void> Function() open` in place of its `builder`, so each caller picks its route: `pageRoute` for the send, `panelRoute(context, dismissible: false, …)` for the others, as today.
  - `PopupHost` pushes `SendPage` with `pageRoute`.
  - `SendPopup`'s body moves into `SendPage`; `SendPopup` is removed.
- Modify: `app/lib/src/home_screen.dart`, `app/lib/src/window.dart`: **Send text** uses `showComposer`.
  - Remove `showSendText` and `_SendTextBox` from `widgets.dart`, with their tests.
- Modify: `app/lib/src/ios_shell.dart`: the source choice and the preparing step become pages.
- Modify: `app/lib/src/l10n.dart`, `app/test/l10n_test.dart`
- Test: create `app/test/send_page_test.dart` (move the `SendPopup` tests of `popups_test.dart` here), create `app/test/compose_page_test.dart`, `app/test/ios_shell_test.dart`, `home_screen_test.dart`, `window_test.dart`

**Interfaces:**
- Consumes: Task 1 palette, `Symbol.send`, `minus`, `image`, `film`, `file`, `folder`, `chevronRight`, `AppButtonKind`; `Steady`, `kPopupSettle`.
- Produces:
  - `Route<T> pageRoute<T>(BuildContext context, {required WidgetBuilder builder})`: `MaterialPageRoute` on a phone, a 150 ms fade (`PageRouteBuilder`, opaque) on a computer.
  - `Future<T?> showPage<T>(BuildContext context, {required WidgetBuilder builder})`.
  - `TransferScaffold({required String title, String? meta, required List<Widget> body, required List<Widget> actions, String? note, Widget? top})`
  - `SectionHead(String title, {String? trailing})`
  - `enum FileKind { image, video, other }`; `FileKind fileKind(String name)`: image for jpg, jpeg, png, heic, heif, gif, webp, bmp, tif, tiff; video for mp4, mov, m4v, avi, mkv, webm, 3gp; case-insensitive.
  - `FileTile(String name, {double size = 40})`: radius 10, symbol 22. image → `goodSoft` with `good` `Symbol.image`; video → `tint` with accent `Symbol.film`; other → `soft` with muted `Symbol.file`.
  - `NameChip(String name)`: 1-px line, radius 10, padding 8 × 12, muted `BrandMark` 18 and the name 15, weight 620.
  - `SendPage({required AppController app, required SendController send})`
  - `ComposePage({required Strings s, required List<String> recipients, required String initial})`
  - `Future<String?> showComposer(BuildContext context, {required Strings s, required List<String> recipients, required String initial})`: same contract as the old `showSendText`. Callers then run `send.sendText(text, draft: initial)` with `initial = send.unsentText ?? ''`.
  - l10n:
    - `reviewFiles` → `'Review files'`; `recipientHeading` → `'Recipient'`; `recipientsHeading` → `'Recipients'`; `filesHeading` → `'Files'`.
    - `perDevice` → `'per device'`; concrete in `Strings`: `String batchMeta(int count, int bytes, {required bool perDevice})` → the existing `filesOf(count, bytes)` (`'3 files · 50.2 MB'`), plus `' $perDevice'` when `perDevice` is true.
    - `composeTo` → `'To'`; `message` → `'Message'`; `chooseFiles` → `'Choose files'`; `preparingTitle` → `'Preparing files'`.

**`TransferScaffold`** (`transfers.css`, `designs/mobile/screens/android-review.png`, `designs/desktop/screens/mac-review.png`):
- Scaffold `paper`, SafeArea. A scrolling body, then a footer.
- Body, in this order:
  - `top`, if given;
  - the title, `(width * 0.078).clamp(27, 35)` on a phone and 36 on a computer, weight 690, letter spacing −0.8;
  - `meta`, 15, muted;
  - a 22 gap, then the sections, 22 apart.
- Body padding: `pageGutter` on a phone, 56 on a computer. From 600 wide the body is at most 740 wide, centred.
- Footer: `bar` colour, a 1-px line above, padding 14.
  - `note`: 13, muted, centred, above the buttons.
  - Buttons are 48 high, radius 10. One button: full width. Two: a Row of `Expanded` with a 12 gap.
  - From 600 wide the buttons stand at the right, each at least 130 wide.

**Review** (`SendPhase.choosing`):
- Title `reviewFiles`, meta `batchMeta(n, view.bytes, perDevice: view.targets.length > 1)`.
- Recipients section: `SectionHead(recipientHeading or recipientsHeading)` and a `Wrap` of `NameChip`s.
- Files section: `SectionHead(filesHeading, trailing: s.files(n))`, then a card (`surface`, radius 15, 1-px line).
  - Each row: `FileTile`, the name (16, weight 620, wraps), the size (13, muted), and a minus `IconAction` labelled `s.leaveOut(name)` → `send.leaveOut(i)`.
- Footer note: `s.afterTransfer` while `send.running`.
- Actions: **Cancel** (base) → `closeShown`; **Send** (primary, `Symbol.send`) → `sendPrepared`.
- Back (Android) and Escape mean Cancel.
- After Send, the same route shows the old popup body (its line, device rows, file rows, Close and Stop sending under `Steady`, title `filesOf(…)`) inside `TransferScaffold`. Task 6 replaces that body.

**Composer** (`designs/mobile/screens/android-compose.png`, `designs/desktop/screens/mac-compose.png`):
- `top`: a **Cancel** link (pops null).
- Title `sendTextTitle`; no meta.
- A row: `composeTo` (15, muted) and the `NameChip`s.
- `message` label (14, weight 650), then the field:
  - multiline; at least 5 lines on a phone, at least 220 high and filling the page on a computer;
  - `surface` ground, 1-px muted border, radius 13, padding 13 × 14, hint `textPlaceholder`.
- While `utf8.encode(text).length > kMaxTextBytes`: `textTooLong` under the field in `danger`.
- Footer: **Send text** (primary, `Symbol.send`); off while the text is blank or over the limit; pops the text as typed.

**iPhone and iPad** (`designs/mobile/screens/iphone-source.png`, `iphone-preparing.png`):
- `IosShell.chooseFiles` asks for the source with `showPage`:
  - a **Cancel** link at the top, title `chooseFiles`;
  - two cards (`surface`, radius 15): icon box 44 `tint` with `Symbol.image` + `photosAndVideos`, and with `Symbol.folder` + `fromFiles`; label 17, weight 650; `chevronRight`.
- Preparing is a `pageRoute`: title `preparingTitle`, a spinner + `preparingFiles`, **Cancel** → `_cancelPick` as today.
- The "could not be read" panel stays as it is.

- [ ] **Step 1: Write the failing tests**

```dart
// send_page_test.dart
testWidgets('the review names every recipient and lists every file with its size', …);
  // targets [MacBook Pro, iPad, Windows laptop]; files Itinerary.pdf 2400000,
  // Coast.jpg 5800000, Harbour walk.mp4 42000000
  // → 'Review files', '3 files · 50.2 MB per device', 'Recipients', 3 × NameChip,
  //   'Files', '3 files', each name and size
testWidgets('one recipient: Recipient, and no per device', …);   // '1 file · 2.4 MB'
testWidgets('the minus takes that file out', …);                  // semantics 'Don’t send Coast.jpg' → ['leaveOut 1']
testWidgets('Cancel gives the list up, Send sends it', …);        // ['closeShown'] / ['sendPrepared']
testWidgets('Back is Cancel', …);                                 // handlePopRoute → ['closeShown']
testWidgets('while another send runs the review says it starts after it', …);
test('files get their kind', () {
  expect(fileKind('Coast.JPG'), FileKind.image);
  expect(fileKind('Harbour walk.mp4'), FileKind.video);
  expect(fileKind('notes'), FileKind.other);
});
testWidgets('at 320 × 568 in Russian nothing overflows; at 700 wide the buttons stand right, at least 130 wide', …);

// compose_page_test.dart
testWidgets('the composer names its recipients and is off while blank', …); // '  ' off, 'hi' on
testWidgets('Send text gives back the text as typed, lines and all', …);    // 'line 1\nline 2'
testWidgets('a text over the limit says so and cannot be sent', …);         // 'a' * (kMaxTextBytes + 1)
testWidgets('Cancel gives back nothing', …);
testWidgets('it opens with the text that did not go', …);

// ios_shell_test.dart
testWidgets('Send file on an iPhone asks for the source on its own page', …); // 'Choose files', both rows
testWidgets('preparing has its page and Cancel stops it', …);                  // existing, adapted
// home_screen_test.dart and window_test.dart:
testWidgets('Send text opens the composer and sends what it gives back, with the draft it showed', …);
```

- [ ] **Step 2: Run them and see them fail.** Expected: FAIL.

- [ ] **Step 3: Implement** as described.

- [ ] **Step 4: Run the whole suite and the analyzer.** Expected: PASS, clean.

- [ ] **Step 5: Native check.**
  - iPhone and iPad simulator with `tool/ios_drive`, the sample code, and a played receiver:
    1. **Send file** → **Choose files** page → **Photos and videos** → pick two → preparing page → review with the chip → **Cancel** back home.
    2. **Send text** → composer → type → **Send text** reaches the played device.
  - Emulator: **Send file** → Android's picker → review → **Cancel**.
  - Pictures to the scratchpad; the report lists **Seen** / **Not seen**.

- [ ] **Step 6: Commit** — message: `Files are reviewed and texts written on their own pages`.

---

### Task 6: The sending page: each device with its files and progress

**Files:**
- Modify: `app/lib/src/send_controller.dart`:
  - `DeviceView` and `SendView` get new fields.
  - One `_rowOf(_Send send, _Send? front)` serves `_viewOfOne` and `_viewOfSeveral`; `_viewOfOne` now returns its one row in `devices`.
  - `_Group` gets `endedAt`, set when its last send ends.
- Modify: `app/lib/src/transfer.dart` (`Transfer.meter`)
- Modify: `app/lib/src/send_page.dart`:
  - The progress layout replaces the old body.
  - New functions `sendHeading`, `rowState`, `notFoundAdvice`.
- Modify: `app/lib/src/transfer_parts.dart` (`Meter`, `StatusRow`, `FileStatusList`)
- Modify: `app/lib/src/popups.dart`: remove `DeviceRow`, `_DeviceRows`, `_Line`. `FileRow`/`FileRows` stay for `ArrivalPopup` until Task 8.
- Modify: `app/lib/src/l10n.dart`, `app/test/l10n_test.dart`
- Test: `app/test/send_controller_test.dart`, `app/test/send_page_test.dart`, `app/test/transfer_test.dart`

**Interfaces:**
- Consumes: Task 5 `TransferScaffold`, `SectionHead`, `FileTile`, `SendPage`; `Steady`; `SendStage` (`send_runner.dart`); `SendResult`, `SendEnd`.
- Produces:
  - `DeviceView` adds (all optional, defaults shown):
    - `SendStage? step` — while under way: looking, asking or sending;
    - `bool away = false` — waiting because its last try did not reach it;
    - `bool busy = false` — with `away`: it answered busy;
    - `Duration? left` — how long it is still waited for;
    - `SendResult? result` — how it ended.
  - `SendView` adds `OfferKind kind = OfferKind.files` and `DateTime? ended`.
  - `String Transfer.meter(Strings s)` and, concrete in `Strings`, `String meter({required int done, required int total, int? speed, Duration? left})` → `[progressOf(done, total), if (speed != null) this.speed(speed), if (left != null) timeLeft(left)].join(' · ')`.
  - `String sendHeading(SendView view, Strings s)`
  - `enum RowTone { quiet, live, wait, good, bad }`
  - `({String label, RowTone tone}) rowState(DeviceView row, Strings s)`
  - `String? notFoundAdvice(SendView view, Strings s)`
  - `Meter({required double fraction, required String line, required String label, double thickness = 5})`: the bar is named `label` for a screen reader.
  - `StatusRow({required String name, required String label, required RowTone tone, String? under, String? hint, Widget? meter, Widget? files, bool? open, VoidCallback? onTap})` — one device's row: `under` stands under the name, `open` null means no chevron. `SendPage` builds it from a `DeviceView` with `rowState`; `ArrivalPage` (Task 8) builds the sender's row with it.
  - `FileStatusList({required SendView view, required int row, required Strings s})` — the files of row `row`, as described below.
  - l10n, new:
    - headings: `sendingFilesTitle` → `'Sending files'`; `sendingTextTitle` → `'Sending text'`; `waitingForApproval` → `'Waiting for approval'`; `filesSent` → `'Files sent'`; `textSentTitle` → `'Text sent'`; `partiallyDelivered` → `'Partially delivered'`; `transferIncomplete` → `'Transfer incomplete'`; `waitExpired` → `'Wait expired'`; `sendingStopped` → `'Sending stopped'`; `waitingForDevice` → `'Waiting for a device'`; `waitingForBusy` → `'Waiting for a busy device'`; `waitingTurn` → `'Waiting its turn'`.
    - row and file words: `deviceUnavailable` → `'Device unavailable'`; `deviceBusyState` → `'Device busy'`; `sendingNow` → `'Sending'`; `fileQueued` → `'Queued'`; `textKind` → `'Text'`; `hide` → `'Hide'`.
    - hints and notes:
      - `String waitHelp(String name, Duration left)` → `'Open File Syncer on $name. Sending resumes when it answers. ${capitalised timeLeft(left)}.'`
      - `String busyHelp(String name, Duration left)` → `'Sending resumes when $name finishes its current transfer. ${capitalised timeLeft(left)}.'`
      - `askHelp` → `'The recipient can save or decline this batch.'`
      - `stopsAllRemaining` → `'Stops this send for all remaining recipients.'`
      - `completedStay` → `'Completed files stay on each device.'`
    - counts: `String deliveredCount(int done, int total)` → `'$done/$total delivered'`; `String filesFor(String name)` → `'Files for $name'`; `String confirmedOf(int sent, int total)` → `'Confirmed files: $sent of $total'`.
  - l10n, changed English: `deviceSent` → `'Delivered'`; `deviceWaits` → `'Up next'`; `briefLost` → `'Connection lost'`. Changed in all three languages (it is concrete in `Strings`): `partThen(sent, total, why)` → `'$why · ${briefPart(sent, total)}'`, so a row reads "Connection lost · 1 of 3 sent".

**Heading** (`sendHeading`; the first rule that matches):
1. `choosing` → `reviewFiles`.
2. A row under way with step looking or sending → `sendingTextTitle` for a text, else `sendingFilesTitle`.
3. A row under way with step asking → `waitingForApproval`.
4. Rows waiting: any `busy` → `waitingForBusy`; any `away` → `waitingForDevice`; else `waitingTurn`.
5. All rows sent → `textSentTitle` / `filesSent`.
6. Any `result.end == SendEnd.cancelled` → `sendingStopped`.
7. No row sent and no `result.sent > 0`: any end `notFound` or `busy` → `waitExpired`; else `transferIncomplete`.
8. Else → `partiallyDelivered`.

**Row state** (`rowState`):

| Row | Label | Tone |
|---|---|---|
| under way, sending | `percent(done, total)` (`'0%'` without progress) | live |
| under way, looking | `deviceLooking` | quiet |
| under way, asking | `waitingForApproval` | wait |
| waiting, busy | `deviceBusyState` | wait |
| waiting, away | `deviceUnavailable` | wait |
| waiting, its turn | `deviceWaits` | quiet |
| sent | `deviceSent` | good |
| failed | `row.line(s)` | bad |

Hint under a row: away → `waitHelp(name, left)`; busy → `busyHelp(name, left)`; asking → `askHelp`.

`notFoundAdvice` covers the rows whose `result.end == SendEnd.notFound`:
- none → null;
- one → `notFoundVpn(name)` if its `result.vpn`, else `notFound(name)`;
- several → `'${werentFound(names)} ${anyVpn ? vpnMayHide : notFoundCheck}'`.

It stands as a note under the devices section (builder's call 5).

**Layout** (`designs/mobile/screens/android-sending.png`, `android-sending-one.png`, `android-waiting-approval.png`, `android-mixed-result.png`, `ipad-transfer-wide.png`, `designs/desktop/screens/mac-sending.png`):
- Meta: `textKind` for a text, else `batchMeta(files, bytes, perDevice: rows > 1)`.
- Section head: `recipientHeading` or `recipientsHeading`, with `trailing: deliveredCount(sent, rows)` when there are several rows.
- `StatusRow`:
  - Icon box 39 with `BrandMark`; the name 17, weight 630; `sendingNow` (13, muted) under the name while live.
  - The label in its tone colour, with a check 14 before it when good.
  - For files, a chevron (`chevronDown` / `chevronUp`).
  - A live row has a 40 % `tint` ground and a 3-px accent bar on the left; a waiting row has a 3-px `warning` bar.
  - Under a live row, a `Meter`: a 5-px track and `progress.meter(s)` (13, muted), labelled with the device's name. Then the hint.
- `FileStatusList` for the selected row:
  - Under way: `view.files`.
    - going: `percent(through, bytes)` and a 4-px `Meter` labelled with the file's name.
    - done: `fileSent` with a check, good.
    - waiting: `fileQueued`.
    - failed: `fileFailed`, bad.
  - Sent: every file `fileSent`.
  - Waiting: every file `fileQueued`.
  - Failed, several devices: `confirmedOf(result.sent, result.total)` (the sender's proven count).
  - Failed, one device: `view.files` with their stages; failed or waiting files say `fileNotSent`.
- Selection (state of `SendPage`):
  - At first the live or asking row is selected, else the first failed or waiting row, else the first row.
  - Details are open when a row is sending.
  - When a row starts sending it is selected and opened; when the send turns to waiting or asking, the details close.
  - A tap on the selected row opens or closes it; a tap on another row selects and opens it.
  - A text's rows have no chevron and never open.
- Narrow (page width < 600): the open row's files stand inside its row.
- From 600: a Row of the devices (flex 95), a 19 gap, and the files (flex 105).
  - The files pane: `SectionHead(several ? filesFor(name) : filesHeading, trailing: files(n))` and the selected row's list, always shown (builder's call 12).
  - No files inside the rows.
- Footer:
  - Over: **Close** → `closeShown`. Note `completedStay` when the heading is `sendingStopped`.
  - Otherwise: **Stop sending** (`AppButtonKind.stop`, `Symbol.stop`) → `stopShown`, and **Hide** → `closeShown`, both through `Steady`'s `late`. Note `stopsAllRemaining` with several rows.
- Back and Escape mean **Close** when over, otherwise **Hide**, ignored while `Steady` settles.
- The controller's 2-second close after full success stays.

- [ ] **Step 1: Write the failing tests**

```dart
// send_controller_test.dart — group('what the page of a send shows')
test('a send to one device has one row', …);                 // devices.single: name, underWay, step sending
test('a row that is asked about there says so', …);           // step == SendStage.asking
test('a device that does not answer waits with its time left', …); // waiting, away, left == waitFor - elapsed
test('a busy device waits as busy', …);                       // away && busy
test('a finished row carries how it went', …);                // lost after 1 of 3: result.end connectionLost,
                                                              // result.sent 1; line(en) == 'Connection lost · 1 of 3 sent'
test('the view tells a text from files and knows when it ended', …); // kind text; ended == now() at the end
// transfer_test.dart
test('the meter line has no percent', …);                     // '21.2 MB of 50.2 MB · 4.2 MB/s · about 1 min left'

// send_page_test.dart
test('the heading says what the send does', …);               // one SendView fixture per rule 1–8
testWidgets('a live row shows its percent, Sending, and a meter named after the device', …);
testWidgets('on a phone the live device opens with its files inside its row', …);
  // 400 wide: file rows lie between this row's name and the next row's name
testWidgets('from 600 wide the files stand beside the devices, for the selected one', …);
  // 700 × 900: 'Files for iPad'; tap MacBook Pro → 'Files for MacBook Pro'
testWidgets('a waiting row says what to do and for how long', …);
  // 'Device unavailable', 'Open File Syncer on Windows laptop. Sending resumes when it answers. About 10 min left.'
testWidgets('a device that was not found says what to check', …);  // notFound(name); with vpn: notFoundVpn(name)
testWidgets('a failed device of several shows its confirmed files', …); // 'Confirmed files: 1 of 3'
testWidgets('Stop sending stops this send, Hide only hides it', …);    // after 600 ms: ['stopShown'] / ['closeShown']
testWidgets('a tap in the first 600 ms after Send does nothing', …);   // Review Focus 4
  // choosing → tap Send → phase underWay → tap where Stop sending is, at 300 ms
  // → calls == ['sendPrepared']; at 700 ms the tap stops
testWidgets('Back hides a send under way and closes one that is over', …);
testWidgets('several devices: the note says Stop sending stops all of them', …);
testWidgets('over: one Close; stopped: completed files stay', …);
testWidgets('nothing overflows at 320 × 568 in Russian or in a 420 × 540 window', …);
  // 3 rows of 30 characters, 3 long file names
```

- [ ] **Step 2: Run them and see them fail.** Expected: FAIL.

- [ ] **Step 3: Implement** as described; delete the moved `SendPopup` tests that only tested the old layout.

- [ ] **Step 4: Run the whole suite and the analyzer.** Expected: PASS, clean.

- [ ] **Step 5: Native check on the emulator** — three files to two played receivers, one behind a slow wire. Expected:
  - the live row's percent, meter and files;
  - "Up next" on the other device;
  - **Hide**, then the status tap reopens the page;
  - stopping the slow played device mid-way shows `Connection lost · 1 of 3 sent`;
  - landscape (≥ 600 wide) shows the two panes.
  - Pictures to the scratchpad; **Seen** / **Not seen** in the report.

- [ ] **Step 6: Commit** — message: `Sending shows each device with its own files and progress`.

### Task 7: Activity: what runs, what waits, the last result

**Files:**
- Modify: `app/lib/src/send_controller.dart`:
  - add `active`, `latest`, `canShowLatest`, `showLatest`;
  - `_latest` is the last group that ended;
  - `_Group.endedAt` and `_lastSent` take the same `now()` in `_finish`.
- Create: `app/lib/src/activity.dart` (`ActivityTone`, `ActivityFiles`, `ActivityView`, `activityOf`, `ActivityCard`, `StatusArea`, `ActivityPane`, `ProblemNote`)
- Modify: `app/lib/src/home_screen.dart` (the foot is `StatusArea`), `app/lib/src/desk_home.dart` (the Activity column is `ActivityPane`)
- Remove: `statusOf`, `statusView` (`widgets.dart`) and `StatusView` (`parts.dart`), with their tests. `text.dart`'s `status()` and `statusLine` stay: `AppController.status` uses them.
- Modify: `app/lib/src/l10n.dart`, `app/test/l10n_test.dart`, `app/test/fakes.dart`:
  - FakeSend gets `activeView`, `latestView` and `latestShowable`;
  - `showLatest` records `'showLatest'`.
- Test: `app/test/send_controller_test.dart`, create `app/test/activity_test.dart`, `home_screen_test.dart`, `window_test.dart`

**Interfaces:**
- Consumes: Task 6 `sendHeading`, `rowState`, `notFoundAdvice`, `DeviceView` fields, `SendView.kind`, `SendView.ended`; Task 5 `SectionHead`, `FileTile`; Task 1 `AppButtonKind.stopLink`, `Symbol.checkCircle`, `clock`, `alert`, `send`, `download`, `chevronRight`, `wifi`.
- Produces:
  - In `SendController`:
    - `SendView? get active` — the send in front, as its page would show it, hidden or not; null when none.
    - `SendView? get latest` — the last send that ended (files or text), kept until the next ends.
    - `bool get canShowLatest` — `latest` is files, it is not shown, and no review is open.
    - `void showLatest()` — opens its page; it stays until Close, with no 2-second close.
  - `enum ActivityTone { live, wait, good, bad }`
  - `ActivityFiles({required int count, required int bytes, required List<FileView> files})`
  - `ActivityView({required String title, String subtitle = '', required ActivityTone tone, required Symbol symbol, double? fraction, String? barLabel, List<String> notes = const [], String? alert, String? stopLabel, VoidCallback? onStop, VoidCallback? onOpen, ActivityFiles? files})`
  - `ActivityView? activityOf(AppController app, SendController send)`
  - `ActivityCard({required ActivityView view, required Strings s})`
  - `StatusArea({required AppController app, required SendController send})` — the phone's foot.
  - `ActivityPane({required AppController app, required SendController send, required bool wide})` — the computer's column.
  - `ProblemNote(String text, {required bool danger})`
  - l10n:
    - `stopAllWaiting` → `'Stop all waiting sends'`
    - `String sendsWaiting(int count)` → `'$count sends waiting'` (plural forms for Russian and Serbian)
    - `String deliveredTo(String names)` → `'Delivered — $names'`
    - `showDetails` → `'Show details'`
    - `String failedDevice(String name, String why)` → `'$name — $why'`

**`activityOf`** — the first that applies (`designs/mobile/transfers.js` `summary`):
1. **`send.active`:**
   - title: `sendHeading(active)`.
   - subtitle: `toTarget(<row under way>)`, then `' · ${deliveredTo(names(sent rows))}'` when any row is sent.
   - tone: wait if that row is asking, else live; symbol `clock` or `send`.
   - bar: `fraction` = that row's `progress.fraction`, `barLabel` = its name.
   - stop: `stopLabel` `stopSending`, `onStop` `send.cancel`.
   - `onOpen`: `send.showCurrent` when `send.canShowCurrent`.
2. **`app.receiving != null`:**
   - title: `app.receiving` (Task 8 makes it `receivingFiles` with a sender).
   - tone live, symbol `download`, `fraction` from `app.receivingProgress`.
   - stop: `stopReceiving` → `app.cancelReceiving` when `app.canCancelReceiving`.
   - `onOpen`: `app.showArrival` when `app.canShowArrival`.
3. **`send.waiting`:**
   - title: `waitingForBusy` when every target is busy, else `waitingForDevice`.
   - subtitle: `[names(targets), timeLeft(left), if have: deliveredTo(names(have))].join(' · ')`.
   - notes: `sendsWaiting(count)` when count > 1; `vpnMayHide` when `vpn`.
   - alert: `send.lastSent!.$1` when `!send.lastSentOk` and `lastSent.$2` is not before `waiting.since` (today's rule).
   - tone wait, symbol `clock`.
   - stop: `stopAllWaiting` → `send.cancelWaiting`.
   - `onOpen`: `send.showCurrent` when `send.canShowCurrent`.
4. **The newest result** of these three, by their times (on a tie, the one listed first wins):
   1. **`send.latest`** (time: its `ended`):
      - title: `sendHeading`; tone good if `ok`, else bad; symbol `checkCircle` or `alert`.
      - subtitle when ok: `toTarget(names(targets))`.
      - subtitle otherwise: `failedDevice(name, row.line(s))` for each failed row, joined `' · '`, then the delivered part as in 1.
      - notes: `notFoundAdvice`.
      - `onOpen`: `send.showLatest` when `canShowLatest`.
      - files: `ActivityFiles` for a files send.
   2. **A line of `send.lastSent` with no send behind it** (time: `lastSent.$2`, later than `latest?.ended`): "Choose a device…", "The text is too long…", "Something went wrong.":
      - title: the line; tone bad unless `lastSentOk`; symbol `alert` or `checkCircle`.
   3. **`app.lastReceived`** (time: its `$2`), as today's status says it:
      - title `readyLast(what, when(at, app.now()))`; tone good; symbol `download`.
      - Task 8 replaces this one with the last arrival and the text receipt.
5. Otherwise null.

**Look** (`designs/mobile/screens/android-hidden-wait.png`, `designs/desktop/screens/mac-home-active.png`, `mac-home-waiting.png`, `mac-home.png`):
- `ActivityCard`:
  - `surface`, radius 16 (14 on a computer), 1-px line, padding 14.
  - Top row:
    - icon box 34, radius 10 — live: `tint` + accent; wait: `warningSoft` + `warning`; good: `goodSoft` + `good`; bad: `dangerSoft` + `danger`;
    - the title (16, weight 650, `Semantics(liveRegion: true)` so a new heading is announced once) and the subtitle (13, muted, wraps);
    - a `chevronRight` 16 when `onOpen` is set; then the whole row is one button labelled `'$title, $subtitle'` with hint `showDetails`.
  - Then: a 5-px bar named `barLabel`; the notes (13, muted); the alert (13, `danger`).
  - Last, the stop link (`AppButtonKind.stopLink`).
- `ProblemNote`: `alert` symbol 16 and the text, 13; `danger` or `warning` colour; on `dangerSoft` or `warningSoft`, radius 10.
- `StatusArea` (phone):
  - `ProblemNote(app.problem, danger: true)` (builder's call 6: no hint here).
  - Then the card. With no card: no targets → muted `BrandMark` 18 + `chooseDeviceFirst`; else `good` `Symbol.wifi` 18 + `ready`.
- `ActivityPane` (computer):
  - `ProblemNote(app.problem, danger: true)`, then `ProblemNote(app.hint, danger: false)`, then the card or `noTransfersYet` (14, muted).
  - When `wide` and the view has `files`: `SectionHead(batchMeta(count, bytes, perDevice: false))` and a card of rows (`FileTile` 34, name, size).

- [ ] **Step 1: Write the failing tests**

```dart
// send_controller_test.dart
test('the last send stays after it ended and opens again', …);
  // ok send → after closeAfter shown == null; latest.phase over, ok; canShowLatest;
  // showLatest() → shown is that send; closeShown() → canShowLatest again
test('a text is the latest too, but has no page', …);           // canShowLatest false
test('active is the send in front, its page shown or not', …);  // closeShown() mid-send → active != null; at the end null

// activity_test.dart (FakeApp/FakeSend values, no timers)
test('nothing yet: no card', …);
test('a send under way: heading, to whom, who has it, a bar named after the device, Stop sending', …);
  // onStop() → FakeSend.calls contains 'cancel'
test('sending comes before receiving, and its Stop stops only the send', …);  // Review Focus 5
  // title 'Sending files'; onStop → 'cancel'; FakeApp.calls lacks 'cancelReceiving'
test('waiting: the soonest end, who has it, how many sends, Stop all waiting sends', …);
  // targets [Windows laptop], left 10 min, have [MacBook Pro, iPad], count 2
  // → subtitle 'Windows laptop · about 10 min left · Delivered — MacBook Pro and iPad'
  //   notes contains '2 sends waiting'; onStop → 'cancelWaiting'
test('a VPN while waiting is said', …);
test('a send that failed while others wait is said in red', …);
test('the last result: all went, and partly', …);
  // partly: 'iPad — Connection lost · 1 of 3 sent · Delivered — MacBook Pro and Windows laptop'
test('a newer line without a send replaces an older result', …);  // textTooLong, tone bad
test('what arrived last is said as today, when it is the newest', …);
  // lastReceived ('3 files from Pixel 8', 14:05 today) after latest.ended
  // → title 'Last received: 3 files from Pixel 8, today at 14:05.', tone good
// home_screen_test.dart / window_test.dart
testWidgets('the phone shows a problem above the card, and no notifications hint', …);
testWidgets('the computer shows a problem and the notifications hint above the card', …);
testWidgets('the idle line asks for a device while none is ticked', …);
testWidgets('the card opens the details', …);           // 'showCurrent' / 'showLatest'
testWidgets('a computer with nothing yet says No transfers yet', …);
testWidgets('the last files are listed at 810 wide and not at 600', …);
```

- [ ] **Step 2: Run them and see them fail.** Expected: FAIL.

- [ ] **Step 3: Implement** as described.

- [ ] **Step 4: Run the whole suite and the analyzer.** Expected: PASS, clean.

- [ ] **Step 5: Native check on the emulator:**
  - a send to a stopped played device, then **Hide** → the waiting card with **Stop all waiting sends**;
  - start the device → the page reopens once, as today;
  - after success the card says **Files sent** and opens the result.
  - Pictures to the scratchpad; **Seen** / **Not seen**.

- [ ] **Step 6: Commit** — message: `Home shows what runs, what waits and how the last transfer went`.

---

### Task 8: Receiving: the question, the arrival and a received text

**Files:**
- Modify: `app/lib/src/controller.dart` — the only task that edits it (a merge point with encryption). The new members go in one block after `showArrival`; the rest are small changes in place:
  - `Arrival` gets `stopped` and `ended`; `_Coming` gets `stopped` and `ended`.
  - `cancelReceiving` marks `stopped`.
  - `_endArrival` stamps `ended` and keeps a snapshot in `_lastArrival`.
  - `_showText` and `_saveText` set `_textReceipt`.
  - New: `incoming`, `lastArrival`, `canShowLastArrival`, `showLastArrival`, `TextReceipt`, `textReceipt`.
- Create: `app/lib/src/arrival_page.dart` (`ArrivalPage`)
- Modify: `app/lib/src/transfer_parts.dart`:
  - `TransferScaffold` lays out three buttons;
  - add `folderShown`.
- Modify: `app/lib/src/in_app.dart`:
  - `ask` becomes a full page;
  - `showText` is a page on a phone and a box on a computer (Windows).
- Modify: `app/lib/src/popups.dart`:
  - `PopupHost` gets an optional `String home = ''` and pushes `ArrivalPage` with `pageRoute`;
  - remove `ArrivalPopup`, `FileRows`, `FileRow`.
- Modify: `app/lib/src/window.dart` (passes `home` to `PopupHost`)
- Modify: `app/lib/src/activity.dart` (incoming live and results, text receipts, `folderName`)
- Modify: `app/lib/src/l10n.dart`, `app/test/l10n_test.dart`, `app/test/fakes.dart` (FakeApp: `incoming`, `lastArrival`, `canShowLastArrival`, `showLastArrival` → `'showLastArrival'`, `textReceipt`)
- Test: `app/test/controller_test.dart`, create `app/test/arrival_page_test.dart`, `app/test/in_app_test.dart`, `app/test/activity_test.dart`, `popups_test.dart` (remove `ArrivalPopup` tests)

**Interfaces:**
- Consumes: Task 5 `TransferScaffold`, `SectionHead`, `FileTile`, `NameChip`, `pageRoute`; Task 6 `Meter`; Task 7 `activityOf`, `ActivityView`.
- Produces:
  - `Arrival` adds `bool stopped = false` and `DateTime? ended`.
  - In `AppController`:
    - `Arrival? get incoming` — the arrival whose files come in now, its page shown or not.
    - `Arrival? get lastArrival` — the last arrival that ended; kept until the next one ends.
    - `bool get canShowLastArrival` — `lastArrival != null && arrival == null`.
    - `void showLastArrival()` — `arrival` returns `lastArrival` until `closeArrival`; a new arrival ends that.
  - `class TextReceipt { const TextReceipt({required this.from, required this.at, this.copied = false, this.folder}); final String from; final DateTime at; final bool copied; final String? folder; }`
  - `TextReceipt? get textReceipt` — what was done with the last received text, set when its page or panel is answered:
    - a Copy that worked → `copied: true`;
    - Save as file, once `_saveText` wrote the file → `folder:` the folder's path;
    - Close → neither.
    - A failed Copy sets nothing: the text is shown again, as today.
  - `String folderShown(BuildContext context, AppController app, String path, {String home = ''})`:
    - on a phone: `s.filesFolder` on an iPhone or iPad, else `phoneFolderShown(path)`;
    - on a computer: `shortFolder(path, home, windows: app.windows)`.
  - `ArrivalPage({required AppController app, required String Function(String path) folderName})`
  - `activityOf(AppController app, SendController send, {required String Function(String path) folderName})` — the parameter is new. `StatusArea` and `ActivityPane` build it with `folderShown`; `ActivityPane` gets `required String home`, and `DeskHome` passes its `home`.
  - l10n:
    - `receivingFiles` → `'Receiving files'`; `filesSaved` → `'Files saved'`; `receivingStopped` → `'Receiving stopped'`; `receivingInterrupted` → `'Receiving interrupted'`
    - `fromHeading` → `'From'`; `saveToHeading` → `'Save to'`; `savingNow` → `'Saving'`
    - `receivedKept` → `'Completed files stay in your receiving folder.'`
    - `textCopied` → `'Text copied'`; `String textSavedTo(String folder)` → `'Text saved to $folder'`
    - `String savedCount(int saved, int count)` → `'$saved of $count saved'`
    - changed English: `stopReceiving` `'Stop'` → `'Stop receiving'`

**`ArrivalPage`** (`designs/mobile/screens/android-receiving.png`, `android-received.png`, `android-receive-stopped.png`):
- Title:
  - not over → `receivingFiles`;
  - `ok` → `filesSaved`;
  - `stopped` → `receivingStopped`;
  - else → `receivingInterrupted`.
- Meta: `batchMeta(count, bytes, perDevice: false)`.
- `SectionHead(fromHeading)` and one `StatusRow` for the sender:
  - live: percent, `savingNow`, and a `Meter` from `receivingProgress`;
  - over and ok: `fileSaved`, good;
  - otherwise: `savedCount(saved, count)`, bad.
- `SectionHead(filesHeading)` and the files: `fileSaved`, percent with a 4-px `Meter`, `fileQueued` or `fileNotReceived`.
- When over and ok: a line with `Symbol.folder` and `folderName(settings.folder)`.
- Footer:
  - not over: **Stop receiving** (`AppButtonKind.stop`) → `cancelReceiving`, and **Hide** → `closeArrival`, both through `Steady`;
  - over: **Close**, with note `receivedKept` when not ok.
- Back and Escape mean Hide or Close.

**The question** (`in_app.dart` `ask`; `designs/mobile/screens/android-incoming-offer.png`, `designs/desktop/screens/windows-incoming-offer.png`):
- A `pageRoute` with `PopScope(canPop: false)` as today.
- Title `askTitle`, meta `batchMeta(count, bytes, perDevice: false)`.
- `fromHeading` + a `NameChip`.
- `filesHeading` + a card of rows (`FileTile`, name, size) when the request lists its files.
- `saveToHeading` + `Symbol.folder` and the `folder` the shell passes.
- Footer: **Decline** (base), **Save** (primary, `Symbol.download`).

**A received text:**
- Phone (`android-received-text.png`): a page.
  - Title `receivedTextTitle`, meta `fromDevice(from)`.
  - A quote card: `surface`, radius 14, a 3-px accent bar on the left, padding 16, `SelectableText` 16, scrolling.
  - Footer: **Copy** (primary, `Symbol.copy`) full width, then **Save as file** and **Close** in a row.
- Windows (`windows-received-text.png`): a `Panel` box.
  - Title `textTitle(from)`; the text, at most 260 high, scrolling.
  - Actions: **Save as file**, **Copy** (primary); **Close** as a link at the left (`aside`).
- Back means Close (today's rule).
- `TransferScaffold` with three actions: from 600 wide all three in one row at the right; narrower, the first full width and the other two in a row under it.

**Activity additions:**
- Receiving under way uses `app.incoming`: title `receivingFiles`, subtitle `fromDevice(from)`, `barLabel` the sender.
- In rule 4, `app.lastReceived` gives way to two results: `app.lastArrival` (time: `ended`) and `app.textReceipt` (time: `at`). The newest of the four wins.
- An arrival result:
  - title as on its page; subtitle `fromDevice(from)`, plus `' · ${savedCount(saved, count)}'` when not ok;
  - tone good or bad; symbol `checkCircle` or `alert`;
  - `onOpen`: `showLastArrival` when `canShowLastArrival`;
  - `files`: its files.
- A receipt:
  - title `textSavedTo(folderName(folder))` when saved, `textCopied` when copied, else `receivedTextTitle`;
  - subtitle `fromDevice(from)`;
  - tone good; `Symbol.checkCircle`, or `Symbol.text` for a text that was only closed.

- [ ] **Step 1: Write the failing tests**

```dart
// controller_test.dart
test('an arrival stopped here says so', …);                      // cancelReceiving → lastArrival.stopped
test('the last arrival stays after its page closed and opens again', …);
  // 2 files saved, closeArrival → arrival null; lastArrival.saved == 2;
  // showLastArrival → arrival.over; closeArrival → null; a new arrival replaces it
test('incoming is there while files come in, page shown or not', …);
test('a copied text leaves a receipt, a failed copy does not', …);  // FakeShell copy throws once
test('a saved text leaves a receipt with its folder', …);
test('a closed text leaves a receipt with only its sender', …);  // copied false, folder null
// arrival_page_test.dart
testWidgets('the heading says how the arrival stands', …);       // four cases
testWidgets('Stop receiving stops this arrival, Hide keeps it', …); // ['cancelReceiving'] / ['closeArrival']
testWidgets('saved files say where they are', …);                // folder line when ok
testWidgets('a cut-off arrival counts what was saved', …);       // '1 of 3 saved'
testWidgets('nothing overflows at 320 × 568 in Russian', …);
// in_app_test.dart
testWidgets('the question is a page with the sender, the files, the folder, Decline and Save', …); // phone and Windows
testWidgets('the question cannot be backed away', …);
testWidgets('a received text is a page on a phone and a box on Windows', …);
testWidgets('Copy, Save as file and Close answer', …);           // existing, adapted
// activity_test.dart
test('receiving: from whom, a bar, Stop receiving', …);
test('the last arrival: Files saved, from whom, opens its page', …);
test('a text receipt says Text copied, where it was saved, or Received text', …);
test('the newest of the last send and the last arrival is shown', …);
```

- [ ] **Step 2: Run them and see them fail.** Expected: FAIL.

- [ ] **Step 3: Implement** as described.

- [ ] **Step 4: Run the whole suite and the analyzer.** Expected: PASS, clean.

- [ ] **Step 5: Native check on the emulator** — **Ask me first** on, with a played sender. Expected:
  - Three files → the question page, with a picture.
  - **Save** → the arrival page behind a slow wire.
  - **Hide** → the Activity card **Receiving files** → reopen → **Stop receiving** → **Receiving stopped**.
  - A played text → its page → **Copy** → home says **Text copied**.
  - **Save as file** → **Text saved to …**.
  - With the app in the background, the question's notification still answers once.
  - Pictures to the scratchpad; **Seen** / **Not seen**.
  - For the controller on the Windows laptop, later: the question page inside the window (it comes forward), the text box, Save and Copy.

- [ ] **Step 6: Commit** — message: `Receiving shows who sends what and where it goes, on its own page`.

---

### Task 9: The Mac question and text panels in the approved look

**Files:**
- Modify: `app/macos/Runner/Shell.swift`:
  - `Tint` takes the desktop palette;
  - the question panel gets the new layout;
  - the text panel takes the new colours.
- Modify: `app/lib/src/shell.dart` (`ChannelShell.ask` arguments; optional `String? home` defaulting to `Platform.environment['HOME'] ?? ''`)
- Modify: `app/lib/src/l10n.dart`, `app/test/l10n_test.dart`
- Test: `app/test/channel_shell_test.dart`

**Interfaces:**
- Consumes: Task 5 `fileKind`, `batchMeta`, `filesHeading`; Task 8 `fromHeading`, `saveToHeading`; `shortFolder`.
- Produces:
  - Channel `ask` arguments, each a string unless noted:
    - `title`, `meta`;
    - `fromTitle`, `from`;
    - `filesTitle`;
    - `files`: a list of at most 4 maps `{name, size, kind}`, where `kind` is `image`, `video` or `other`;
    - `more`: empty when there are 4 files or fewer;
    - `saveToTitle`, `folder` (short form);
    - `save`, `decline`.
  - The old `detail`, `count`, `size` and `text` arguments go.
  - l10n: `String moreFiles(int count)` → `'and $count more'`.

**Panel** (`designs/desktop/screens/mac-incoming-offer.png`):
- Width 425 as today, grows with its content.
- From the top:
  1. the heading 22, bold;
  2. `meta`, muted;
  3. `fromTitle` (13, semibold) and a chip with the device mark and `from`;
  4. `filesTitle` and up to four rows, each a 32 tile (kind as `FileTile`: image on `goodSoft`, film on `tint`, file on `soft`), the name and the size; then `more`, muted;
  5. `saveToTitle` and a folder symbol with `folder`;
  6. the buttons **Decline** and **Save** (primary, download symbol).
- Kept from today:
  - no keyboard focus (`takesKeys: false`);
  - buttons answer only a click;
  - `orderFrontRegardless` over other apps.
- `Tint`:
  - paper FFFFFF/252630, surface FFFFFF/22242E, soft F1F1F5/2B2E38;
  - ink 181C26/F3F2F8, muted 596172/B3B6C6, line D9DCE2/424550;
  - accent 4D43AC/B2A7FF, onAccent FFFFFF/211C3B;
  - good 097256/83DBB9, goodSoft E7F4EF/203B34, tint EFEDFC/312E47.
- Symbols added to Swift `Symbol`: `folder`, `download`, `image`, `film` (paths of Task 1 and `symbols.dart`).

- [ ] **Step 1: Write the failing test**

```dart
// channel_shell_test.dart
test('the question carries the files and the folder for the panel', …);
  // Incoming from 'Pixel 8', 6 files, folder '$home/Documents/File Syncer'
  // → args['meta'] == '6 files · …', args['files'].length == 4,
  //   args['files'][1] == {'name': 'Coast.jpg', 'size': '5.8 MB', 'kind': 'image'},
  //   args['more'] == 'and 2 more', args['folder'] == '~/Documents/File Syncer'
```

- [ ] **Step 2: Run it and see it fail.** Expected: FAIL.

- [ ] **Step 3: Implement** the Dart arguments, then the Swift panel.

- [ ] **Step 4: Run the whole suite and the analyzer**, and `(cd app && flutter build macos --debug)`. Expected: PASS, clean, built.

- [ ] **Step 5: Native check with a Mac throwaway copy** (Global Constraints), with `askFirst` true and a played sender on the copy's port with the sample code. Expected:
  - An offer of Itinerary.pdf, Coast.jpg and Harbour walk.mp4 shows the panel. Picture it with `screencapture -l <panel window id>`, in light and with `-AppleInterfaceStyle Dark`.
  - An offer of six files shows **and 2 more**.
  - The front app is unchanged before and after the panel appears: compare `lsappinfo info -only name $(lsappinfo front)`, which reads only and needs no permission.
  - Close each panel by ending the offer from the played sender (`done`), or by quitting the copy.
  - A played text: picture its panel, then quit the copy.
  - **Not seen** must include the clicks on Save, Decline and Copy: a script must not click.

- [ ] **Step 6: Commit** — message: `Mac: the question lists the files and says where they go`.

### Task 10: Phone settings in sections, with pages for the name and the language

**Files:**
- Modify: `app/lib/src/phone_settings.dart`:
  - sections This device, Receiving, Preferences, Updates;
  - a language page replaces `_LanguageSheet`.
- Modify: `app/lib/src/settings_parts.dart` (`SectionTitle`, `SettingsGroup`, `SettingRow`, `ChoiceRow`, `SwitchRow`, `Note` look)
- Modify: `app/lib/src/widgets.dart`: `showNameBox` is a page on a phone and a box on a computer. Same signature and result.
- Modify: `app/lib/src/update_parts.dart`:
  - `PhoneUpdateRows` in the Updates section;
  - `UpdatePopup` builds a `TransferScaffold` page on a phone and its `Panel` on a computer.
- Modify: `app/lib/src/popups.dart` (the update offer's route: `pageRoute` on a phone, `panelRoute` on a computer)
- Modify: `app/lib/src/l10n.dart`, `app/test/l10n_test.dart`
- Test: `app/test/phone_settings_test.dart`, `app/test/settings_parts_test.dart`, `app/test/update_parts_test.dart`, `app/test/widgets_test.dart`

**Interfaces:**
- Consumes: Task 5 `showPage`, `pageRoute`, `TransferScaffold`; Task 3 `Masthead(onBack:)`.
- Produces:
  - `Future<String?> showNameBox(BuildContext context, {required Strings s, required String name})` (unchanged).
  - `Future<void> showLanguagePage(BuildContext context, AppController app)`.
  - l10n: `preferences` → `'Preferences'`; `updateEvery` → `'The app checks for a new version every two hours.'`. Changed English: `updateToLatest` → `'Check for updates'`.

**Layout** (`designs/mobile/screens/android-settings.png`, `android-name.png`, `android-language.png`, `android-update.png`, `iphone-settings.png`):
- Top: `Masthead` with a back arrow, then "Settings" 34, weight 700.
- `SectionTitle`: 18, weight 700, 26 above it.
- `SettingsGroup`: `surface`, radius 16, 1-px line; rows separated by 1-px lines.
- `SettingRow`:
  - the label (13, muted) above the value (17, weight 650);
  - a trailing accent symbol, 20: `edit`, `folder` or `chevronRight`;
  - at least 64 high.
- `ChoiceRow`: the label 17 and a 22 radio. Chosen: accent disc with a check in `onAccent`; else a 1.5-px muted ring.
- `SwitchRow`: the label 17 and an accent switch.
- Section titles: `thisPhone` ('This phone', 'This iPhone', 'This iPad'), `receivingGroup`, `preferences`, `updates`.
- **This device** (`thisPhone`):
  - the name row (`deviceName`, the name, `edit`) → `showNameBox` → `app.setName`;
  - the code row and `Note(codeNote)` exactly as today (Task 15).
- **Receiving** (`receivingGroup`):
  - `ChoiceRow` `saveAutomatically` / `askMeFirst`, in a group that keeps its `Semantics` label `whenFilesArrive`;
  - the `saveTo` row (`folder`) → `app.chooseFolder` on Android, `app.showFolder` on an iPhone or iPad, as today;
  - on Android, `SwitchRow` `receiveInBackground`;
  - under the card, the note as today (Android: `phoneNoteBackground` while the switch is on, else `phoneNote`; Apple: `phoneNote`), then `app.hint` in `danger`, as today.
  - `backgroundTitle` and the `whenFilesArrive` section title go; remove `backgroundTitle` from `Strings` when unused.
- **Preferences:** the language row (`language`, the current language's name, `chevronRight`) → the language page.
- **Updates** (with an updater only):
  - the row `version(…)` with the update note or `updateToLatest`, and `chevronRight` → `checkNow`;
  - `SwitchRow(autoUpdate)`;
  - `Note(updateEvery)`.
- Name page:
  - a **Cancel** link at the top; title `deviceName`;
  - the field starts with the saved name, is focused, has `maxLength: kMaxNameLength` with its counter and `nameHint` under it;
  - footer **Save** (primary), off while blank. Cancel or a blank name gives back null.
- Name on a computer: a `Panel` with the same field, **Cancel** and **Save**.
- Language page:
  - title `language`;
  - `ChoiceRow`s for `languageChoices(s)` (System default first);
  - a tap applies at once (`chooseLanguage`) and the page stays, now in that language; Back returns.

- [ ] **Step 1: Write the failing tests**

```dart
// phone_settings_test.dart
testWidgets('the settings come in four sections in the design\'s order', …);
  // with FakeUpdater: 'This phone', 'Receiving', 'Preferences', 'Updates' (top to bottom);
  // FakeApp(apple: 'iPhone') without updater: no Updates, no 'Receive when closed'
testWidgets('the name has its own page; Cancel or a blank name keep the old one', …); // no 'setName'
testWidgets('Save on the name page saves the name', …);                               // 'setName Pixel 9'
testWidgets('the language page applies a choice at once', …);                         // 'setLanguage ru', title in Russian
testWidgets('Ask me first is a radio row', …);                                        // 'setAskFirst true'
testWidgets('nothing overflows at 320 × 568 in Russian with text at 1.3', …);
// update_parts_test.dart
testWidgets('the update offer is a page on a phone and a box on a computer', …);
  // phone: TransferScaffold with 'Update' and 'Not now'; computer: Panel
// widgets_test.dart
testWidgets('the name box on a computer keeps the old name on Cancel', …);
```

- [ ] **Step 2: Run them and see them fail.** Expected: FAIL.

- [ ] **Step 3: Implement** as described.

- [ ] **Step 4: Run the whole suite and the analyzer.** Expected: PASS, clean.

- [ ] **Step 5: Native check on the emulator:**
  - pictures of the settings in light and dark;
  - rename through the page;
  - Russian on the language page, then English again;
  - **Receive when closed** off and on: the listening notification goes and comes.
  - The Updates section shows only in a published build. Report it under **Not seen** unless "Try the updater without publishing" is run.

- [ ] **Step 6: Commit** — message: `Phone settings come in sections, with pages for the name and the language`.

---

### Task 11: Computer settings in sections

**Files:**
- Modify: `app/lib/src/desk_settings.dart` (three sections as cards)
- Modify: `app/lib/src/settings_parts.dart` (`DeskGroup`, `DeskRow`, `DeskSelect`, `DeskSwitch` look)
- Modify: `app/lib/src/update_parts.dart` (`DeskUpdateRow` in the Updates card)
- Remove when unused: `NameField` (`widgets.dart`), and `keepsRunning` from `Strings` and `phrases()`.
- Modify: `app/lib/src/l10n.dart`, `app/test/l10n_test.dart`
- Test: `app/test/window_test.dart`, `app/test/settings_parts_test.dart`, `app/test/update_parts_test.dart`

**Interfaces:**
- Consumes: Task 4 `DeskSettings`, `DeskSection`; Task 10 `showNameBox`; Task 1 `AppButtonKind.stop`.
- Produces:
  - `DeskGroup({required List<Widget> children, String? title})`: `title` becomes optional, because a section's own heading names its first card.
  - l10n: `receivingFolder` → `'Receiving folder'`; `quitApp` → `'Quit File Syncer'`; `quitNote` → `'Closing the window minimizes File Syncer. Quit to stop receiving.'`

**Layout** (`designs/desktop/screens/mac-settings.png`, `mac-settings-receiving.png`, `mac-settings-general.png`, `windows-settings-general.png`, `mac-name.png`, `windows-quit.png`):
- `DeskGroup`:
  - a title, when given, stands above the card: 16, weight 650, no small capitals;
  - the card: `surface`, radius 13, 1-px line, padding 0 × 16, 14 between cards;
  - rows at least 52 high, separated by 1-px lines;
  - the label 14, weight 600; values 14, muted.
- A `DeskSelect` is at most 58 % of the row. At 435 of content width or less, it stands under its label.
- **This device:**
  - `deviceName` with the name and **Change** → `showNameBox` → `app.setName`;
  - the code row `_Code` as today (Task 15).
- **Receiving:**
  - `receivingFolder`: `Symbol.folder` with the short path, **Change** → `app.chooseFolder`, and `showInFinder` with an arrow → `app.showFolder`;
  - the `DeskSelect`s `whenFilesArrive` and `afterSaved`.
- **General:**
  - `DeskSelect` language and `DeskSwitch` `startAtLogin`;
  - `DeskGroup(title: updates)` with `DeskUpdateRow` and `DeskSwitch(autoUpdate)`;
  - on Windows, a card with **Quit File Syncer** (`AppButtonKind.stop`) → `onQuit`, and `quitNote` under it.

- [ ] **Step 1: Write the failing tests**

```dart
// window_test.dart
testWidgets('This device shows the name and changes it in a box', …);
  // Change → Panel with field 'Jordan's MacBook Pro' → type, Save → 'setName …'
testWidgets('Receiving: the folder, Change and Show in Finder', …);  // 'chooseFolder' / 'showFolder'
testWidgets('at 420 wide a select stands under its label', …);
testWidgets('General: language, login, updates; on Windows Quit says what closing does', …);
  // tap 'Quit File Syncer' → onQuit called; quitNote present; no Quit on a Mac
testWidgets('every section holds at 420 × 540 in Russian', …);
```

- [ ] **Step 2: Run them and see them fail.** Expected: FAIL.

- [ ] **Step 3: Implement** as described.

- [ ] **Step 4: Run the whole suite and the analyzer.** Expected: PASS, clean.

- [ ] **Step 5: Look without a device** — paint the three sections at 420 × 540 and 810 × 620, light and dark, into the scratchpad. Compare with the design screens. Do not commit the preview test.

- [ ] **Step 6: Commit** — message: `Computer settings come in sections: this device, receiving, general`.

---

### Task 12: The computer's window: sizes, Mac title bar, Settings shortcut

**Files:**
- Modify: `app/macos/Runner/MainFlutterWindow.swift`:
  - `contentMinSize = NSSize(width: 420, height: 540)`;
  - `setContentSize(NSSize(width: 810, height: 620))`;
  - `titleVisibility = .hidden`;
  - `titlebarAppearsTransparent = true`;
  - `backgroundColor`: a dynamic `NSColor` — `FFFFFF` in light, `252630` in dark (the bar's colour).
- Modify: `app/macos/Runner/AppDelegate.swift`:
  - `@IBAction func openSettings(_ sender: Any?)` calls `showMainWindow()`, then `(mainFlutterWindow as? MainFlutterWindow)?.shell?.openSettings()`, as `showFolderFromMenu` does;
  - `setMenu(open:showFolder:quit:)` gets `settings:` and sets the title of the main menu's item whose action is `openSettings:`. The app menu is in English today; this one item then follows the app's language.
- Modify: `app/macos/Runner/Base.lproj/MainMenu.xib`: the "Preferences…" item (`id="BOF-NM-1cW"`, key `,`, today without an action, so greyed out) becomes "Settings…" with `<connections><action selector="openSettings:" target="Voe-Tx-rLC" id="…"/></connections>` (`Voe-Tx-rLC` is the app delegate; pick a new unique id).
- Modify: `app/macos/Runner/Shell.swift`:
  - `func openSettings()` invokes the channel method `openSettings`, as `showFolderFromMenu()` invokes `showFolder`;
  - `setMenu` passes the new `settings` argument on.
- Modify: `app/lib/src/shell.dart`:
  - `Shell` gets `set onOpenSettings(void Function()? handler)`, beside `onShowFolder`;
  - `ChannelShell` answers the incoming `openSettings` as it answers `showFolder`, and its `setMenu` sends `'settings': s.menuSettings`;
  - `PhoneShell`, `IosShell` and `WindowShell` store the handler and never call it.
  - Also update `app/lib/src/phone_shell.dart`, `ios_shell.dart`, `window_shell.dart` and `app/test/fakes.dart` (`FakeShell.openSettings()` calls the handler).
- Modify: `app/lib/src/l10n.dart`, `app/test/l10n_test.dart`: `menuSettings` → `'Settings…'`.
- Modify: `app/lib/src/window.dart`:
  - `DesktopWindow` sets `app.shell.onOpenSettings` in `initState` and clears it in `dispose`;
  - `CallbackShortcuts`: ⌘, on a Mac, Ctrl+, on Windows.
- Modify: `app/windows/runner/main.cpp`: `Win32Window::Size size(810, 620);` and `window.SetMinimumSize(Win32Window::Size(420, 540));`.
- Test: `app/test/window_test.dart`, `app/test/channel_shell_test.dart`

**Interfaces:**
- Consumes: Tasks 4–11 (every page and section).
- Produces: `void Function()? onOpenSettings` on `Shell`.

- [ ] **Step 1: Write the failing tests**

```dart
// window_test.dart
testWidgets('every page holds at 420 × 540', …);   // Review Focus 3
  // home (empty, 8 rows), each settings section, CodeSetup (codeChosen false), SendPage
  // review and progress, ArrivalPage, ComposePage, the question page (windows: true);
  // en and ru; no exception; each footer's rect.bottom <= 540
testWidgets('maximized, home is centred and at most 1300 wide', …);           // 1920 × 1080
testWidgets('resizing from 810 to 600 and back during a send keeps the send and the ticks', …);
  // SendPage stays; no toggle in FakeSend.calls; targets unchanged
testWidgets('⌘, opens the settings on a Mac, Ctrl+, on Windows', …);
testWidgets('the menu\'s Settings… opens the settings', …);                   // FakeShell.openSettings()
// channel_shell_test.dart
test('openSettings from the menu reaches the handler', …);
test('the menu gets the Settings item\'s words', …);   // setMenu args['settings'] == 'Settings…'; ru 'Настройки…'
```

- [ ] **Step 2: Run them and see them fail.** Expected: FAIL.

- [ ] **Step 3: Implement** the Dart part. Then the Swift, xib and C++ changes.

- [ ] **Step 4: Run the whole suite and the analyzer**, and `(cd app && flutter build macos --debug)`. Expected: PASS, clean, built.

- [ ] **Step 5: Native check with a Mac throwaway copy** (Global Constraints). Expected:
  - The window's bounds from `CGWindowListCopyWindowInfo` are 810 wide and 620 + the title bar high.
  - `osascript -e 'tell application "System Events" to tell process "<copy's name>" to set size of window 1 to {300, 300}'`, then read the bounds: they do not go below 420 × (540 + the title bar). If macOS asks for permission, do not grant it; report this as **Not seen**.
  - Pictures of the window, light and dark: no title text, and the title bar in the bar's colour.
  - **Not seen** must include ⌘, and the menu item. No key presses or clicks from a script.
  - For the controller on the Windows laptop, later:
    - it opens at 810 × 620 at 100 % and 150 % scaling;
    - the content cannot shrink below 420 × 540;
    - maximize works;
    - the Flutter bar sits under the native title;
    - Ctrl+, opens Settings;
    - close still minimizes, a second start brings the window forward, and **Quit File Syncer** ends the app.

- [ ] **Step 6: Commit** — message: `Computer: the window opens at 810 × 620 and can shrink to 420 × 540`.

---

### Task 13: App and status icons from the approved masters

The masters did not change since 2026-12-02: `designs/mobile/assets/app-icon.svg` is byte-identical to the committed `designs/redesign/assets/app-icon.svg`. Today's sets were drawn from them (measured on 2026-12-11: the iOS 1024 icon equals the flattened iOS master; the Windows 256 entry is within 0.031 RMSE; the Mac set puts the master at 826/1024, offset 99). This task makes the drawing repeatable and confirms each set.

**Files:**
- Create: `tool/make_icons.sh` (POSIX sh, `set -eu`, run from the repository root; rsvg-convert and ImageMagick, as `make_ios_icon.sh` needs). It writes:
  - Mac `AppIcon.appiconset/app_icon_{16,32,64,128,256,512,1024}.png`: `app-icon.svg` drawn at round(N × 826/1024), centred on a transparent N × N canvas.
  - Mac `MenuBarIcon.imageset/menubar@1x.png` (18) and `@2x.png` (36): `status-symbol.svg` in black on transparent, with `currentColor` replaced by black in a temporary copy.
  - Android `mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png` (48, 72, 96, 144, 192), framed as the committed ones are. Measure their opaque bounding box first, as above.
  - Windows `app/windows/runner/resources/app_icon.ico`: PNGs of 16, 20, 24, 32, 40, 48, 64 and 256 packed by `python3 tool/make_ico.py`.
  - Then it runs `tool/make_ios_icon.sh`.
  - Temporary files go in one `mktemp -d` folder, removed at the end.
  - Not written by the script: Android 8 and later (the emulator and the owner's phone) draw the launcher icon from vector drawables (`mipmap-anydpi-v26/ic_launcher.xml` → `drawable/ic_launcher_background.xml`, `ic_launcher_foreground.xml`) and the notification from `drawable/ic_notice.xml`. Compare their paths with `app-icon.svg` and `status-symbol.svg` by eye (Step 2); change them only if a shape differs, and say which in the report.
- Modify: `docs/how-it-works.md` (a short "Icons" part: masters → files → `tool/make_icons.sh`)

- [ ] **Step 1: Run the script**, then for every written PNG compare it with the committed one: `magick compare -metric RMSE <new> <(git show HEAD:<path>)` (normalised). Expected: each below 0.01 → `git checkout -- <path>` keeps the committed file. Any file above it is regenerated output to look at in Step 2.

- [ ] **Step 2: Look at the icons as pictures.**
  - From the asset files, make preview sheets on light and dark grounds at their real sizes: Mac 16, 32 and 128; the menu bar 18 and 36 as a template on light and dark; the Windows 16, 32 and 256 entries (unpack with `magick`); the Android 48. Save them to the scratchpad.
  - On the emulator `fs_redesign`: the launcher icon and the notification's small icon in the shade.
  - In the iOS simulator: the home screen.
  - No picture of the owner's Dock or menu bar.

- [ ] **Step 3: Run the whole suite and the analyzer.** Expected: PASS, clean.

- [ ] **Step 4: Commit** the script, the docs part and any icon that changed — message: `Icons are drawn from the approved masters by one script`.

---

### Task 14: Documents

**Files:**
- Modify: `README.md` (what a user sees):
  - devices ticked on home;
  - Activity reopens what runs and the last result;
  - the computer's Settings page and ⌘,;
  - the window's 420 × 540 minimum;
  - text receipts;
  - the question page.
- Modify: `docs/how-it-works.md`:
  - the new files and what each holds;
  - `pageRoute` against `panelRoute`;
  - the `activityOf` order;
  - the home row rules;
  - window sizes and the Mac title bar;
  - the `openSettings` channel method;
  - the new `ask` channel arguments.
- Modify: `docs/decisions.md`: a section "Approved transfer design, as built · <date>".
  - Copy the builder's calls of this plan (Global Constraints, 1–15), each with its reason.
  - Mark what they supersede: ticks with **Done**; "While a send runs, the actions and the destination are off"; "No status for … a saved text"; "the Mac Swift question says only count and size"; the dark destination card; popups for sending and receiving.
- Modify: `docs/open-items.md`:
  - every **Not seen** item from the task reports of Tasks 1–13 (the controller hands them over);
  - the Windows checks still due on the laptop (Tasks 8 and 12);
  - the design handoff (`designs/mobile`, `designs/desktop`, `designs/FEATURES.md`, `designs/review`) is not in git;
  - not built: the Android notification's **Open** button, an approval countdown.
- Modify: `designs/screenshots/README.md`:
  - which pictures now show the old interface;
  - a "Pictures to take" list for the controller. Name each picture after its design screen and give its sample state. Phone (emulator): `android-home`, `-home-empty`, `-recipients`, `-recipient-missing`, `-no-results`, `-searching`, `-review`, `-compose`, `-sending`, `-sending-one`, `-waiting-device`, `-waiting-approval`, `-hidden-wait`, `-completed`, `-mixed-result`, `-incoming-offer`, `-receiving`, `-received`, `-received-text`, `-settings`, `-name`, `-language`. iPhone and iPad (simulator): `iphone-source`, `iphone-preparing`, `ipad-transfer-wide`. Mac (throwaway copy): `mac-home`, `-compact`, `-home-active`, `-home-waiting`, `-review`, `-compose`, `-sending`, `-mixed-result`, `-settings`, `-settings-receiving`, `-settings-general`, `-name`, `-incoming-offer`, `-received-text`, `-update`. Windows (laptop): `windows-home`, `-settings-general`, `-incoming-offer`, `-received-text`, `-quit`.
- Modify: `AGENTS.md`: the test counts line, with the date.

- [ ] **Step 1: Write the documents.** Use samples only, and no links into the design handoff while it is not in git.

- [ ] **Step 2: Check them.**
  - `git diff --stat` shows only these files.
  - Every relative link in them resolves: `ls` each target path.
  - Run the whole suite and the analyzer. Expected: unchanged and green.

- [ ] **Step 3: Commit** — message: `Documents: the approved transfer design as built`.

---

### Task 15: The device code: first start, creating, entering and changing it

**WAITS FOR THE OWNER'S ANSWER ON THE RELEASE ORDER.** Encryption replaces the code with a shared key, as version 2.0.0 (first start **This is my first device** / **Add to my devices**; rows **Add a device**, **Join other devices**, **Start over with a new key**).
- If encryption ships first, do not build this task. Restyle encryption's `CircleSetup`, `showJoinBox`, `showAddingBox` and its three rows the same way instead.
- Move encryption's outdated-device rule to `RecipientRow` and `StatusRow`; it was written for `DeviceList` and `DeviceRow`, which this plan removes.

**Files:**
- Modify: `app/lib/src/widgets.dart` (`IntroPage`, `CodeSetup`, `showCodeBox`, `_CodeBox`, `changeCode`)
- Modify: `app/lib/src/settings_parts.dart` (`CodeTicket`; remove `PairArt` and `Schematic` when unused)
- Modify: `app/lib/src/phone_settings.dart` (the code row: `deviceCode`, the spaced code, `edit`)
- Modify: `app/lib/src/desk_settings.dart` (`_Code`: label, spaced code, **Change**, and the note under the card)
- Modify: `app/lib/src/design.dart` (remove `night`, `onNight`, `orange` and their tests)
- Modify: `app/lib/src/l10n.dart`, `app/test/l10n_test.dart`
- Test: `app/test/widgets_test.dart`, `app/test/phone_settings_test.dart`, `app/test/window_test.dart`, `app/test/home_screen_test.dart`

**Interfaces:**
- Consumes: Task 5 `TransferScaffold`, `showPage`; Task 10 `SettingRow`; Task 11 `DeskGroup`.
- Produces:
  - `CodeSetup(app:, onDone:)` and `changeCode(context, app)`, with unchanged signatures and behaviour: a code counts after Continue or Done, Cancel keeps the configured one, `app.setCode` refreshes the announcement as today.
  - l10n — reuse the existing keys `codeSetupTitle`, `codeSetupText`, `createCode`, `haveCode`, `codeCreatedTitle`, `codeCreatedText`, `codeCreatedTextDesktop`, `enterCode`, `enterCodeHelp`, `sixDigitCode`, `newCodeButton`, `changeCodeTitle`, `changeCodeHelp`, `changeCodeHelpDesktop`, `continueButton`, `accessTitle`, `cancel`, `save`. Change English only where the design's words differ:
    - `createCode` → `'Create a code'`
    - `codeSetupText` → `'Use the same six-digit code on every device. Create it once, then enter it on the others.'`
    - `codeCreatedText` → `'Enter this code on your other devices. Find it again in Settings.'`
    - `enterCodeHelp` → `'Find it in File Syncer settings on your other device.'`
    - `changeCodeHelp` → `'Your other devices must use the new code to appear here.'`
  - New: `codeUseNote` → `'Use this code on your other devices to connect them.'` (under the code on a computer).

**Layout** (`designs/mobile/screens/android-setup.png`, `android-created.png`, `android-enter-code.png`, `android-change-code.png`, `android-access.png`, and the `mac-`/`windows-` screens of the same names):
- Phone: pages (`TransferScaffold`).
- Computer:
  - the first start fills the window under `DeskBar`;
  - the created, enter and change steps are `Panel` boxes, 458 wide.
- The code is shown in two groups of three (`483 920`), 32, monospaced, in a `soft` box.
- Save is on only with six digits.
- `IntroPage` takes the same look, and so does the Android file-access page that uses it. Keep its words (`accessTitle`, `needsAccess(folder)`, `allowAccess`): they say more than the design's sentence, because they name the folder.

- [ ] **Step 1: Write the failing tests**

```dart
// widgets_test.dart
testWidgets('first start offers Create a code and I have a code', …);
testWidgets('a created code is shown as two groups of three and counts after Continue', …); // '483 920'
testWidgets('entering a code: Save is on only with six digits', …);
testWidgets('changing the code and cancelling keeps the old one', …);  // no 'setCode'
testWidgets('the setup pages hold at 320 × 568 in Russian and in a 420 × 540 window', …);
```

- [ ] **Step 2: Run them and see them fail.** Expected: FAIL.

- [ ] **Step 3: Implement** as described.

- [ ] **Step 4: Run the whole suite and the analyzer.** Expected: PASS, clean.

- [ ] **Step 5: Native check.**
  - Emulator: a first start on a cleared app (`adb shell pm clear dev.screensync.screensync`, the emulator only) → create a code → enter the sample code.
  - Mac: a throwaway copy with `codeChosen` false.
  - Pictures to the scratchpad; **Seen** / **Not seen**.

- [ ] **Step 6: Commit** — message: `Setting up and changing the device code take the approved look`.
